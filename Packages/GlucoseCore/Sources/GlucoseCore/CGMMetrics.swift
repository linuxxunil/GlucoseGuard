import Foundation

/// Standard CGM summary metrics (2019 international consensus). Time percentages are reading-count
/// percentages: the CGM writes at a fixed interval, so counts approximate time closely.
public struct CGMMetrics: Hashable, Sendable {
    public static let minCoverage = 0.7

    public let readingCount: Int
    /// Share of the period covered by readings, 0...1.
    public let coverage: Double
    public let meanMgdl: Double?
    /// Glucose management indicator, percent.
    public let gmi: Double?
    /// Coefficient of variation, 0...1.
    public let cv: Double?
    /// Shares 0...1. `below54` is part of `below70`; `above250` is part of `above180`.
    public let inRange: Double?
    public let below70: Double?
    public let below54: Double?
    public let above180: Double?
    public let above250: Double?

    public var hasEnoughData: Bool { coverage >= Self.minCoverage }

    /// Computes the metrics for readings in `[start, end)`.
    public static func compute(readings: [GlucoseReading], start: Date, end: Date) -> CGMMetrics {
        let values = readings.filter { $0.date >= start && $0.date < end }
            .sorted { $0.date < $1.date }
        let mgdl = values.map(\.mgdl)
        let periodMinutes = max(1, end.timeIntervalSince(start) / 60)
        guard !mgdl.isEmpty else {
            return CGMMetrics(readingCount: 0, coverage: 0, meanMgdl: nil, gmi: nil, cv: nil, inRange: nil,
                              below70: nil, below54: nil, above180: nil, above250: nil)
        }
        let intervals = zip(values.dropFirst(), values).map { $0.date.timeIntervalSince($1.date) / 60 }
            .filter { $0 > 0 }
        let interval = min(15, intervals.isEmpty ? 5 : median(intervals))
        let coverage = min(1, Double(mgdl.count) * interval / periodMinutes)

        let n = Double(mgdl.count)
        let mean = mgdl.reduce(0, +) / n
        let variance = mgdl.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / n
        func share(_ test: (Double) -> Bool) -> Double { Double(mgdl.filter(test).count) / n }
        return CGMMetrics(
            readingCount: mgdl.count,
            coverage: coverage,
            meanMgdl: mean,
            gmi: 3.31 + 0.02392 * mean,
            cv: mean > 0 ? variance.squareRoot() / mean : nil,
            inRange: share { $0 >= 70 && $0 <= 180 },
            below70: share { $0 < 70 },
            below54: share { $0 < 54 },
            above180: share { $0 > 180 },
            above250: share { $0 > 250 })
    }

    static func median(_ values: [Double]) -> Double {
        let s = values.sorted()
        let n = s.count
        return n % 2 == 1 ? s[n / 2] : (s[n / 2 - 1] + s[n / 2]) / 2
    }
}
