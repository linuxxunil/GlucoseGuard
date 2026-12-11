import Foundation

/// Meal-dose factor of one dosing phase, relative to the follicular phase.
public struct PhaseFactor: Hashable, Sendable {
    public let phase: DosingPhase
    /// Factor to apply (already within the limits); nil while there is not enough data.
    public let factor: Double?
    /// Phase median ÷ follicular median before the dead band and limits.
    public let rawRatio: Double?
    /// Median units per 10 g in this phase.
    public let median: Double?
    public let sampleCount: Int
    /// The raw ratio was outside the limits and was clamped.
    public let capped: Bool
}

public struct CycleMealFactors: Hashable, Sendable {
    public let completedCycles: Int
    public let neededCycles: Int
    public let minSamples: Int
    /// Median units per 10 g in the follicular phase (the baseline).
    public let baselineMedian: Double?
    public let baselineCount: Int
    /// Every phase except follicular.
    public let phases: [DosingPhase: PhaseFactor]

    public var remainingCycles: Int { max(0, neededCycles - completedCycles) }

    /// Factor of a phase; 1 when there is none.
    public func factor(for phase: DosingPhase) -> Double {
        phases[phase]?.factor ?? 1
    }
}

public struct CycleMealFactorParameters: Hashable, Sendable {
    public var neededCycles = 3
    public var minSamples = 5
    public var limits: ClosedRange<Double> = 0.9...1.2
    /// Differences smaller than this fraction are treated as no difference.
    public var deadBand = 0.05
    public var preGlucoseRange: ClosedRange<Double> = 70...180
    public var outcomeLow: Double = 70
    public var outcomeHigh: Double = 180

    public init() {}
}

/// Estimates how much more (or less) insulin per gram the user needed in each dosing phase,
/// from meals that turned out well. Only cycles confirmed by the next period are used.
public struct CycleMealFactorEstimator: Sendable {
    public var parameters: CycleMealFactorParameters
    public var evaluator: RecordQualityEvaluator

    public init(parameters: CycleMealFactorParameters = CycleMealFactorParameters(),
                evaluator: RecordQualityEvaluator = RecordQualityEvaluator()) {
        self.parameters = parameters
        self.evaluator = evaluator
    }

    public func estimate(meals: [MealRecord], outcomes: [UUID: MealOutcome], events: [PossibleMealEvent],
                         cycle: CycleAnalyzer?) -> CycleMealFactors {
        let p = parameters
        let completed = cycle?.completedCycles.count ?? 0
        var byPhase: [DosingPhase: [Double]] = [:]
        if let cycle {
            for meal in meals {
                guard let carbs = meal.carbs, carbs > 0,
                      let pre = meal.preGlucose, p.preGlucoseRange.contains(pre.mgdl),
                      let outcome = outcomes[meal.id],
                      outcome.minMgdl >= p.outcomeLow, outcome.peakMgdl <= p.outcomeHigh,
                      let day = cycle.dosingDay(for: meal.time), !day.isPredicted,
                      evaluator.evaluate(meal, among: meals, events: events).usable else { continue }
                byPhase[day.phase, default: []].append(meal.units / carbs * 10)
            }
        }

        let baseline = byPhase[.follicular] ?? []
        let baselineMedian = baseline.isEmpty ? nil : Self.median(baseline)
        let enoughCycles = completed >= p.neededCycles
        let baselineOK = baseline.count >= p.minSamples

        var phases: [DosingPhase: PhaseFactor] = [:]
        for phase in DosingPhase.allCases where phase != .follicular {
            let values = byPhase[phase] ?? []
            let median = values.isEmpty ? nil : Self.median(values)
            guard enoughCycles, baselineOK, values.count >= p.minSamples,
                  let median, let base = baselineMedian, base > 0 else {
                phases[phase] = PhaseFactor(phase: phase, factor: nil, rawRatio: nil, median: median,
                                            sampleCount: values.count, capped: false)
                continue
            }
            let raw = median / base
            var factor = abs(raw - 1) < p.deadBand ? 1 : raw
            let capped = !p.limits.contains(factor)
            factor = min(max(factor, p.limits.lowerBound), p.limits.upperBound)
            factor = (factor * 100).rounded() / 100
            phases[phase] = PhaseFactor(phase: phase, factor: factor, rawRatio: raw, median: median,
                                        sampleCount: values.count, capped: capped)
        }
        return CycleMealFactors(completedCycles: completed, neededCycles: p.neededCycles, minSamples: p.minSamples,
                                baselineMedian: baselineMedian, baselineCount: baseline.count, phases: phases)
    }

    static func median(_ values: [Double]) -> Double {
        let s = values.sorted()
        let n = s.count
        return n % 2 == 1 ? s[n / 2] : (s[n / 2 - 1] + s[n / 2]) / 2
    }
}

/// The cycle factor applied to today's meal suggestion.
public struct CycleAdjustment: Hashable, Sendable {
    public let phase: DosingPhase
    public let factor: Double
    public let cycles: Int
    /// The factor was moved halfway back to 1 because the cycle is irregular.
    public let reducedForIrregularity: Bool

    public init(phase: DosingPhase, factor: Double, cycles: Int, reducedForIrregularity: Bool) {
        self.phase = phase
        self.factor = factor
        self.cycles = cycles
        self.reducedForIrregularity = reducedForIrregularity
    }

    public var note: String {
        var text = "\(phase.displayName) ×\(String(format: "%.2f", factor))（依你 \(cycles) 個週期的資料）"
        if reducedForIrregularity { text += "，週期不規律，已減半調整" }
        return text
    }
}

extension CycleMealFactors {
    /// Today's adjustment, or nil when the factor is 1: switch off, phase unknown (including past
    /// the predicted period), menstrual or follicular, not enough data, or no difference.
    public func adjustment(on date: Date, cycle: CycleAnalyzer?, enabled: Bool) -> CycleAdjustment? {
        guard enabled, let cycle, let day = cycle.dosingDay(for: date) else { return nil }
        guard day.phase != .menstrual, day.phase != .follicular,
              let f = phases[day.phase]?.factor, f != 1 else { return nil }
        var factor = f
        var reduced = false
        if case .irregular = cycle.regularity, f > 1 {
            factor = ((1 + f) / 2 * 100).rounded() / 100
            reduced = true
        }
        return CycleAdjustment(phase: day.phase, factor: factor, cycles: completedCycles,
                               reducedForIrregularity: reduced)
    }
}
