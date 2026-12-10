import Foundation

public enum EstimateProblem: Hashable, Sendable {
    /// Not enough qualifying records yet.
    case insufficientData
    /// The computed value is outside the plausible range (likely a recording error).
    case implausible(Double)
}

/// One back-calculated ratio. `value` is nil when there is not enough data or the result is implausible.
public struct RatioEstimate: Hashable, Sendable {
    public let value: Double?
    public let sampleCount: Int
    public let needed: Int
    public let q1: Double?
    public let q3: Double?
    public let confidence: Confidence?
    public let problem: EstimateProblem?

    public var remaining: Int { max(0, needed - sampleCount) }
    /// Interquartile range, when known.
    public var spread: Double? {
        guard let q1, let q3 else { return nil }
        return q3 - q1
    }
}

public struct RatioEstimates: Hashable, Sendable {
    /// ICR (g per unit) by meal type: breakfast, lunch and dinner only.
    public let icr: [MealType: RatioEstimate]
    /// ISF (mg/dL per unit), not split by meal type.
    public let isf: RatioEstimate
}

public struct RatioEstimatorParameters: Hashable, Sendable {
    public var icrNeeded = 10
    public var isfNeeded = 5
    public var preGlucoseRange: ClosedRange<Double> = 70...180
    public var outcomeLow: Double = 70
    public var outcomeHigh: Double = 180
    /// Correction records need pre-meal glucose at least this far above target.
    public var isfMinAboveTarget: Double = 40
    public var target: Double = 110
    public var observationHours: Double = 4
    public var spacingHours: Double = 3
    public var icrPlausible: ClosedRange<Double> = 3...60
    public var isfPlausible: ClosedRange<Double> = 10...200
    public var highConfidenceSpread = 0.25
    public var mediumConfidenceSpread = 0.5

    public init() {}
}

/// Back-calculates the ratios that actually worked for this user. Descriptive only: nothing here
/// changes a setting; the user decides whether to adopt a value.
public struct RatioEstimator: Sendable {
    public var parameters: RatioEstimatorParameters
    public var evaluator: RecordQualityEvaluator

    public init(parameters: RatioEstimatorParameters = RatioEstimatorParameters(),
                evaluator: RecordQualityEvaluator = RecordQualityEvaluator()) {
        self.parameters = parameters
        self.evaluator = evaluator
    }

    public func estimate(meals: [MealRecord], outcomes: [UUID: MealOutcome],
                         events: [PossibleMealEvent]) -> RatioEstimates {
        var icr: [MealType: RatioEstimate] = [:]
        for type in [MealType.breakfast, .lunch, .dinner] {
            let values: [Double] = meals.compactMap { meal in
                guard meal.mealType == type, let carbs = meal.carbs, carbs > 0,
                      let pre = meal.preGlucose, parameters.preGlucoseRange.contains(pre.mgdl),
                      let outcome = outcomes[meal.id],
                      outcome.minMgdl >= parameters.outcomeLow, outcome.peakMgdl <= parameters.outcomeHigh,
                      evaluator.evaluate(meal, among: meals, events: events).usable else { return nil }
                return carbs / meal.units
            }
            icr[type] = summarize(values, needed: parameters.icrNeeded, plausible: parameters.icrPlausible)
        }

        let drops: [Double] = meals.compactMap { meal in
            guard (meal.carbs ?? 0) == 0, meal.flags.isEmpty,
                  let pre = meal.preGlucose, pre.wasFresh,
                  pre.mgdl >= parameters.target + parameters.isfMinAboveTarget,
                  let outcome = outcomes[meal.id], outcome.minMgdl >= parameters.outcomeLow,
                  let end = outcome.endMgdl,
                  isIsolated(meal, among: meals, events: events) else { return nil }
            let drop = (pre.mgdl - end) / meal.units
            return drop > 0 ? drop : nil
        }
        let isf = summarize(drops, needed: parameters.isfNeeded, plausible: parameters.isfPlausible)
        return RatioEstimates(icr: icr, isf: isf)
    }

    /// No other meal within the spacing window and no unlogged eating event in the observation window.
    private func isIsolated(_ meal: MealRecord, among meals: [MealRecord], events: [PossibleMealEvent]) -> Bool {
        let spacing = parameters.spacingHours * 3600
        let observe = parameters.observationHours * 3600
        let neighbour = meals.contains { $0.id != meal.id && abs($0.time.timeIntervalSince(meal.time)) < spacing }
        let eating = events.contains {
            $0.time > meal.time && $0.time <= meal.time.addingTimeInterval(observe)
        }
        return !neighbour && !eating
    }

    private func summarize(_ values: [Double], needed: Int, plausible: ClosedRange<Double>) -> RatioEstimate {
        let count = values.count
        guard count >= needed else {
            return RatioEstimate(value: nil, sampleCount: count, needed: needed, q1: nil, q3: nil,
                                 confidence: nil, problem: .insufficientData)
        }
        let sorted = values.sorted()
        let median = Self.quantile(sorted, 0.5)
        guard plausible.contains(median) else {
            return RatioEstimate(value: nil, sampleCount: count, needed: needed, q1: nil, q3: nil,
                                 confidence: nil, problem: .implausible(median))
        }
        let q1 = Self.quantile(sorted, 0.25)
        let q3 = Self.quantile(sorted, 0.75)
        let relative = (q3 - q1) / median
        var confidence: Confidence = relative <= parameters.highConfidenceSpread ? .high
            : (relative <= parameters.mediumConfidenceSpread ? .medium : .low)
        // Just reaching the threshold is never "high".
        if count == needed, confidence == .high { confidence = .medium }
        return RatioEstimate(value: median, sampleCount: count, needed: needed, q1: q1, q3: q3,
                             confidence: confidence, problem: nil)
    }

    /// Linear-interpolated quantile of a sorted, non-empty array.
    static func quantile(_ sorted: [Double], _ p: Double) -> Double {
        guard sorted.count > 1 else { return sorted[0] }
        let position = p * Double(sorted.count - 1)
        let lower = Int(position.rounded(.down))
        let upper = min(lower + 1, sorted.count - 1)
        return sorted[lower] + (sorted[upper] - sorted[lower]) * (position - Double(lower))
    }
}
