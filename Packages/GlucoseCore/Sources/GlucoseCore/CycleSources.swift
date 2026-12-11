import Foundation

/// Merges bleeding days read from Health with period start dates the user typed in.
public enum CycleSources {
    /// One `FlowRecord` per calendar day. A manual start date always counts as a cycle start;
    /// if Health also has that day, the two merge into one record that is a cycle start.
    public static func merge(health: [FlowRecord], manualStarts: [Date], calendar: Calendar = .current) -> [FlowRecord] {
        var byDay: [Date: Bool] = [:]
        for record in health {
            let d = calendar.startOfDay(for: record.date)
            byDay[d] = (byDay[d] ?? false) || record.isCycleStart
        }
        for start in manualStarts {
            byDay[calendar.startOfDay(for: start)] = true
        }
        return byDay.map { FlowRecord(date: $0.key, isCycleStart: $0.value) }
            .sorted { $0.date < $1.date }
    }

    /// Bleeding days of logged periods: every day from start to end, or `assumedPeriodDays` days
    /// when the end is not known yet. The first day is marked as a cycle start.
    public static func expand(_ periods: [PeriodRecord], assumedPeriodDays: Int,
                              calendar: Calendar = .current) -> [FlowRecord] {
        periods.flatMap { p -> [FlowRecord] in
            let start = calendar.startOfDay(for: p.start)
            let days: Int
            if let end = p.end {
                days = max(1, (calendar.dateComponents([.day], from: start, to: calendar.startOfDay(for: end)).day ?? 0) + 1)
            } else {
                days = max(1, assumedPeriodDays)
            }
            return (0..<days).compactMap { offset in
                calendar.date(byAdding: .day, value: offset, to: start).map { FlowRecord(date: $0, isCycleStart: offset == 0) }
            }
        }
    }

    /// Lengths (days) of periods with a known end date, oldest first.
    public static func knownPeriodLengths(_ periods: [PeriodRecord], calendar: Calendar = .current) -> [Int] {
        PeriodLog.normalized(periods, calendar: calendar).compactMap { p in
            guard let end = p.end else { return nil }
            return (calendar.dateComponents([.day], from: p.start, to: end).day ?? 0) + 1
        }
    }

    /// Merges Health bleeding days with logged periods (one record per day).
    public static func merge(health: [FlowRecord], periods: [PeriodRecord], assumedPeriodDays: Int,
                             calendar: Calendar = .current) -> [FlowRecord] {
        let logged = expand(periods, assumedPeriodDays: assumedPeriodDays, calendar: calendar)
        var byDay: [Date: Bool] = [:]
        for record in health + logged {
            let d = calendar.startOfDay(for: record.date)
            byDay[d] = (byDay[d] ?? false) || record.isCycleStart
        }
        return byDay.map { FlowRecord(date: $0.key, isCycleStart: $0.value) }.sorted { $0.date < $1.date }
    }
}

extension CycleAnalyzer {
    /// Builds the analyzer from everything the app knows: Health bleeding days, logged periods and
    /// the user's typical values. Returns nil when there is no cycle data at all.
    public static func build(health: [FlowRecord], periods: [PeriodRecord], baseline: CycleBaseline?,
                             calendar: Calendar = .current) -> CycleAnalyzer? {
        let periodDays = CycleProfile.periodLength(
            baseline: baseline, actualLengths: CycleSources.knownPeriodLengths(periods, calendar: calendar))
        let flow = CycleSources.merge(health: health, periods: periods, assumedPeriodDays: periodDays,
                                      calendar: calendar)
        guard !flow.isEmpty else { return nil }
        return CycleAnalyzer(flow: flow, calendar: calendar, baseline: baseline, assumedPeriodDays: periodDays)
    }
}
