import Foundation

/// Glucose percentiles for one hour of the day.
public struct HourlyPercentiles: Hashable, Sendable {
    public let hour: Int
    public let count: Int
    public let p5: Double
    public let p25: Double
    public let p50: Double
    public let p75: Double
    public let p95: Double
}

/// Readings grouped by local hour of day, for an ambulatory-profile style chart.
public enum DailyProfile {
    public static let minReadingsPerHour = 10

    /// 24 entries (hour 0...23); an hour with fewer than `minReadingsPerHour` readings is nil.
    public static func compute(readings: [GlucoseReading], start: Date, end: Date,
                               calendar: Calendar = .current) -> [HourlyPercentiles?] {
        var buckets = Array(repeating: [Double](), count: 24)
        for r in readings where r.date >= start && r.date < end {
            buckets[calendar.component(.hour, from: r.date)].append(r.mgdl)
        }
        return buckets.enumerated().map { hour, values in
            guard values.count >= minReadingsPerHour else { return nil }
            let s = values.sorted()
            return HourlyPercentiles(hour: hour, count: s.count,
                                     p5: percentile(s, 0.05), p25: percentile(s, 0.25), p50: percentile(s, 0.5),
                                     p75: percentile(s, 0.75), p95: percentile(s, 0.95))
        }
    }

    /// Linear interpolation between closest ranks on sorted values.
    public static func percentile(_ sorted: [Double], _ p: Double) -> Double {
        guard sorted.count > 1 else { return sorted.first ?? .nan }
        let position = p * Double(sorted.count - 1)
        let lower = Int(position.rounded(.down))
        let upper = min(lower + 1, sorted.count - 1)
        let fraction = position - Double(lower)
        return sorted[lower] + (sorted[upper] - sorted[lower]) * fraction
    }
}
