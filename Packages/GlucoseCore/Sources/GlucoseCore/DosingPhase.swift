import Foundation

/// Finer cycle phases used for dosing (the luteal phase is split into early and late).
/// Computed from the date on demand; never stored in meal records.
public enum DosingPhase: String, CaseIterable, Codable, Sendable, Comparable {
    case menstrual
    case follicular
    case ovulatory
    case earlyLuteal
    case lateLuteal

    public var displayName: String {
        switch self {
        case .menstrual: return "月經期"
        case .follicular: return "濾泡期"
        case .ovulatory: return "排卵期"
        case .earlyLuteal: return "黃體早期"
        case .lateLuteal: return "黃體晚期"
        }
    }

    private var order: Int { Self.allCases.firstIndex(of: self) ?? 0 }
    public static func < (a: DosingPhase, b: DosingPhase) -> Bool { a.order < b.order }
}

public struct DosingDay: Hashable, Sendable {
    public let phase: DosingPhase
    /// 1-based day in the cycle.
    public let cycleDay: Int
    public let cycleLength: Int
    /// True while the next period has not happened yet (the phase is a prediction).
    public let isPredicted: Bool
    public let cycleStart: Date
    /// First cycle day of the late luteal phase.
    public let lateLutealStartDay: Int
}

extension CycleAnalyzer {
    /// Periods followed by another period at a plausible distance.
    public var completedCycles: [(start: Date, length: Int)] {
        zip(periods, periods.dropFirst()).compactMap { a, b in
            let length = Self.daysBetween(a.start, b.start, calendar)
            return Self.plausibleCycle.contains(length) ? (a.start, length) : nil
        }
    }

    /// Dosing phase of `date`, or nil when unknown: before the first period, after the expected
    /// cycle end (no slack, unlike the descriptive phases), or across a gap that is not a real cycle.
    public func dosingDay(for date: Date) -> DosingDay? {
        let day = calendar.startOfDay(for: date)
        guard let idx = periods.lastIndex(where: { $0.start <= day }) else { return nil }
        let period = periods[idx]
        let cycleDay = Self.daysBetween(period.start, day, calendar) + 1

        let length: Int
        let predicted: Bool
        if idx + 1 < periods.count {
            let actual = Self.daysBetween(period.start, periods[idx + 1].start, calendar)
            guard Self.plausibleCycle.contains(actual) else { return nil }
            length = actual
            predicted = false
        } else {
            length = averageCycleLength
            predicted = true
        }
        guard cycleDay <= length else { return nil }

        let bleeding = min(period.bleedingDays <= 1 ? assumedPeriodDays : period.bleedingDays, 10)
        let ovulation = max(length - Self.lutealLength, 8)
        let lutealFirst = ovulation + 2
        let lutealDays = max(0, length - lutealFirst + 1)
        let lateStart = lutealFirst + lutealDays / 2

        let phase: DosingPhase
        if cycleDay <= bleeding {
            phase = .menstrual
        } else if abs(cycleDay - ovulation) <= 1 {
            phase = .ovulatory
        } else if cycleDay < ovulation {
            phase = .follicular
        } else if cycleDay < lateStart {
            phase = .earlyLuteal
        } else {
            phase = .lateLuteal
        }
        return DosingDay(phase: phase, cycleDay: cycleDay, cycleLength: length, isPredicted: predicted,
                         cycleStart: period.start, lateLutealStartDay: lateStart)
    }
}
