import Foundation

/// How the app came to see a reading for the first time.
public enum AcquisitionMode: String, Codable, CaseIterable, Sendable {
    /// The first query after install; readings already in Health. Never counted as latency.
    case initialLoad
    /// HealthKit observer fired while the app was open.
    case foreground
    /// HealthKit woke the app in the background.
    case backgroundDelivery
    /// The app re-queried when returning to the foreground.
    case returnedToForeground

    public var displayName: String {
        switch self {
        case .initialLoad: return "首次載入"
        case .foreground: return "前景即時"
        case .backgroundDelivery: return "背景通知"
        case .returnedToForeground: return "回到前景"
        }
    }
}

/// Observed latency of one reading: first time the app saw it minus when it was measured.
/// This is an upper bound on the real Health write delay.
public struct LatencyRecord: Hashable, Codable, Sendable {
    public let readingDate: Date
    public let firstSeen: Date
    public let mode: AcquisitionMode

    public init(readingDate: Date, firstSeen: Date, mode: AcquisitionMode) {
        self.readingDate = readingDate
        self.firstSeen = firstSeen
        self.mode = mode
    }

    public var latencyMinutes: Double { max(0, firstSeen.timeIntervalSince(readingDate) / 60) }
}

public struct LatencySummary: Hashable, Sendable {
    public let sampleCount: Int
    public let medianMinutes: Double?
    public let p90Minutes: Double?

    public var hasSamples: Bool { sampleCount > 0 }
}

public enum LatencyStats {
    public static let summaryWindowDays = 7
    public static let retentionDays = 14

    /// Latency records for readings the app has just seen for the first time.
    /// Readings from the initial load are excluded: they were already in Health before the app ran.
    public static func records(
        forNewReadings readings: [GlucoseReading],
        seenAt: Date,
        mode: AcquisitionMode
    ) -> [LatencyRecord] {
        guard mode != .initialLoad else { return [] }
        return readings.map { LatencyRecord(readingDate: $0.date, firstSeen: seenAt, mode: mode) }
    }

    /// Median and 90th percentile of records first seen within the last `windowDays`.
    /// Pass `modes` to look only at some acquisition modes (e.g. exclude slow background wake-ups).
    public static func summary(
        of records: [LatencyRecord],
        now: Date,
        windowDays: Int = summaryWindowDays,
        modes: Set<AcquisitionMode>? = nil
    ) -> LatencySummary {
        let cutoff = now.addingTimeInterval(-Double(windowDays) * 86_400)
        let values = records
            .filter { $0.mode != .initialLoad && $0.firstSeen >= cutoff && $0.firstSeen <= now }
            .filter { modes?.contains($0.mode) ?? true }
            .map(\.latencyMinutes)
            .sorted()
        guard !values.isEmpty else { return LatencySummary(sampleCount: 0, medianMinutes: nil, p90Minutes: nil) }
        return LatencySummary(
            sampleCount: values.count,
            medianMinutes: ReadingDiagnostics.median(values),
            p90Minutes: percentile(values, 0.9)
        )
    }

    /// Drops records older than the retention period.
    public static func pruned(_ records: [LatencyRecord], now: Date, keepDays: Int = retentionDays) -> [LatencyRecord] {
        let cutoff = now.addingTimeInterval(-Double(keepDays) * 86_400)
        return records.filter { $0.firstSeen >= cutoff }
    }

    /// Nearest-rank percentile of an already sorted array.
    static func percentile(_ sorted: [Double], _ p: Double) -> Double? {
        guard !sorted.isEmpty else { return nil }
        let rank = Int((p * Double(sorted.count)).rounded(.up))
        return sorted[min(max(rank, 1), sorted.count) - 1]
    }
}
