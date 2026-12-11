import Foundation

/// Fasting summary for one calendar day, derived from Health readings.
public struct FastingDay: Hashable, Sendable {
    public let day: Date
    /// Mean glucose over the fasting window; nil when there was not enough data.
    public let fastingMeanMgdl: Double?
    /// Lowest glucose seen overnight; nil when unknown.
    public let overnightLowMgdl: Double?

    public init(day: Date, fastingMeanMgdl: Double?, overnightLowMgdl: Double? = nil) {
        self.day = day
        self.fastingMeanMgdl = fastingMeanMgdl
        self.overnightLowMgdl = overnightLowMgdl
    }
}

public enum LongActingAction: Hashable, Sendable {
    case maintain, increase, decrease
}

public enum LongActingReason: Hashable, Sendable {
    case noPreviousDose
    case insufficientData
    case withinTarget
    case fastingHigh
    case fastingLow
    case overnightLow
}

public struct LongActingSuggestion: Hashable, Sendable {
    /// Suggested units for today; nil when there is no previous dose to start from.
    public var units: Double?
    public var action: LongActingAction
    public var reason: LongActingReason
    /// Recent fasting means shown as the basis, oldest first.
    public var recentFastingMeans: [Double]
    public var discussWithTeam: Bool
    public var message: String
    /// The cycle plan that shaped this suggestion, when one is active.
    public var cyclePlan: CyclePlanDay? = nil
}

public struct LongActingParameters: Hashable, Sendable {
    public var requiredDays: Int = 3
    public var fastingTarget: Double = 110
    /// Distance from the target before a day counts as high or low.
    public var tolerance: Double = 20
    /// Fraction of the dose used as the step, before clamping to the adjust limit.
    public var stepFraction: Double = 0.05

    public init() {}
}

/// Long-acting insulin changes slowly, so the default is to keep yesterday's dose and only nudge it
/// after several consistent days. Every step is limited by the user's adjust limit.
public struct LongActingSuggester: Sendable {
    public var settings: InsulinSettings
    public var parameters: LongActingParameters
    public var calendar: Calendar

    public init(settings: InsulinSettings, parameters: LongActingParameters = LongActingParameters(),
                calendar: Calendar = .current) {
        self.settings = settings
        self.parameters = parameters
        self.calendar = calendar
    }

    public func suggest(previousDose: Double?, days: [FastingDay]) -> LongActingSuggestion {
        guard let dose = previousDose, dose > 0 else {
            return result(nil, .maintain, .noPreviousDose, [], false, "請先記錄前一次的長效劑量，才能提供每日建議。")
        }

        let recent = lastConsecutiveDays(days)
        guard let recent else {
            return result(dose, .maintain, .insufficientData, [], false,
                          "近 \(parameters.requiredDays) 天的空腹資料不足，建議維持前一次的劑量。")
        }
        let means = recent.compactMap { $0.fastingMeanMgdl }
        let hasNightLow = recent.contains { ($0.overnightLowMgdl ?? .infinity) < settings.lowGlucoseThreshold }

        if hasNightLow {
            return result(dose, .maintain, .overnightLow, means, true,
                          "近日夜間出現低血糖，不建議增加劑量，建議與醫療團隊討論。")
        }

        let high = parameters.fastingTarget + parameters.tolerance
        let step = adjustStep(for: dose)

        if means.allSatisfy({ $0 < settings.lowGlucoseThreshold }) {
            return result(max(0, dose - step), .decrease, .fastingLow, means, true,
                          "連續 \(parameters.requiredDays) 天空腹血糖偏低，建議小幅減少，並與醫療團隊討論。")
        }
        if means.allSatisfy({ $0 > high }) {
            return result(dose + step, .increase, .fastingHigh, means, true,
                          "連續 \(parameters.requiredDays) 天空腹血糖偏高且夜間沒有低點，建議小幅增加，並與醫療團隊討論。")
        }
        return result(dose, .maintain, .withinTarget, means, false, "近日空腹血糖沒有一致偏離，建議維持前一次的劑量。")
    }

    /// Combines the daily rule with a cycle long-acting plan day.
    ///
    /// The plan sets the target; the daily rule's change is added on top. The result never goes above
    /// the plan's baseline plus the adjust limit, and the daily rule's low-glucose protection wins.
    public func suggest(previousDose: Double?, days: [FastingDay], cyclePlan: CyclePlanDay?) -> LongActingSuggestion {
        var daily = suggest(previousDose: previousDose, days: days)
        guard let plan = cyclePlan, plan.state != .notActive else { return daily }
        daily.cyclePlan = plan
        guard let target = plan.targetUnits, let baseline = plan.baselineDose else {
            if !plan.message.isEmpty { daily.message += "\n" + plan.message }
            return daily
        }
        let previous = (previousDose ?? 0) > 0 ? previousDose! : baseline
        let dailyChange = (daily.units ?? previous) - previous
        var final = min(target + dailyChange, baseline + settings.longActingAdjustLimit)
        if daily.reason == .overnightLow || daily.reason == .fastingLow, let units = daily.units {
            final = min(final, units)
        }
        final = max(0, final)
        daily.units = final
        daily.action = final > previous ? .increase : (final < previous ? .decrease : .maintain)
        daily.discussWithTeam = daily.discussWithTeam || final != previous
        daily.message = plan.message + "\n" + daily.message
        return daily
    }

    // MARK: - Helpers

    /// One adjustment step: 5% of the dose, at least 1 unit, at most the adjust limit.
    public func adjustStep(for dose: Double) -> Double {
        let raw = max(1, (dose * parameters.stepFraction).rounded())
        return min(settings.longActingAdjustLimit, raw)
    }

    /// The most recent `requiredDays` days if they are consecutive and all have fasting data.
    private func lastConsecutiveDays(_ days: [FastingDay]) -> [FastingDay]? {
        let n = parameters.requiredDays
        let sorted = days.sorted { $0.day < $1.day }
        guard sorted.count >= n else { return nil }
        let tail = Array(sorted.suffix(n))
        guard tail.allSatisfy({ $0.fastingMeanMgdl != nil }) else { return nil }
        for i in 1..<tail.count {
            let a = calendar.startOfDay(for: tail[i - 1].day)
            let b = calendar.startOfDay(for: tail[i].day)
            guard calendar.date(byAdding: .day, value: 1, to: a) == b else { return nil }
        }
        return tail
    }

    private func result(_ units: Double?, _ action: LongActingAction, _ reason: LongActingReason,
                        _ means: [Double], _ discuss: Bool, _ message: String) -> LongActingSuggestion {
        LongActingSuggestion(units: units, action: action, reason: reason, recentFastingMeans: means,
                             discussWithTeam: discuss, message: message)
    }
}
