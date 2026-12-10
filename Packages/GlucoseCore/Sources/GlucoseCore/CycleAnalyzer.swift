import Foundation

/// Reconstructs menstrual cycles from bleeding records and assigns a phase to any day.
///
/// Phase model (a standard approximation, not a medical determination):
/// - 月經期: recorded bleeding days of the period (or 5 days if only the first day was logged)
/// - 排卵期: estimated ovulation day ±1, with ovulation ≈ 14 days before the next period
/// - 濾泡期: between the period and the ovulatory window
/// - 黃體期: after the ovulatory window until the next period
public struct CycleAnalyzer: Sendable {
    public struct Period: Hashable, Sendable {
        public let start: Date
        public let bleedingDays: Int
    }

    public let periods: [Period]
    public let averageCycleLength: Int
    public let calendar: Calendar

    /// Bleeding days separated by more than this many days start a new period.
    static let newPeriodGapDays = 7
    static let lutealLength = 14
    static let plausibleCycle = 18...60

    public init(flow: [FlowRecord], calendar: Calendar = .current) {
        self.calendar = calendar
        let byDay = Dictionary(grouping: flow, by: { calendar.startOfDay(for: $0.date) })
        let days = byDay.keys.sorted()

        var periods: [Period] = []
        var currentStart: Date?
        var currentLast: Date?
        var count = 0

        for day in days {
            let explicitStart = byDay[day]?.contains(where: \.isCycleStart) ?? false
            let gap = currentLast.map { Self.daysBetween($0, day, calendar) } ?? Int.max
            if currentStart == nil || gap > Self.newPeriodGapDays || (explicitStart && gap > 1) {
                if let s = currentStart { periods.append(Period(start: s, bleedingDays: count)) }
                currentStart = day
                count = 0
            }
            count += 1
            currentLast = day
        }
        if let s = currentStart { periods.append(Period(start: s, bleedingDays: count)) }
        self.periods = periods

        let lengths = zip(periods, periods.dropFirst())
            .map { Self.daysBetween($0.start, $1.start, calendar) }
            .filter { Self.plausibleCycle.contains($0) }
        if lengths.isEmpty {
            averageCycleLength = 28
        } else {
            // Use the most recent 6 cycles so the estimate follows current patterns.
            let recent = lengths.suffix(6)
            averageCycleLength = Int((Double(recent.reduce(0, +)) / Double(recent.count)).rounded())
        }
    }

    public var lastPeriodStart: Date? { periods.last?.start }

    public var predictedNextPeriod: Date? {
        lastPeriodStart.flatMap { calendar.date(byAdding: .day, value: averageCycleLength, to: $0) }
    }

    public func info(for date: Date) -> CycleInfo? {
        let day = calendar.startOfDay(for: date)
        guard let idx = periods.lastIndex(where: { $0.start <= day }) else { return nil }
        let period = periods[idx]
        let cycleDay = Self.daysBetween(period.start, day, calendar) + 1

        var length: Int
        var predicted: Bool
        if idx + 1 < periods.count {
            length = Self.daysBetween(period.start, periods[idx + 1].start, calendar)
            predicted = false
            // A gap far longer than a cycle usually means missing records, not a real cycle.
            if !Self.plausibleCycle.contains(length) {
                length = averageCycleLength
                predicted = true
            }
        } else {
            length = averageCycleLength
            predicted = true
        }

        // Beyond the (expected) cycle end, or missing-data gap: phase unknown.
        if cycleDay > length + (predicted ? 7 : 0) { return nil }

        let ovulationDay = max(length - Self.lutealLength, 8)
        // Only the first day logged → assume a typical 5-day period.
        let bleeding = period.bleedingDays <= 1 ? 5 : period.bleedingDays
        let phase: CyclePhase
        if cycleDay <= min(bleeding, 10) {
            phase = .menstrual
        } else if abs(cycleDay - ovulationDay) <= 1 {
            phase = .ovulatory
        } else if cycleDay < ovulationDay {
            phase = .follicular
        } else {
            phase = .luteal
        }
        return CycleInfo(phase: phase, cycleDay: cycleDay, cycleLength: length, isPredicted: predicted)
    }

    static func daysBetween(_ a: Date, _ b: Date, _ calendar: Calendar) -> Int {
        calendar.dateComponents([.day], from: calendar.startOfDay(for: a), to: calendar.startOfDay(for: b)).day ?? 0
    }
}
