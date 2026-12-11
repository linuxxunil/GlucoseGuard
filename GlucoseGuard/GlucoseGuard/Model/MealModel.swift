import Foundation
import Observation
import UIKit
import GlucoseCore

/// App state for meals: records, settings, suggestions, record quality and possible-meal detection.
/// All decisions come from GlucoseCore; this class only wires them to storage and Health.
@MainActor
@Observable
final class MealModel {
    private(set) var snapshot = StoreSnapshot()
    private(set) var loadNotice: String?
    private(set) var saveError: String?

    /// Readings for the span of all meals (for outcomes, curves, fasting days).
    private(set) var historyReadings: [GlucoseReading] = []
    private(set) var outcomes: [UUID: MealOutcome] = [:]
    private(set) var allEvents: [PossibleMealEvent] = []

    let probe: ProbeModel
    let context = ContextModel()
    let photos = PhotoStore()
    private let store = MealStore()

    init(probe: ProbeModel) {
        self.probe = probe
        let result = store.load()
        snapshot = result.snapshot
        if result.wasCorrupted {
            loadNotice = "資料檔無法讀取，已另存備份並從空白開始。"
        } else if result.skippedRecords > 0 {
            loadNotice = "有 \(result.skippedRecords) 筆紀錄無法讀取，已略過。"
        } else if result.isFromNewerVersion {
            loadNotice = "資料來自較新的版本，部分內容可能無法顯示。"
        }
        rebuildDerived()
    }

    // MARK: - Reading data

    var settings: InsulinSettings {
        get { snapshot.settings }
        set {
            snapshot.settings = newValue
            persist()
        }
    }

    var meals: [MealRecord] { snapshot.meals.sorted { $0.time > $1.time } }
    var myMeals: [MyMeal] { snapshot.myMeals }
    var longActingEntries: [LongActingEntry] { snapshot.longActing.sorted { $0.time > $1.time } }

    // MARK: - Context (cycle phase and temperature)

    var contextSettings: ContextSettings {
        get { snapshot.contextSettings }
        set {
            snapshot.contextSettings = newValue
            persist()
        }
    }

    // MARK: - Period log and cycle dosing

    /// Logged periods, newest first.
    var periods: [PeriodRecord] { snapshot.periods.sorted { $0.start > $1.start } }

    var cycleBaseline: CycleBaseline? { snapshot.cycleBaseline }

    /// True until the user has entered typical values (or has period records to start from).
    var needsCycleSetup: Bool { snapshot.cycleBaseline == nil }

    var cycleDosing: CycleDosingSettings {
        get { snapshot.cycleDosing }
        set {
            snapshot.cycleDosing = newValue
            persist()
            Task { await updateCyclePlanNotifications() }
        }
    }

    /// Cycle analysis from Health bleeding days, logged periods and typical values; nil without any data.
    var cycleAnalyzer: CycleAnalyzer? {
        CycleAnalyzer.build(health: context.healthFlow, periods: snapshot.periods, baseline: snapshot.cycleBaseline)
    }

    /// First-time setup: typical cycle and period length plus the most recent period.
    func completeCycleSetup(cycleLength: Int, periodLength: Int, lastStart: Date, lastEnd: Date?) throws {
        guard let baseline = CycleBaseline(typicalCycleLength: cycleLength, typicalPeriodLength: periodLength) else {
            throw CycleSetupError.outOfRange
        }
        let record = PeriodRecord(start: lastStart, end: lastEnd)
        try PeriodLog.validate(record, among: snapshot.periods)
        snapshot.cycleBaseline = baseline
        snapshot.periods.append(record)
        snapshot.periods = PeriodLog.normalized(snapshot.periods)
        afterPeriodsChanged()
    }

    func updateCycleBaseline(cycleLength: Int, periodLength: Int) throws {
        guard let baseline = CycleBaseline(typicalCycleLength: cycleLength, typicalPeriodLength: periodLength) else {
            throw CycleSetupError.outOfRange
        }
        snapshot.cycleBaseline = baseline
        afterPeriodsChanged()
    }

    /// Adds or replaces a period record (matched by id). Throws when it overlaps or ends before it starts.
    func savePeriod(_ record: PeriodRecord) throws {
        try PeriodLog.validate(record, among: snapshot.periods)
        snapshot.periods.removeAll { $0.id == record.id }
        snapshot.periods.append(record)
        snapshot.periods = PeriodLog.normalized(snapshot.periods)
        afterPeriodsChanged()
    }

    func deletePeriod(id: UUID) {
        snapshot.periods.removeAll { $0.id == id }
        afterPeriodsChanged()
    }

    /// The most recent record without an end date, if it is the latest one (for the "add end date" prompt).
    var openPeriod: PeriodRecord? {
        guard let latest = periods.first, latest.end == nil else { return nil }
        return latest
    }

    /// Today's dosing phase; nil when unknown.
    func dosingDay(on date: Date = .now) -> DosingDay? { cycleAnalyzer?.dosingDay(for: date) }

    func cycleMealFactors() -> CycleMealFactors {
        CycleMealFactorEstimator().estimate(meals: snapshot.meals, outcomes: outcomes, events: allEvents,
                                            cycle: cycleAnalyzer)
    }

    /// Fasting days for cycle analysis (about six months).
    private func cycleFastingDays(now: Date = .now) -> [FastingDay] {
        FastingDayBuilder.days(readings: historyReadings, meals: snapshot.meals, now: now, lastDays: 200)
    }

    func cyclePlanStatus(now: Date = .now) -> CyclePlanStatus {
        CycleLongActingPlanner(settings: snapshot.settings).status(cycle: cycleAnalyzer,
                                                                   fastingDays: cycleFastingDays(now: now))
    }

    /// Today's plan day, only when the switch is on and the plan is available.
    func cyclePlanDay(now: Date = .now) -> CyclePlanDay? {
        guard snapshot.cycleDosing.longActingPlanEnabled, let cycle = cycleAnalyzer else { return nil }
        let planner = CycleLongActingPlanner(settings: snapshot.settings)
        let fasting = cycleFastingDays(now: now)
        guard case .available = planner.status(cycle: cycle, fastingDays: fasting) else { return nil }
        let illness = snapshot.meals.filter { $0.flags.contains(.illness) }.map(\.time)
        return planner.plan(on: now, cycle: cycle, fastingDays: fasting, longActing: snapshot.longActing,
                            illnessDays: illness)
    }

    /// Schedules the two plan notifications for the current cycle, or removes them.
    func updateCyclePlanNotifications(now: Date = .now) async {
        guard let plan = cyclePlanDay(now: now), let cycle = cycleAnalyzer else {
            CyclePlanReminder.cancel()
            return
        }
        switch plan.state {
        case .cancelled, .needsBaseline:
            CyclePlanReminder.cancel()
            return
        default:
            break
        }
        guard let dates = CycleLongActingPlanner(settings: snapshot.settings).notificationDates(on: now, cycle: cycle)
        else {
            CyclePlanReminder.cancel()
            return
        }
        await CyclePlanReminder.schedule(increase: dates.increase, back: dates.back, now: now)
    }

    private func afterPeriodsChanged() {
        persist()
        applyContextBackfill()
        Task { await updateCyclePlanNotifications() }
    }

    /// Phase and cached temperature for the day `date` falls on. Never waits for the network.
    func mealContext(for date: Date) -> MealContext {
        let settings = snapshot.contextSettings
        return ContextResolver.resolve(date: date, cycle: cycleAnalyzer,
                                       temperature: { [context] in context.weather.temperature(on: $0, settings: settings) })
    }

    /// Descriptive comparison by cycle phase and temperature. Not used by any suggestion.
    func contextInsights(now: Date = .now) -> ContextInsightsResult {
        let fasting = FastingDayBuilder.days(readings: historyReadings, meals: snapshot.meals, now: now, lastDays: 180)
        return ContextInsights().compute(meals: snapshot.meals, events: allEvents,
                                         fastingDays: fasting, cycle: cycleAnalyzer)
    }

    /// Reads Health cycle data, fetches missing temperatures, then fills in meal fields that were
    /// empty. Runs at launch and when returning to the foreground; the file is only written when
    /// something changed.
    func refreshContext() async {
        await context.reloadFlow()
        let settings = snapshot.contextSettings
        let days = snapshot.meals.map(\.time) + [Date.now]
        await context.weather.refresh(days: days, settings: settings)
        applyContextBackfill()
        await updateCyclePlanNotifications()
    }

    private func applyContextBackfill() {
        let settings = snapshot.contextSettings
        let result = ContextResolver.backfill(
            snapshot.meals, cycle: cycleAnalyzer,
            temperature: { [context] in context.weather.temperature(on: $0, settings: settings) })
        guard result.changed else { return }
        snapshot.meals = result.meals
        persist()
    }

    func meal(id: UUID) -> MealRecord? { snapshot.meals.first { $0.id == id } }

    var pendingEvents: [PossibleMealEvent] {
        let cutoff = Date.now.addingTimeInterval(-3 * 86_400)
        let recent = allEvents.filter { $0.time >= cutoff }
        return MealDetector().pending(events: recent, dismissed: snapshot.dismissedEvents)
    }

    var progress: [MealProgress] {
        RecordQualityEvaluator().progress(meals: snapshot.meals, events: allEvents)
    }

    func quality(of meal: MealRecord) -> MealQuality {
        RecordQualityEvaluator().evaluate(meal, among: snapshot.meals, events: allEvents)
    }

    /// Glucose from before the meal to four hours after, for the meal detail chart.
    func curve(for meal: MealRecord) -> [GlucoseReading] {
        let lower = lowerBound(historyReadings, meal.time.addingTimeInterval(-1800))
        let upper = lowerBound(historyReadings, meal.time.addingTimeInterval(4 * 3600 + 1))
        guard lower < upper else { return [] }
        return Array(historyReadings[lower..<upper])
    }

    // MARK: - Glucose and suggestions

    /// The glucose to attach to a meal eaten at `time`: the current value for "now",
    /// otherwise the nearest earlier reading within 15 minutes.
    func preMealGlucose(at time: Date = .now) -> PreMealGlucose? {
        if abs(time.timeIntervalSinceNow) < 600, let current = probe.current(now: .now) {
            let origin: GlucoseOrigin
            let name: String
            switch current.source {
            case .health(let source):
                origin = .health
                name = source
            case .manual:
                origin = .manual
                name = ""
            }
            return PreMealGlucose(mgdl: current.mgdl, measuredAt: current.date, origin: origin,
                                  sourceName: name, trend: current.trend, wasFresh: current.isFresh)
        }
        let index = lowerBound(historyReadings, time)
        guard index > 0 else { return nil }
        let reading = historyReadings[index - 1]
        guard time.timeIntervalSince(reading.date) <= 15 * 60 else { return nil }
        return PreMealGlucose(mgdl: reading.mgdl, measuredAt: reading.date, origin: .health,
                              sourceName: reading.source, trend: nil, wasFresh: true)
    }

    func suggestion(carbs: Double?, mealType: MealType, at time: Date = .now) -> DoseSuggestion {
        let doses = snapshot.meals.map { InsulinDose(time: $0.time, units: $0.units) }
        let input = SuggestionInput(
            carbs: carbs,
            glucose: preMealGlucose(at: time),
            mealType: mealType,
            now: time,
            history: snapshot.meals.map { HistoricalMeal(record: $0, outcome: outcomes[$0.id]) },
            recentRapidDoses: doses,
            cycleAdjustment: cycleMealFactors().adjustment(on: time, cycle: cycleAnalyzer,
                                                           enabled: snapshot.cycleDosing.mealFactorEnabled)
        )
        return DoseSuggester(settings: snapshot.settings).suggest(input)
    }

    func longActingSuggestion(now: Date = .now) -> LongActingSuggestion {
        let days = FastingDayBuilder.days(readings: historyReadings, meals: snapshot.meals, now: now, lastDays: 10)
        let previous = snapshot.longActing.max { $0.time < $1.time }?.units
        return LongActingSuggester(settings: snapshot.settings)
            .suggest(previousDose: previous, days: days, cyclePlan: cyclePlanDay(now: now))
    }

    // MARK: - Ratio estimates

    /// Ratios back-calculated from the user's own records. Nothing is applied until the user adopts it.
    func ratioEstimates() -> RatioEstimates {
        RatioEstimator().estimate(meals: snapshot.meals, outcomes: outcomes, events: allEvents)
    }

    func adoptICR(_ value: Double, confidence: Confidence, for mealType: MealType, at date: Date = .now) {
        var ratios = snapshot.settings.ratios(for: mealType)
        ratios = ratios.adopting(icr: value, confidence: confidence, at: date)
        snapshot.settings.setRatios(ratios, for: mealType)
        persist()
    }

    /// ISF is not split by meal type, so it is written to every meal type's ratio set.
    func adoptISF(_ value: Double, confidence: Confidence, at date: Date = .now) {
        for type in MealType.allCases {
            let ratios = snapshot.settings.ratios(for: type).adopting(isf: value, confidence: confidence, at: date)
            snapshot.settings.setRatios(ratios, for: type)
        }
        persist()
    }

    /// True once enough new usable meals exist since an estimate was last adopted.
    var shouldReviewRatios: Bool {
        let latest = MealType.allCases
            .map { snapshot.settings.ratios(for: $0) }
            .filter { $0.source == .estimated }
            .compactMap(\.adoptedAt)
            .max()
        return RatioReviewPrompt.shouldReview(adoptedAt: latest, meals: snapshot.meals, events: allEvents)
    }

    // MARK: - Doctor report

    /// Builds the report for the last `days` complete days. Reloads enough history first, then does the
    /// heavy work off the main actor.
    func doctorReport(days: Int, now: Date = .now) async -> DoctorReport {
        await reloadHistory(atLeastDays: Double(days + 1))
        let input = DoctorReportInput(days: days, now: now, readings: historyReadings, meals: snapshot.meals,
                                      outcomes: outcomes, events: allEvents, longActing: snapshot.longActing,
                                      settings: snapshot.settings, targets: probe.targets, cycle: cycleAnalyzer,
                                      cycleDosing: snapshot.cycleDosing)
        return await Task.detached(priority: .userInitiated) {
            DoctorReportBuilder().build(input)
        }.value
    }

    // MARK: - Editing meals

    @discardableResult
    func addMeal(time: Date, units: Double, suggestedUnits: Double?, carbs: Double?, mealType: MealType,
                 note: String, image: UIImage?, flags: Set<MealFlag>, glucose: PreMealGlucose?) throws -> MealRecord {
        var photoFile: String?
        if let image { photoFile = try photos.save(image) }
        do {
            let ctx = mealContext(for: time)
            let record = try MealRecord(time: time, units: units, suggestedUnits: suggestedUnits, carbs: carbs,
                                        preGlucose: glucose, mealType: mealType, note: note,
                                        photoFile: photoFile, flags: flags,
                                        cyclePhase: ctx.phase?.rawValue, temperatureC: ctx.temperatureC,
                                        cyclePhaseIsEstimate: ctx.phaseIsEstimate)
            snapshot.meals.append(record)
            afterMealsChanged()
            // Offline or not cached yet: fetch the day's temperature now and fill it in.
            if ctx.temperatureC == nil, snapshot.contextSettings.weatherEnabled {
                Task { await refreshContext() }
            }
            return record
        } catch {
            if let photoFile { photos.delete(photoFile) }
            throw error
        }
    }

    func updateMeal(_ meal: MealRecord) {
        guard let index = snapshot.meals.firstIndex(where: { $0.id == meal.id }) else { return }
        snapshot.meals[index] = meal
        afterMealsChanged()
    }

    func deleteMeal(id: UUID) {
        guard let existing = self.meal(id: id) else { return }
        snapshot.meals.removeAll { $0.id == id }
        // A saved "my meal" may still use the same photo file.
        if let file = existing.photoFile, !snapshot.myMeals.contains(where: { $0.photoFile == file }) {
            photos.delete(file)
        }
        afterMealsChanged()
    }

    func dismiss(_ event: PossibleMealEvent) {
        snapshot.dismissedEvents.append(event.time)
        persist()
    }

    // MARK: - My meals

    func addMyMeal(name: String, carbs: Double, photoFile: String?) {
        snapshot.myMeals.append(MyMeal(name: name, carbs: carbs, photoFile: photoFile))
        persist()
    }

    func deleteMyMeal(id: UUID) {
        snapshot.myMeals.removeAll { $0.id == id }
        persist()
    }

    // MARK: - Long-acting

    /// One entry per calendar day: logging again on the same day replaces the earlier entry.
    func addLongActing(units: Double, time: Date, suggestedUnits: Double?) -> Bool {
        guard units.isFinite, units > 0 else { return false }
        let calendar = Calendar.current
        snapshot.longActing.removeAll { calendar.isDate($0.time, inSameDayAs: time) }
        snapshot.longActing.append(LongActingEntry(time: time, units: units, suggestedUnits: suggestedUnits))
        persist()
        Task { await updateCyclePlanNotifications() }
        return true
    }

    // MARK: - History from Health

    /// Loads glucose history from Health. `atLeastDays` widens the range (e.g. for a 90-day report).
    func reloadHistory(atLeastDays: Double = 0) async {
        let now = Date()
        let earliestMeal = snapshot.meals.map(\.time).min() ?? now
        let capped = max(earliestMeal.addingTimeInterval(-3600), now.addingTimeInterval(-365 * 86_400))
        // Cycle analysis compares fasting glucose over the last few cycles, so keep about 200 days then.
        let hasCycleData = !snapshot.periods.isEmpty || !context.healthFlow.isEmpty
        let minDays: Double = max(hasCycleData ? 200 : 10, atLeastDays)
        let start = min(capped, now.addingTimeInterval(-minDays * 86_400))
        historyReadings = await probe.loadHistory(from: start, to: now)
        rebuildDerived()
    }

    // MARK: - Private

    private func afterMealsChanged() {
        rebuildDerived()
        persist()
    }

    private func persist() {
        do {
            try store.save(snapshot)
            saveError = nil
        } catch {
            saveError = "儲存失敗：\(error.localizedDescription)"
        }
    }

    private func rebuildDerived() {
        var result: [UUID: MealOutcome] = [:]
        for meal in snapshot.meals {
            let lower = lowerBound(historyReadings, meal.time)
            // 4.5 h so the reading about four hours after the meal is available for ratio estimates.
            let upper = lowerBound(historyReadings, meal.time.addingTimeInterval(4.5 * 3600 + 1))
            guard lower < upper else { continue }
            if let outcome = MealOutcomeCalculator.outcome(mealTime: meal.time,
                                                           readings: Array(historyReadings[lower..<upper]),
                                                           now: .now) {
                result[meal.id] = outcome
            }
        }
        outcomes = result
        allEvents = MealDetector().detect(readings: historyReadings, meals: snapshot.meals)
    }

    /// Index of the first reading at or after `date` (readings are sorted by date).
    private func lowerBound(_ readings: [GlucoseReading], _ date: Date) -> Int {
        var low = 0
        var high = readings.count
        while low < high {
            let mid = (low + high) / 2
            if readings[mid].date < date { low = mid + 1 } else { high = mid }
        }
        return low
    }
}

enum CycleSetupError: LocalizedError {
    case outOfRange

    var errorDescription: String? {
        "週期天數請輸入 \(CycleBaseline.cycleRange.lowerBound)–\(CycleBaseline.cycleRange.upperBound) 天，月經天數請輸入 \(CycleBaseline.periodRange.lowerBound)–\(CycleBaseline.periodRange.upperBound) 天。"
    }
}
