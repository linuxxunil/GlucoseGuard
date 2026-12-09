import Foundation

/// Completeness statistics for one day of one source.
public struct DayDiagnostics: Hashable, Sendable, Identifiable {
    public var id: Date { day }
    public let day: Date
    public let count: Int
    /// Gaps (> threshold) that start on this day.
    public let gapCount: Int
    public let longestGapMinutes: Double?
}

/// Completeness statistics for all readings from one source.
public struct SourceDiagnostics: Hashable, Sendable, Identifiable {
    public var id: String { source }
    public let source: String
    public let totalCount: Int
    public let days: [DayDiagnostics]
    public let medianIntervalMinutes: Double?
    public let gapCount: Int
    public let longestGapMinutes: Double?
    public let latest: Date?

    public func minutesSinceLatest(now: Date) -> Double? {
        latest.map { now.timeIntervalSince($0) / 60 }
    }
}

public enum ReadingDiagnostics {
    /// Default: a pause longer than 15 minutes counts as a gap in CGM data.
    public static let defaultGapThresholdMinutes: Double = 15

    /// Groups readings by source and computes completeness statistics for each.
    /// Sources are returned with the most readings first.
    public static func bySource(
        _ readings: [GlucoseReading],
        calendar: Calendar = .current,
        gapThresholdMinutes: Double = defaultGapThresholdMinutes
    ) -> [SourceDiagnostics] {
        Dictionary(grouping: readings, by: \.source)
            .map { diagnose(source: $0.key, readings: $0.value, calendar: calendar, gapThresholdMinutes: gapThresholdMinutes) }
            .sorted { $0.totalCount != $1.totalCount ? $0.totalCount > $1.totalCount : $0.source < $1.source }
    }

    public static func diagnose(
        source: String,
        readings: [GlucoseReading],
        calendar: Calendar = .current,
        gapThresholdMinutes: Double = defaultGapThresholdMinutes
    ) -> SourceDiagnostics {
        let sorted = readings.sorted { $0.date < $1.date }

        var intervals: [Double] = []
        var gapsByDay: [Date: [Double]] = [:]
        for (a, b) in zip(sorted, sorted.dropFirst()) {
            let minutes = b.date.timeIntervalSince(a.date) / 60
            intervals.append(minutes)
            if minutes > gapThresholdMinutes {
                gapsByDay[calendar.startOfDay(for: a.date), default: []].append(minutes)
            }
        }

        let countsByDay = Dictionary(grouping: sorted, by: { calendar.startOfDay(for: $0.date) })
        let allDays = Set(countsByDay.keys).union(gapsByDay.keys).sorted()
        let days = allDays.map { day in
            DayDiagnostics(
                day: day,
                count: countsByDay[day]?.count ?? 0,
                gapCount: gapsByDay[day]?.count ?? 0,
                longestGapMinutes: gapsByDay[day]?.max()
            )
        }
        let allGaps = gapsByDay.values.flatMap { $0 }

        return SourceDiagnostics(
            source: source,
            totalCount: sorted.count,
            days: days,
            medianIntervalMinutes: median(intervals),
            gapCount: allGaps.count,
            longestGapMinutes: allGaps.max(),
            latest: sorted.last?.date
        )
    }

    static func median(_ xs: [Double]) -> Double? {
        guard !xs.isEmpty else { return nil }
        let s = xs.sorted()
        let mid = s.count / 2
        return s.count % 2 == 0 ? (s[mid - 1] + s[mid]) / 2 : s[mid]
    }
}
