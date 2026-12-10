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
}
