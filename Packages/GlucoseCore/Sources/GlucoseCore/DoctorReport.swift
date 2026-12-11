import Foundation

// MARK: - Report data

/// Everything shown in the report for the medical team. Plain data: the app only lays it out.
public struct DoctorReport: Sendable {
    public let start: Date
    /// Exclusive end (start of the generation day).
    public let end: Date
    public let days: Int
    public let generatedAt: Date
    public let settings: ReportSettings
    public let cgm: CGMMetrics
    /// 24 entries, nil where an hour has too few readings.
    public let profile: [HourlyPercentiles?]
    public let meals: [ReportMealRow]
    public let ratios: [ReportRatioRow]
    public let isfEstimate: RatioEstimate
    public let longActing: ReportLongActing
    /// Nil when there is no cycle data at all.
    public let cycle: ReportCycle?
    public let thresholds: [ReportThreshold]
}

public struct ReportSettings: Hashable, Sendable {
    public let rapidProduct: String?
    public let longProduct: String?
    public let rapidPen: String
    public let increment: Double
    public let maxSingleDose: Double
    public let lowThreshold: Double
    public let targetLow: Double
    public let targetHigh: Double
    public let ratios: [MealType: RatioSet]
}

public struct ReportMealRow: Hashable, Sendable {
    public static let minMeals = 3

    public let mealType: MealType
    public let count: Int
    public var hasEnoughData: Bool { count >= Self.minMeals }
    public let carbsMedian: Double?
    public let unitsMedian: Double?
    public let unitsPer10gMedian: Double?
    /// Meals that had a suggestion, split by how the dose compared with it.
    public let asSuggested: Int
    public let aboveSuggested: Int
    public let belowSuggested: Int
    /// Median of (actual − suggested) over meals that did not follow the suggestion.
    public let deviationMedian: Double?
    public let outcomeCount: Int
    /// Share of meals with a known outcome that stayed in the target range, 0...1.
    public let inTargetShare: Double?
    /// Meals whose lowest glucose in the four hours after was below the low threshold.
    public let lowsAfter: Int
}

public struct ReportRatioRow: Hashable, Sendable {
    public let mealType: MealType
    public let current: RatioSet
    public let estimate: RatioEstimate?
}

public struct ReportLongActingDay: Hashable, Sendable {
    public let day: Date
    public let units: Double?
    public let suggested: Double?
    public let fastingMean: Double?
    /// Cycle plan state that day; nil when the plan was off or unavailable.
    public let planState: CyclePlanState?
}

public struct ReportLongActing: Hashable, Sendable {
    /// Every day of the period, oldest first.
    public let days: [ReportLongActingDay]
    public let asSuggested: Int
    public let aboveSuggested: Int
    public let belowSuggested: Int
}

public struct ReportCycle: Sendable {
    public let averageCycleLength: Int
    public let regularity: CycleRegularity
    public let completedCycles: Int
    /// Units per 10 g by phase, per meal type (all records, not only the report period).
    public let meals: [MealTypeInsights]
    public let fasting: [InsightGroup<DosingPhase>]
    public let factors: CycleMealFactors
    public let planStatus: CyclePlanStatus
    public let mealFactorEnabled: Bool
    public let longActingPlanEnabled: Bool
}

public struct ReportThreshold: Hashable, Sendable {
    public let name: String
    public let value: String
}

// MARK: - Builder

public struct DoctorReportInput: Sendable {
    public var days: Int
    public var now: Date
    public var readings: [GlucoseReading]
    public var meals: [MealRecord]
    public var outcomes: [UUID: MealOutcome]
    public var events: [PossibleMealEvent]
    public var longActing: [LongActingEntry]
    public var settings: InsulinSettings
    public var targets: GlucoseTargets
    public var cycle: CycleAnalyzer?
    public var cycleDosing: CycleDosingSettings

    public init(days: Int, now: Date, readings: [GlucoseReading], meals: [MealRecord],
                outcomes: [UUID: MealOutcome], events: [PossibleMealEvent], longActing: [LongActingEntry],
                settings: InsulinSettings, targets: GlucoseTargets = .standard, cycle: CycleAnalyzer?,
                cycleDosing: CycleDosingSettings) {
        self.days = days
        self.now = now
        self.readings = readings
        self.meals = meals
        self.outcomes = outcomes
        self.events = events
        self.longActing = longActing
        self.settings = settings
        self.targets = targets
        self.cycle = cycle
        self.cycleDosing = cycleDosing
    }
}

public struct DoctorReportBuilder: Sendable {
    public static let periodChoices = [14, 30, 90]
    public static let defaultDays = 30
    /// Fasting history used for cycle comparisons, in days.
    static let cycleHistoryDays = 200

    public var calendar: Calendar

    public init(calendar: Calendar = .current) {
        self.calendar = calendar
    }

    /// The last `days` complete days before the generation day.
    public func period(days: Int, now: Date) -> (start: Date, end: Date) {
        let end = calendar.startOfDay(for: now)
        let start = calendar.date(byAdding: .day, value: -days, to: end)!
        return (start, end)
    }

    public func build(_ input: DoctorReportInput) -> DoctorReport {
        let (start, end) = period(days: input.days, now: input.now)
        let s = input.settings
        let lastDay = end.addingTimeInterval(-1)

        let settings = ReportSettings(
            rapidProduct: InsulinCatalog.product(id: s.rapidProductID)?.name,
            longProduct: InsulinCatalog.product(id: s.longProductID)?.name,
            rapidPen: s.rapidPen.name, increment: s.increment, maxSingleDose: s.maxSingleDose,
            lowThreshold: s.lowGlucoseThreshold, targetLow: input.targets.low, targetHigh: input.targets.high,
            ratios: Dictionary(uniqueKeysWithValues: [MealType.breakfast, .lunch, .dinner].map { ($0, s.ratios(for: $0)) }))

        let periodMeals = input.meals.filter { $0.time >= start && $0.time < end }
        let mealRows = MealType.allCases.map { mealRow($0, meals: periodMeals, input: input) }

        let estimates = RatioEstimator().estimate(meals: input.meals, outcomes: input.outcomes, events: input.events)
        let ratioRows = [MealType.breakfast, .lunch, .dinner].map {
            ReportRatioRow(mealType: $0, current: s.ratios(for: $0), estimate: estimates.icr[$0])
        }

        let historyDays = max(input.days, Self.cycleHistoryDays)
        let fasting = FastingDayBuilder.days(readings: input.readings, meals: input.meals, now: lastDay,
                                             lastDays: historyDays, calendar: calendar)
        let longActing = longActingSection(start: start, input: input, fasting: fasting)

        var cycleSection: ReportCycle?
        if let cycle = input.cycle {
            let insights = ContextInsights().compute(meals: input.meals, events: input.events,
                                                     fastingDays: fasting, cycle: cycle, calendar: calendar)
            cycleSection = ReportCycle(
                averageCycleLength: cycle.averageCycleLength, regularity: cycle.regularity,
                completedCycles: cycle.completedCycles.count,
                meals: insights.meals.filter { !$0.byDosingPhase.isEmpty },
                fasting: insights.fastingByDosingPhase,
                factors: CycleMealFactorEstimator().estimate(meals: input.meals, outcomes: input.outcomes,
                                                             events: input.events, cycle: cycle),
                planStatus: CycleLongActingPlanner(settings: s, calendar: calendar)
                    .status(cycle: cycle, fastingDays: fasting),
                mealFactorEnabled: input.cycleDosing.mealFactorEnabled,
                longActingPlanEnabled: input.cycleDosing.longActingPlanEnabled)
        }

        return DoctorReport(
            start: start, end: end, days: input.days, generatedAt: input.now, settings: settings,
            cgm: CGMMetrics.compute(readings: input.readings, start: start, end: end),
            profile: DailyProfile.compute(readings: input.readings, start: start, end: end, calendar: calendar),
            meals: mealRows, ratios: ratioRows, isfEstimate: estimates.isf, longActing: longActing,
            cycle: cycleSection, thresholds: thresholds(s, targets: input.targets))
    }

    // MARK: Sections

    private func mealRow(_ type: MealType, meals: [MealRecord], input: DoctorReportInput) -> ReportMealRow {
        let ofType = meals.filter { $0.mealType == type }
        let half = input.settings.increment / 2
        var asSuggested = 0, above = 0, below = 0
        var deviations: [Double] = []
        for meal in ofType {
            guard let suggested = meal.suggestedUnits else { continue }
            let diff = meal.units - suggested
            if abs(diff) < half {
                asSuggested += 1
            } else {
                deviations.append(diff)
                if diff > 0 { above += 1 } else { below += 1 }
            }
        }
        let outcomes = ofType.compactMap { input.outcomes[$0.id] }
        let inTarget = outcomes.filter { $0.isInTarget(low: input.targets.low, high: input.targets.high) }.count
        let withCarbs = ofType.compactMap { m -> (Double, Double)? in
            guard let c = m.carbs, c > 0 else { return nil }
            return (c, m.units / c * 10)
        }
        let enough = ofType.count >= ReportMealRow.minMeals
        return ReportMealRow(
            mealType: type, count: ofType.count,
            carbsMedian: enough ? Self.median(withCarbs.map(\.0)) : nil,
            unitsMedian: enough ? Self.median(ofType.map(\.units)) : nil,
            unitsPer10gMedian: enough ? Self.median(withCarbs.map(\.1)) : nil,
            asSuggested: asSuggested, aboveSuggested: above, belowSuggested: below,
            deviationMedian: Self.median(deviations),
            outcomeCount: outcomes.count,
            inTargetShare: outcomes.isEmpty ? nil : Double(inTarget) / Double(outcomes.count),
            lowsAfter: outcomes.filter { $0.minMgdl < input.settings.lowGlucoseThreshold }.count)
    }

    private func longActingSection(start: Date, input: DoctorReportInput, fasting: [FastingDay]) -> ReportLongActing {
        let planner = CycleLongActingPlanner(settings: input.settings, calendar: calendar)
        var planOn = false
        if input.cycleDosing.longActingPlanEnabled, let cycle = input.cycle,
           case .available = planner.status(cycle: cycle, fastingDays: fasting) {
            planOn = true
        }
        let illness = input.meals.filter { $0.flags.contains(.illness) }.map(\.time)
        var rows: [ReportLongActingDay] = []
        var asSuggested = 0, above = 0, below = 0
        let half = 0.5
        for offset in 0..<input.days {
            let day = calendar.date(byAdding: .day, value: offset, to: start)!
            let entry = input.longActing.filter { calendar.isDate($0.time, inSameDayAs: day) }.max { $0.time < $1.time }
            let fastingMean = fasting.first { calendar.isDate($0.day, inSameDayAs: day) }?.fastingMeanMgdl
            var state: CyclePlanState?
            if planOn, let cycle = input.cycle {
                let p = planner.plan(on: day, cycle: cycle, fastingDays: fasting.filter { $0.day <= day },
                                     longActing: input.longActing, illnessDays: illness)
                state = p.state == .notActive ? nil : p.state
            }
            if let entry, let suggested = entry.suggestedUnits {
                let diff = entry.units - suggested
                if abs(diff) < half { asSuggested += 1 } else if diff > 0 { above += 1 } else { below += 1 }
            }
            rows.append(ReportLongActingDay(day: day, units: entry?.units, suggested: entry?.suggestedUnits,
                                            fastingMean: fastingMean, planState: state))
        }
        return ReportLongActing(days: rows, asSuggested: asSuggested, aboveSuggested: above, belowSuggested: below)
    }

    private func thresholds(_ s: InsulinSettings, targets: GlucoseTargets) -> [ReportThreshold] {
        let meal = CycleMealFactorParameters()
        let plan = CycleLongActingParameters()
        func n(_ v: Double) -> String { DoseValidator.format(v) }
        return [
            ReportThreshold(name: "低血糖門檻", value: "\(n(s.lowGlucoseThreshold)) mg/dL"),
            ReportThreshold(name: "目標範圍", value: "\(n(targets.low))–\(n(targets.high)) mg/dL"),
            ReportThreshold(name: "速效單次上限", value: "\(n(s.maxSingleDose)) 單位"),
            ReportThreshold(name: "長效每次調整上限", value: "\(n(s.longActingAdjustLimit)) 單位"),
            ReportThreshold(name: "週期餐前係數上下限",
                            value: "\(n(meal.limits.lowerBound))–\(n(meal.limits.upperBound))"),
            ReportThreshold(name: "週期係數忽略的差距", value: "\(n(meal.deadBand * 100))%"),
            ReportThreshold(name: "估計週期係數需要的完整週期", value: "\(meal.neededCycles) 個，每段至少 \(meal.minSamples) 餐"),
            ReportThreshold(name: "長效計畫：黃體晚期空腹差", value: "≥ \(n(plan.minDifference)) mg/dL"),
            ReportThreshold(name: "長效計畫：需要的完整週期",
                            value: "\(plan.neededCycles) 個（最近 \(plan.recentCycles) 個中至少 \(plan.minElevatedCycles) 個）"),
            ReportThreshold(name: "長效計畫：提前加量與提前回到基準", value: "\(plan.leadDays) 天"),
            ReportThreshold(name: "長效計畫：加量期間空腹低於即取消", value: "\(n(plan.fastingLowCancel)) mg/dL"),
            ReportThreshold(name: "週期規律判定（最長與最短相差）", value: "≤ \(CycleProfile.maxRegularSpread) 天"),
        ]
    }

    static func median(_ values: [Double]) -> Double? {
        guard !values.isEmpty else { return nil }
        let s = values.sorted()
        let n = s.count
        return n % 2 == 1 ? s[n / 2] : (s[n / 2 - 1] + s[n / 2]) / 2
    }
}
