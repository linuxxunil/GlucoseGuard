import Foundation

public enum GlucoseTrend: String, CaseIterable, Codable, Sendable {
    case fallingFast, falling, steady, rising, risingFast

    public var arrow: String {
        switch self {
        case .fallingFast: return "↓"
        case .falling: return "↘"
        case .steady: return "→"
        case .rising: return "↗"
        case .risingFast: return "↑"
        }
    }

    public var displayName: String {
        switch self {
        case .fallingFast: return "快速下降"
        case .falling: return "下降"
        case .steady: return "平穩"
        case .rising: return "上升"
        case .risingFast: return "快速上升"
        }
    }
}

/// A value the user typed in from the CGM app. Kept inside this app only, never written to Health.
public struct ManualGlucoseEntry: Hashable, Codable, Sendable {
    public let date: Date
    public let mgdl: Double
    public let trend: GlucoseTrend

    public init(date: Date, mgdl: Double, trend: GlucoseTrend) {
        self.date = date
        self.mgdl = mgdl
        self.trend = trend
    }
}

public enum ManualEntryError: Error, Equatable, Sendable {
    case belowRange
    case aboveRange

    public var message: String {
        switch self {
        case .belowRange:
            return "有效範圍為 40–400 mg/dL。如果血糖真的這麼低，請先處理低血糖。"
        case .aboveRange:
            return "有效範圍為 40–400 mg/dL，請確認輸入的數值。"
        }
    }
}

public enum CurrentGlucoseSource: Hashable, Sendable {
    /// From Apple Health; carries the writing app's name.
    case health(String)
    case manual

    public var displayName: String {
        switch self {
        case .health: return "健康"
        case .manual: return "手動"
        }
    }
}

public struct CurrentGlucose: Hashable, Sendable {
    public let mgdl: Double
    public let date: Date
    public let source: CurrentGlucoseSource
    public let trend: GlucoseTrend?
    public let minutesAgo: Double
    public let isFresh: Bool
}

public enum CGMRefreshOutcome: Equatable, Sendable {
    /// Health now has a fresh reading.
    case updated
    /// Opening the CGM app did not produce a fresh reading in Health.
    case notUpdated
}

/// Decides which value to show as "current glucose" and when to ask the user to refresh it.
public struct CurrentGlucoseResolver: Sendable {
    public static let validRangeMgdl: ClosedRange<Double> = 40...400
    public static let defaultFreshnessMinutes: Double = 15

    public var freshnessMinutes: Double

    public init(freshnessMinutes: Double = defaultFreshnessMinutes) {
        self.freshnessMinutes = freshnessMinutes
    }

    /// The newer of the latest Health reading and the last manual entry.
    public func resolve(latestHealth: GlucoseReading?, manual: ManualGlucoseEntry?, now: Date) -> CurrentGlucose? {
        let useManual: Bool
        switch (latestHealth, manual) {
        case (nil, nil): return nil
        case (nil, _?): useManual = true
        case (_?, nil): useManual = false
        case let (h?, m?): useManual = m.date > h.date
        }

        if useManual, let m = manual {
            return make(mgdl: m.mgdl, date: m.date, source: .manual, trend: m.trend, now: now)
        }
        let h = latestHealth!
        return make(mgdl: h.mgdl, date: h.date, source: .health(h.source), trend: nil, now: now)
    }

    /// Ask only when the value is stale, and not again for the same value after the user chose "later".
    /// `dismissedForDate` is the date of the value that was showing when the user dismissed;
    /// the app keeps it in memory only, so a new launch asks again.
    public func shouldPrompt(current: CurrentGlucose?, dismissedForDate: Date?) -> Bool {
        guard let current, !current.isFresh else { return false }
        return dismissedForDate != current.date
    }

    /// After the user opened the CGM app and came back: did Health get a fresh reading?
    public func outcomeAfterOpeningCGMApp(latestHealth: GlucoseReading?, now: Date) -> CGMRefreshOutcome {
        guard let h = latestHealth, isFresh(h.date, now: now) else { return .notUpdated }
        return .updated
    }

    /// Validates a manually entered value (in the given unit) and stamps it with the entry time.
    public static func manualEntry(value: Double, unit: GlucoseUnit, trend: GlucoseTrend, now: Date) throws -> ManualGlucoseEntry {
        // Round so that e.g. 2.2 mmol/L (39.6 mg/dL) is judged as 40.
        let mgdl = unit.toMgdl(value).rounded()
        if mgdl < validRangeMgdl.lowerBound { throw ManualEntryError.belowRange }
        if mgdl > validRangeMgdl.upperBound { throw ManualEntryError.aboveRange }
        return ManualGlucoseEntry(date: now, mgdl: mgdl, trend: trend)
    }

    func isFresh(_ date: Date, now: Date) -> Bool {
        now.timeIntervalSince(date) / 60 <= freshnessMinutes
    }

    private func make(mgdl: Double, date: Date, source: CurrentGlucoseSource, trend: GlucoseTrend?, now: Date) -> CurrentGlucose {
        CurrentGlucose(
            mgdl: mgdl,
            date: date,
            source: source,
            trend: trend,
            minutesAgo: max(0, now.timeIntervalSince(date) / 60),
            isFresh: isFresh(date, now: now)
        )
    }
}
