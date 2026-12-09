import Foundation
import Observation
import GlucoseCore

/// What the screen should do after the app comes to the foreground.
enum ForegroundAction {
    case none
    /// The latest reading is stale: ask whether to open the CGM app or type a value.
    case promptStale
    /// Opening the CGM app did not make Health fresh: ask for a manual value.
    case promptManualAfterRefresh
}

/// App state for the probe: readings from Health, latency records, current glucose.
/// Runs the Health stream while the app is in the foreground.
@MainActor
@Observable
final class ProbeModel {
    static let windowDays = 30

    private enum Key {
        static let manualEntry = "manual.entry.v1"
        static let scheme = "cgm.scheme"
        static let shortcut = "cgm.shortcut"
        static let notUpdatedCount = "cgm.notUpdatedCount"
        static let updatedCount = "cgm.updatedCount"
        static let unit = "settings.unit"
        static let freshness = "settings.freshnessMinutes"
    }

    private(set) var readings: [GlucoseReading] = []
    private(set) var latencyRecords: [LatencyRecord] = []
    private(set) var isUnavailable = false
    private(set) var isRunning = false
    private(set) var errorMessage: String?
    private(set) var lastBatchSummary: String?

    private(set) var manualEntry: ManualGlucoseEntry?
    /// Date of the value the user postponed ("later"). In memory only, so a new launch asks again.
    private(set) var dismissedForDate: Date?
    private(set) var waitingForCGMApp = false
    private(set) var refreshMessage: String?
    private(set) var cgmUpdatedCount: Int
    private(set) var cgmNotUpdatedCount: Int

    var cgmScheme: String { didSet { UserDefaults.standard.set(cgmScheme, forKey: Key.scheme) } }
    var shortcutName: String { didSet { UserDefaults.standard.set(shortcutName, forKey: Key.shortcut) } }

    var unit: GlucoseUnit { didSet { UserDefaults.standard.set(unit.rawValue, forKey: Key.unit) } }
    var freshnessMinutes: Double { didSet { UserDefaults.standard.set(freshnessMinutes, forKey: Key.freshness) } }
    let targets = GlucoseTargets.standard
    private(set) var isDemo = false

    private var resolver: CurrentGlucoseResolver { CurrentGlucoseResolver(freshnessMinutes: freshnessMinutes) }
    private let health = GlucoseHealthStore()
    private let log = LatencyLog()
    private var observing: Task<Void, Never>?

    init() {
        let d = UserDefaults.standard
        cgmScheme = d.string(forKey: Key.scheme) ?? ""
        shortcutName = d.string(forKey: Key.shortcut) ?? CGMAppLauncher.defaultShortcutName
        unit = GlucoseUnit(rawValue: d.string(forKey: Key.unit) ?? "") ?? .mgdl
        let savedFreshness = d.double(forKey: Key.freshness)
        freshnessMinutes = savedFreshness > 0 ? savedFreshness : CurrentGlucoseResolver.defaultFreshnessMinutes
        cgmUpdatedCount = d.integer(forKey: Key.updatedCount)
        cgmNotUpdatedCount = d.integer(forKey: Key.notUpdatedCount)
        if let data = d.data(forKey: Key.manualEntry) {
            manualEntry = try? JSONDecoder().decode(ManualGlucoseEntry.self, from: data)
        }
    }

    var latest: GlucoseReading? { readings.last }
    var diagnostics: [SourceDiagnostics] { ReadingDiagnostics.bySource(readings) }
    var latencySummary: LatencySummary { LatencyStats.summary(of: latencyRecords, now: .now) }

    func diagnosticsText(now: Date = .now) -> String {
        DiagnosticsSummary.text(
            sources: diagnostics,
            latencyRecords: latencyRecords,
            cgmAppUpdated: cgmUpdatedCount,
            cgmAppNotUpdated: cgmNotUpdatedCount,
            windowDays: Self.windowDays,
            freshnessMinutes: freshnessMinutes,
            now: now
        )
    }

    func current(now: Date) -> CurrentGlucose? {
        resolver.resolve(latestHealth: latest, manual: manualEntry, now: now)
    }

    // MARK: - Lifecycle

    /// Call when the app becomes active. Starts the Health stream, finishes a pending
    /// "open the CGM app" round trip, and says whether to ask the user something.
    func onForeground() async -> ForegroundAction {
        await start()
        if waitingForCGMApp {
            return await finishCGMRefresh() ? .none : .promptManualAfterRefresh
        }
        return resolver.shouldPrompt(current: current(now: .now), dismissedForDate: dismissedForDate)
            ? .promptStale : .none
    }

    func start() async {
        guard !isRunning, !isDemo else { return }
        guard health.isAvailable else {
            isUnavailable = true
            return
        }
        isRunning = true
        errorMessage = nil
        latencyRecords = log.load()

        do {
            try await health.requestAuthorization()
            readings = try await health.loadRecent(days: Self.windowDays)
        } catch {
            errorMessage = error.localizedDescription
            isRunning = false
            return
        }

        observing = Task { [weak self, health] in
            do {
                for try await batch in await health.observe(days: Self.windowDays) {
                    await self?.handle(batch)
                }
            } catch is CancellationError {
                // stopped on purpose
            } catch {
                await self?.report(error)
            }
        }
    }

    /// Call when the app leaves the foreground. The next `start()` catches up from the saved anchor.
    /// Pull-to-refresh: reload the window from Health.
    func refresh() async {
        guard !isDemo, health.isAvailable else { return }
        do {
            readings = try await health.loadRecent(days: Self.windowDays)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Readings between two dates (for meal outcomes and fasting summaries). Empty if Health is unavailable.
    func loadHistory(from start: Date, to end: Date) async -> [GlucoseReading] {
        if isDemo { return readings.filter { $0.date >= start && $0.date <= end } }
        guard health.isAvailable else { return [] }
        return (try? await health.loadRange(from: start, to: end)) ?? []
    }

    func stop() {
        observing?.cancel()
        observing = nil
        isRunning = false
    }

    // MARK: - Current glucose actions

    func postponePrompt(for current: CurrentGlucose) {
        dismissedForDate = current.date
    }

    /// Opens the CGM app. Returns false if neither the URL scheme nor the shortcut could be opened.
    func openCGMApp() async -> Bool {
        refreshMessage = nil
        guard await CGMAppLauncher.openCGMApp(scheme: cgmScheme, shortcutName: shortcutName) != nil else {
            refreshMessage = "無法打開安耐糖：請在設定填入它的 URL Scheme，或建立名為「\(shortcutName)」的捷徑。"
            return false
        }
        waitingForCGMApp = true
        return true
    }

    /// Tests one launch method from the settings screen.
    func testLaunch(_ method: CGMAppLauncher.Method) async -> Bool {
        switch method {
        case .urlScheme: return await CGMAppLauncher.open(CGMAppLauncher.schemeURL(cgmScheme))
        case .shortcut: return await CGMAppLauncher.open(CGMAppLauncher.shortcutURL(shortcutName))
        }
    }

    func saveManual(_ entry: ManualGlucoseEntry) {
        manualEntry = entry
        if let data = try? JSONEncoder().encode(entry) {
            UserDefaults.standard.set(data, forKey: Key.manualEntry)
        }
        refreshMessage = nil
    }

    #if DEBUG
    /// Replaces Health data with 3 days of synthetic 3-minute readings (with one 2-hour gap),
    /// so the screens can be checked in the simulator, which has no real glucose data.
    func useDemoData() {
        stop()
        isDemo = true
        errorMessage = nil
        let now = Date()
        let start = now.addingTimeInterval(-3 * 86_400)
        var out: [GlucoseReading] = []
        var t = start
        var i = 0
        while t <= now {
            let hours = t.timeIntervalSince(start) / 3600
            let inGap = hours > 40 && hours < 42
            if !inGap {
                let wave = 130 + 55 * sin(hours / 24 * 2 * .pi * 3) + 15 * sin(hours * 1.7)
                out.append(GlucoseReading(date: t, mgdl: max(45, wave), source: "示範"))
            }
            i += 1
            t = start.addingTimeInterval(Double(i) * 180)
        }
        readings = out
        latencyRecords = [
            LatencyRecord(readingDate: now.addingTimeInterval(-300), firstSeen: now.addingTimeInterval(-240), mode: .foreground),
            LatencyRecord(readingDate: now.addingTimeInterval(-3600), firstSeen: now.addingTimeInterval(-3000), mode: .returnedToForeground),
        ]
    }
    #endif

    // MARK: - Private

    /// After the user returns from the CGM app, give Health up to ~20 s to receive a fresh reading.
    /// Returns true if it did.
    private func finishCGMRefresh() async -> Bool {
        waitingForCGMApp = false
        var outcome = CGMRefreshOutcome.notUpdated
        for attempt in 0..<10 {
            outcome = resolver.outcomeAfterOpeningCGMApp(latestHealth: latest, now: .now)
            if outcome == .updated { break }
            if attempt < 9 { try? await Task.sleep(for: .seconds(2)) }
        }
        let d = UserDefaults.standard
        if outcome == .updated {
            cgmUpdatedCount += 1
            d.set(cgmUpdatedCount, forKey: Key.updatedCount)
            refreshMessage = nil
            return true
        }
        cgmNotUpdatedCount += 1
        d.set(cgmNotUpdatedCount, forKey: Key.notUpdatedCount)
        refreshMessage = "安耐糖沒有立即同步到「健康」，請手動輸入目前血糖。"
        return false
    }

    private func handle(_ batch: HealthBatch) {
        lastBatchSummary = "\(batch.mode.displayName)：\(batch.readings.count) 筆"
        guard !batch.readings.isEmpty else { return }

        let known = Set(readings)
        let added = batch.readings.filter { !known.contains($0) }
        if !added.isEmpty {
            readings = (readings + added).sorted { $0.date < $1.date }
        }

        let records = LatencyStats.records(forNewReadings: batch.readings, seenAt: batch.receivedAt, mode: batch.mode)
        if !records.isEmpty {
            latencyRecords = log.append(records)
        }
    }

    private func report(_ error: Error) {
        errorMessage = error.localizedDescription
        isRunning = false
    }
}
