import Foundation

/// What the user's last cycles show about late-luteal fasting glucose.
public struct CyclePlanEvidence: Hashable, Sendable {
    public let cyclesChecked: Int
    public let cyclesElevated: Int
    /// Late-luteal minus follicular fasting mean per checked cycle (oldest first); nil when a
    /// phase had too few fasting days.
    public let differences: [Double?]
    /// Average of the known differences.
    public var meanDifference: Double? {
        let known = differences.compactMap { $0 }
        return known.isEmpty ? nil : known.reduce(0, +) / Double(known.count)
    }
}

public enum CyclePlanReminderReason: Hashable, Sendable {
    case irregular
    case overnightLow
}

public enum CyclePlanStatus: Hashable, Sendable {
    case insufficientCycles(have: Int, need: Int)
    case noConsistentDifference(CyclePlanEvidence)
    /// A difference exists but a number would not be safe: remind and suggest talking to the team.
    case reminderOnly(CyclePlanEvidence, CyclePlanReminderReason)
    case available(CyclePlanEvidence)
}

public enum CyclePlanCancelReason: Hashable, Sendable {
    case overnightLow
    case fastingLow
    case illness
}

public enum CyclePlanState: Hashable, Sendable {
    /// Outside the plan window: the daily rule decides.
    case notActive
    /// No dose was logged before the increase window, so there is no baseline.
    case needsBaseline
    /// Day `day` (1-based) of the increase.
    case increase(day: Int)
    /// Scheduled return to the baseline before the predicted period.
    case backToBaseline
    /// The period started (or the predicted date passed) while the last dose was above the baseline.
    case periodStarted
    /// Stopped for safety; no more increase this cycle.
    case cancelled(CyclePlanCancelReason)
}

public struct CyclePlanDay: Hashable, Sendable {
    public let state: CyclePlanState
    public let baselineDose: Double?
    public let increment: Double
    /// Dose the plan asks for today; nil when the plan does not set one.
    public let targetUnits: Double?

    public var message: String {
        switch state {
        case .notActive: return ""
        case .needsBaseline: return "週期長效計畫需要加量前的劑量紀錄，請先記錄每日長效。"
        case .increase(let day): return "週期長效計畫：黃體晚期前加量第 \(day) 天（基準 +\(DoseValidator.format(increment)) 單位）。"
        case .backToBaseline: return "週期長效計畫：預計月經前，今天起回到基準劑量。"
        case .periodStarted: return "月經已開始或已過預計日期，回到基準劑量。"
        case .cancelled(let reason):
            switch reason {
            case .overnightLow: return "加量期間出現夜間低血糖，回到基準劑量，本週期不再加量。請與醫療團隊討論。"
            case .fastingLow: return "加量期間空腹血糖偏低，回到基準劑量，本週期不再加量。請與醫療團隊討論。"
            case .illness: return "這個週期有生病紀錄，回到基準劑量。"
            }
        }
    }
}

public struct CycleLongActingParameters: Hashable, Sendable {
    public var neededCycles = 3
    public var recentCycles = 3
    public var minElevatedCycles = 2
    public var minDifference: Double = 20
    public var minFastingDaysPerPhase = 2
    /// Days before the late-luteal phase to start, and before the predicted period to stop.
    public var leadDays = 3
    public var fastingLowCancel: Double = 90

    public init() {}
}

/// Plans the long-acting increase before the late-luteal phase and the return to baseline before
/// the predicted period. Insulin degludec takes days to settle, hence the lead time.
public struct CycleLongActingPlanner: Sendable {
    public var settings: InsulinSettings
    public var parameters: CycleLongActingParameters
    public var calendar: Calendar

    public init(settings: InsulinSettings, parameters: CycleLongActingParameters = CycleLongActingParameters(),
                calendar: Calendar = .current) {
        self.settings = settings
        self.parameters = parameters
        self.calendar = calendar
    }

    // MARK: Status

    public func status(cycle: CycleAnalyzer?, fastingDays: [FastingDay]) -> CyclePlanStatus {
        let p = parameters
        guard let cycle else { return .insufficientCycles(have: 0, need: p.neededCycles) }
        let completed = cycle.completedCycles
        guard completed.count >= p.neededCycles else {
            return .insufficientCycles(have: completed.count, need: p.neededCycles)
        }
        var differences: [Double?] = []
        var elevated = 0
        var nightLow = false
        for c in completed.suffix(p.recentCycles) {
            let days = fastingDays.filter {
                let d = calendar.startOfDay(for: $0.day)
                guard let info = cycle.dosingDay(for: d) else { return false }
                return calendar.isDate(info.cycleStart, inSameDayAs: c.start)
            }
            func phaseDays(_ phase: DosingPhase) -> [FastingDay] {
                days.filter { cycle.dosingDay(for: $0.day)?.phase == phase }
            }
            let follicular = phaseDays(.follicular).compactMap(\.fastingMeanMgdl)
            let lateDays = phaseDays(.lateLuteal)
            let late = lateDays.compactMap(\.fastingMeanMgdl)
            if lateDays.contains(where: { ($0.overnightLowMgdl ?? .infinity) < settings.lowGlucoseThreshold }) {
                nightLow = true
            }
            guard follicular.count >= p.minFastingDaysPerPhase, late.count >= p.minFastingDaysPerPhase else {
                differences.append(nil)
                continue
            }
            let diff = late.reduce(0, +) / Double(late.count) - follicular.reduce(0, +) / Double(follicular.count)
            differences.append(diff)
            if diff >= p.minDifference { elevated += 1 }
        }
        let evidence = CyclePlanEvidence(cyclesChecked: differences.count, cyclesElevated: elevated,
                                         differences: differences)
        guard elevated >= p.minElevatedCycles else { return .noConsistentDifference(evidence) }
        if case .irregular = cycle.regularity { return .reminderOnly(evidence, .irregular) }
        if nightLow { return .reminderOnly(evidence, .overnightLow) }
        return .available(evidence)
    }

    /// The two notification days of the current cycle: the first increase day and the first day
    /// back at the baseline. Nil when today's phase is unknown.
    public func notificationDates(on date: Date, cycle: CycleAnalyzer) -> (increase: Date, back: Date)? {
        guard let info = cycle.dosingDay(for: calendar.startOfDay(for: date)), info.isPredicted else { return nil }
        let increaseStartDay = info.lateLutealStartDay - parameters.leadDays
        let backStartDay = info.cycleLength + 1 - parameters.leadDays
        guard let inc = calendar.date(byAdding: .day, value: increaseStartDay - 1, to: info.cycleStart),
              let back = calendar.date(byAdding: .day, value: backStartDay - 1, to: info.cycleStart) else { return nil }
        return (inc, back)
    }

    // MARK: Today

    /// Today's plan. Call only when the plan is switched on and `status` is `.available`.
    public func plan(on date: Date, cycle: CycleAnalyzer, fastingDays: [FastingDay],
                     longActing: [LongActingEntry], illnessDays: [Date]) -> CyclePlanDay {
        let today = calendar.startOfDay(for: date)
        let lastDose = longActing.filter { $0.time < calendar.date(byAdding: .day, value: 1, to: today)! }
            .max { $0.time < $1.time }

        guard let info = cycle.dosingDay(for: today), info.isPredicted else {
            // Unknown (past the predicted period) or a cycle that already ended: if the last dose was
            // raised by the plan, go back to it; otherwise leave it to the daily rule.
            return afterCycle(today: today, cycle: cycle, longActing: longActing, lastDose: lastDose)
        }

        let increaseStartDay = info.lateLutealStartDay - parameters.leadDays
        let backStartDay = info.cycleLength + 1 - parameters.leadDays
        guard let increaseStart = calendar.date(byAdding: .day, value: increaseStartDay - 1, to: info.cycleStart)
        else { return day(.notActive, nil, 0, nil) }

        if info.cycleDay < increaseStartDay {
            if info.phase == .menstrual {
                return afterCycle(today: today, cycle: cycle, longActing: longActing, lastDose: lastDose)
            }
            return day(.notActive, nil, 0, nil)
        }

        let baseline = longActing.filter { $0.time < increaseStart }.max { $0.time < $1.time }?.units
        guard let baseline else { return day(.needsBaseline, nil, 0, nil) }
        let step = LongActingSuggester(settings: settings, calendar: calendar).adjustStep(for: baseline)

        if info.cycleDay >= backStartDay {
            return day(.backToBaseline, baseline, step, baseline)
        }
        // Safety: anything since the increase began cancels it for the rest of this cycle.
        let window = fastingDays.filter {
            let d = calendar.startOfDay(for: $0.day)
            return d >= increaseStart && d <= today
        }
        if window.contains(where: { ($0.overnightLowMgdl ?? .infinity) < settings.lowGlucoseThreshold }) {
            return day(.cancelled(.overnightLow), baseline, step, baseline)
        }
        if window.contains(where: { ($0.fastingMeanMgdl ?? .infinity) < parameters.fastingLowCancel }) {
            return day(.cancelled(.fastingLow), baseline, step, baseline)
        }
        if illnessDays.contains(where: {
            let d = calendar.startOfDay(for: $0)
            return d >= info.cycleStart && d <= today
        }) {
            return day(.cancelled(.illness), baseline, step, baseline)
        }
        return day(.increase(day: info.cycleDay - increaseStartDay + 1), baseline, step, baseline + step)
    }

    /// After the plan's cycle (period started early or the predicted date passed): if the last dose
    /// was given inside that cycle's increase window and is above the dose before it, go back.
    private func afterCycle(today: Date, cycle: CycleAnalyzer, longActing: [LongActingEntry],
                            lastDose: LongActingEntry?) -> CyclePlanDay {
        // (A dose in today's own cycle is never past that cycle's increase start here.)
        guard let lastDose, let info = cycle.dosingDay(for: lastDose.time),
              let increaseStart = calendar.date(byAdding: .day,
                                                value: info.lateLutealStartDay - parameters.leadDays - 1,
                                                to: info.cycleStart),
              lastDose.time >= increaseStart,
              let baseline = longActing.filter({ $0.time < increaseStart }).max(by: { $0.time < $1.time })?.units,
              lastDose.units > baseline
        else { return day(.notActive, nil, 0, nil) }
        let step = LongActingSuggester(settings: settings, calendar: calendar).adjustStep(for: baseline)
        return day(.periodStarted, baseline, step, baseline)
    }

    private func day(_ state: CyclePlanState, _ baseline: Double?, _ step: Double, _ target: Double?) -> CyclePlanDay {
        CyclePlanDay(state: state, baselineDose: baseline, increment: step, targetUnits: target)
    }
}
