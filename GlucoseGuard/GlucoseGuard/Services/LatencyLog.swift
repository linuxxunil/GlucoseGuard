import Foundation
import GlucoseCore

/// Keeps the observed Health-write latency records on disk (JSON in Application Support,
/// 14 days). Only the first-seen time and measurement time are stored, never glucose values.
struct LatencyLog {
    private let url: URL

    init(fileManager: FileManager = .default) {
        let dir = (try? fileManager.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                        appropriateFor: nil, create: true))
            ?? fileManager.temporaryDirectory
        url = dir.appendingPathComponent("latency-log.json")
    }

    func load() -> [LatencyRecord] {
        guard let data = try? Data(contentsOf: url) else { return [] }
        return (try? JSONDecoder().decode([LatencyRecord].self, from: data)) ?? []
    }

    /// Adds records, drops anything older than the retention period, saves, and returns the result.
    @discardableResult
    func append(_ new: [LatencyRecord], now: Date = .now) -> [LatencyRecord] {
        let all = LatencyStats.pruned(load() + new, now: now)
        if let data = try? JSONEncoder().encode(all) {
            try? data.write(to: url, options: .atomic)
        }
        return all
    }
}
