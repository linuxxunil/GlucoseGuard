import Foundation

/// How the post-meal period turned out, read from Health after the meal.
public struct MealOutcome: Hashable, Codable, Sendable {
    public var minMgdl: Double
    public var peakMgdl: Double
    /// Glucose about four hours after the meal (nearest reading within 3.5–4.5 h); nil when unknown.
    public var endMgdl: Double?

    public init(minMgdl: Double, peakMgdl: Double, endMgdl: Double? = nil) {
        self.minMgdl = minMgdl
        self.peakMgdl = peakMgdl
        self.endMgdl = endMgdl
    }

    public func isInTarget(low: Double, high: Double) -> Bool {
        minMgdl >= low && peakMgdl <= high
    }
}

public struct HistoricalMeal: Hashable, Sendable {
    public let record: MealRecord
    public let outcome: MealOutcome?

    public init(record: MealRecord, outcome: MealOutcome?) {
        self.record = record
        self.outcome = outcome
    }
}

public enum SuggestionBasis: Hashable, Sendable {
    /// Ratios typed in by the user, confirmed by a doctor, or adopted from a data estimate.
    case userRatio(RatioSource)
    /// Median of similar past meals that turned out well.
    case history(count: Int)
    /// Rule-of-thumb estimate from the total daily dose.
    case startingEstimate
}

public enum Confidence: Int, Comparable, Codable, Sendable {
    case low = 0, medium, high

    public static func < (a: Confidence, b: Confidence) -> Bool { a.rawValue < b.rawValue }

    public var displayName: String {
        switch self {
        case .low: return "低"
        case .medium: return "中"
        case .high: return "高"
        }
    }

    func lowered() -> Confidence { Confidence(rawValue: max(0, rawValue - 1)) ?? .low }
}

public enum WithheldReason: Hashable, Sendable {
    case lowGlucose
    case fallingWithLowGlucose
    case noBasis
    case missingInput

    public var message: String {
        switch self {
        case .lowGlucose:
            return "目前血糖偏低，先處理低血糖，暫不提供餐時劑量建議。"
        case .fallingWithLowGlucose:
            return "血糖偏低且正在快速下降，先處理低血糖，暫不提供餐時劑量建議。"
        case .noBasis:
            return "還沒有足夠的依據。請在設定輸入每日總劑量或 ICR，或繼續累積紀錄。"
        case .missingInput:
            return "需要碳水或目前血糖才能計算。"
        }
    }
}

public struct DoseSuggestion: Hashable, Sendable {
    /// Suggested units, already rounded to the pen step and capped; nil when withheld.
    public var units: Double?
    public var basis: SuggestionBasis?
    public var confidence: Confidence?
    public var mealPart: Double
    public var correctionPart: Double
    public var iob: Double
    public var cappedByMax: Bool
    public var withheld: WithheldReason?
    public var glucoseStale: Bool
    public var notes: [String]
    /// The cycle factor that was applied, if any.
    public var cycleAdjustment: CycleAdjustment? = nil
}

public struct SuggestionParameters: Hashable, Sendable {
    public var similarCarbsFraction: Double = 0.15
    public var similarGlucoseWindow: Double = 30
    public var minSimilarMeals: Int = 5
    public var targetHigh: Double = 180
    public var defaultTarget: Double = 110
    /// With a fast fall, "low" extends this far above the low threshold.
    public var fallingMargin: Double = 30

    public init() {}
}

public struct SuggestionInput: Sendable {
    public var carbs: Double?
    public var glucose: PreMealGlucose?
    public var mealType: MealType
    public var now: Date
    public var history: [HistoricalMeal]
    public var recentRapidDoses: [InsulinDose]
    /// Cycle factor for today; nil when none applies (the switch is off or the factor is 1).
    public var cycleAdjustment: CycleAdjustment?

    public init(carbs: Double?, glucose: PreMealGlucose?, mealType: MealType, now: Date,
                history: [HistoricalMeal] = [], recentRapidDoses: [InsulinDose] = [],
                cycleAdjustment: CycleAdjustment? = nil) {
        self.cycleAdjustment = cycleAdjustment
        self.carbs = carbs
        self.glucose = glucose
        self.mealType = mealType
        self.now = now
        self.history = history
        self.recentRapidDoses = recentRapidDoses
    }
}

public enum StartingEstimate {
    /// Common rules of thumb (500 / 1800 rule). Estimates only; they differ between sources.
    public static func ratios(totalDailyDose: Double) -> (icr: Double, isf: Double)? {
        guard totalDailyDose.isFinite, totalDailyDose > 0 else { return nil }
        return (500 / totalDailyDose, 1800 / totalDailyDose)
    }
}

public struct DoseSuggester: Sendable {
    public var settings: InsulinSettings
    public var parameters: SuggestionParameters

    public init(settings: InsulinSettings, parameters: SuggestionParameters = SuggestionParameters()) {
        self.settings = settings
        self.parameters = parameters
    }

    public func suggest(_ input: SuggestionInput) -> DoseSuggestion {
        var notes: [String] = []
        let stale = input.glucose.map { !$0.wasFresh } ?? false
        if stale { notes.append("餐前血糖資料過舊，請更新或手動輸入。") }

        // Hard guards come first and cannot be overridden by any basis.
        if let g = input.glucose {
            let low = settings.lowGlucoseThreshold
            if g.mgdl < low {
                return withheld(.lowGlucose, stale: stale, notes: notes)
            }
            if g.trend == .fallingFast, g.mgdl < low + parameters.fallingMargin {
                return withheld(.fallingWithLowGlucose, stale: stale, notes: notes)
            }
        }
        if input.carbs == nil && input.glucose == nil {
            return withheld(.missingInput, stale: stale, notes: notes)
        }

        let iob = IOBCalculator.iob(doses: input.recentRapidDoses, now: input.now, diaHours: settings.diaHours)
        let ratios = settings.ratios(for: input.mealType)

        var basis: SuggestionBasis
        var meal = 0.0
        var correction = 0.0
        var total: Double
        var confidence: Confidence

        if let icr = ratios.icr, icr > 0 {
            basis = .userRatio(ratios.source)
            switch ratios.source {
            case .doctor: confidence = .high
            case .user: confidence = .medium
            // Never above the estimate's own confidence, and never "high" without a doctor.
            case .estimated: confidence = min(.medium, ratios.estimateConfidence ?? .medium)
            }
            let target = ratios.target ?? parameters.defaultTarget
            meal = (input.carbs ?? 0) / icr
            correction = correctionPart(glucose: input.glucose, target: target, isf: ratios.isf)
            if ratios.isf == nil, input.glucose != nil { notes.append("沒有 ISF，未計算校正。") }
            total = meal + correction - iob
        } else if let similar = similarMeals(for: input), similar.count >= parameters.minSimilarMeals {
            basis = .history(count: similar.count)
            confidence = .medium
            total = median(similar.map { $0.record.units }) - iob
            meal = total + iob
        } else if settings.useStartingEstimate, let tdd = settings.totalDailyDose,
                  let est = StartingEstimate.ratios(totalDailyDose: tdd) {
            basis = .startingEstimate
            confidence = .low
            let target = ratios.target ?? parameters.defaultTarget
            meal = (input.carbs ?? 0) / est.icr
            correction = correctionPart(glucose: input.glucose, target: target, isf: ratios.isf ?? est.isf)
            total = meal + correction - iob
        } else {
            return withheld(.noBasis, stale: stale, notes: notes)
        }

        // Cycle factor scales the meal and correction parts before IOB, the step and the cap.
        if let adjustment = input.cycleAdjustment, adjustment.factor != 1 {
            meal *= adjustment.factor
            correction *= adjustment.factor
            total = meal + correction - iob
            notes.append("週期調整：\(adjustment.note)。")
        }

        if input.carbs == nil { notes.append("尚未輸入碳水，只計算校正。") }
        if input.glucose == nil { notes.append("沒有餐前血糖，未計算校正。") }
        if iob > 0.05 {
            notes.append("已扣除作用中的胰島素約 \(DoseValidator.format((iob * 10).rounded() / 10)) 單位。")
        }
        if stale { confidence = confidence.lowered() }

        let validator = DoseValidator(settings: settings)
        var units = validator.round(max(0, total))
        var capped = false
        if units > settings.maxSingleDose {
            units = floorToIncrement(settings.maxSingleDose)
            capped = true
            notes.append("已受單次上限 \(DoseValidator.format(settings.maxSingleDose)) 單位限制。")
        }

        var result = DoseSuggestion(units: units, basis: basis, confidence: confidence, mealPart: meal,
                                    correctionPart: correction, iob: iob, cappedByMax: capped, withheld: nil,
                                    glucoseStale: stale, notes: notes)
        result.cycleAdjustment = input.cycleAdjustment.flatMap { $0.factor != 1 ? $0 : nil }
        return result
    }

    // MARK: - Helpers

    private func withheld(_ reason: WithheldReason, stale: Bool, notes: [String]) -> DoseSuggestion {
        DoseSuggestion(units: nil, basis: nil, confidence: nil, mealPart: 0, correctionPart: 0, iob: 0,
                       cappedByMax: false, withheld: reason, glucoseStale: stale, notes: notes)
    }

    private func correctionPart(glucose: PreMealGlucose?, target: Double, isf: Double?) -> Double {
        guard let g = glucose, let isf, isf > 0 else { return 0 }
        return max(0, (g.mgdl - target) / isf)
    }

    private func floorToIncrement(_ v: Double) -> Double {
        let inc = settings.increment
        guard inc > 0 else { return v }
        return (v / inc + 1e-9).rounded(.down) * inc
    }

    private func similarMeals(for input: SuggestionInput) -> [HistoricalMeal]? {
        guard let carbs = input.carbs, carbs > 0, let bg = input.glucose?.mgdl else { return nil }
        return input.history.filter { h in
            guard let c = h.record.carbs, let pre = h.record.preGlucose, let outcome = h.outcome else { return false }
            return abs(c - carbs) <= carbs * parameters.similarCarbsFraction
                && abs(pre.mgdl - bg) <= parameters.similarGlucoseWindow
                && outcome.isInTarget(low: settings.lowGlucoseThreshold, high: parameters.targetHigh)
        }
    }

    private func median(_ values: [Double]) -> Double {
        let s = values.sorted()
        guard !s.isEmpty else { return 0 }
        let mid = s.count / 2
        return s.count % 2 == 1 ? s[mid] : (s[mid - 1] + s[mid]) / 2
    }
}
