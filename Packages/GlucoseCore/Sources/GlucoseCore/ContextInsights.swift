import Foundation

/// One comparison group. `value` is nil while the group has fewer than the minimum samples,
/// so callers can only show the count ("資料還不夠").
public struct InsightGroup<Key: Hashable & Sendable>: Hashable, Sendable {
    public let key: Key
    public let count: Int
    public let value: Double?
    public var hasEnoughData: Bool { value != nil }
}

public struct MealTypeInsights: Hashable, Sendable {
    public let mealType: MealType
    /// Median units per 10 g carbs, by cycle phase.
    public let byPhase: [InsightGroup<CyclePhase>]
    /// Median units per 10 g carbs, by temperature band.
    public let byTemperature: [InsightGroup<TemperatureBand>]
    /// Median units per 10 g carbs, by the five dosing phases computed from the meal date.
    public var byDosingPhase: [InsightGroup<DosingPhase>] = []
}

public struct ContextInsightsResult: Hashable, Sendable {
    public let meals: [MealTypeInsights]
    /// Mean fasting glucose (mg/dL) by cycle phase.
    public let fastingByPhase: [InsightGroup<CyclePhase>]
    /// Mean fasting glucose (mg/dL) by the five dosing phases.
    public var fastingByDosingPhase: [InsightGroup<DosingPhase>] = []
}

/// Descriptive comparison only. Nothing here feeds dose suggestions.
public struct ContextInsights: Sendable {
    public static let defaultMinSamples = 5
    public var minSamples: Int
    public var evaluator: RecordQualityEvaluator

    public init(minSamples: Int = ContextInsights.defaultMinSamples,
                evaluator: RecordQualityEvaluator = RecordQualityEvaluator()) {
        self.minSamples = minSamples
        self.evaluator = evaluator
    }

    public func compute(meals: [MealRecord], events: [PossibleMealEvent],
                        fastingDays: [FastingDay], cycle: CycleAnalyzer?,
                        calendar: Calendar = .current) -> ContextInsightsResult {
        // Usable meals with carbs > 0 -> units per 10 g.
        let samples: [(type: MealType, per10g: Double, phase: CyclePhase?, band: TemperatureBand?,
                       dosing: DosingPhase?)] =
            meals.compactMap { meal in
                guard let carbs = meal.carbs, carbs > 0,
                      evaluator.evaluate(meal, among: meals, events: events).usable else { return nil }
                return (meal.mealType, meal.units / carbs * 10,
                        meal.cyclePhase.flatMap(CyclePhase.init(rawValue:)),
                        meal.temperatureC.map(TemperatureBand.of),
                        cycle?.dosingDay(for: meal.time)?.phase)
            }

        var perType: [MealTypeInsights] = []
        for type in MealType.allCases {
            let ofType = samples.filter { $0.type == type }
            let phases = group(ofType.compactMap { s in s.phase.map { ($0, s.per10g) } }, aggregate: Self.median)
            let bands = group(ofType.compactMap { s in s.band.map { ($0, s.per10g) } }, aggregate: Self.median)
            let dosing = group(ofType.compactMap { s in s.dosing.map { ($0, s.per10g) } }, aggregate: Self.median)
            if !phases.isEmpty || !bands.isEmpty || !dosing.isEmpty {
                perType.append(MealTypeInsights(mealType: type, byPhase: phases, byTemperature: bands,
                                                byDosingPhase: dosing))
            }
        }

        let fasting = group(fastingDays.compactMap { d -> (CyclePhase, Double)? in
            guard let mean = d.fastingMeanMgdl,
                  let phase = cycle?.info(for: calendar.startOfDay(for: d.day))?.phase else { return nil }
            return (phase, mean)
        }, aggregate: Self.mean)

        let fastingDosing = group(fastingDays.compactMap { d -> (DosingPhase, Double)? in
            guard let mean = d.fastingMeanMgdl,
                  let phase = cycle?.dosingDay(for: calendar.startOfDay(for: d.day))?.phase else { return nil }
            return (phase, mean)
        }, aggregate: Self.mean)

        return ContextInsightsResult(meals: perType, fastingByPhase: fasting, fastingByDosingPhase: fastingDosing)
    }

    private func group<K: Hashable & Comparable & Sendable>(
        _ pairs: [(K, Double)], aggregate: ([Double]) -> Double) -> [InsightGroup<K>] {
        Dictionary(grouping: pairs, by: { $0.0 })
            .map { key, items in
                let values = items.map(\.1)
                return InsightGroup(key: key, count: values.count,
                                    value: values.count >= minSamples ? aggregate(values) : nil)
            }
            .sorted { $0.key < $1.key }
    }

    static func median(_ values: [Double]) -> Double {
        let s = values.sorted()
        let n = s.count
        return n % 2 == 1 ? s[n / 2] : (s[n / 2 - 1] + s[n / 2]) / 2
    }

    static func mean(_ values: [Double]) -> Double {
        values.reduce(0, +) / Double(values.count)
    }
}
