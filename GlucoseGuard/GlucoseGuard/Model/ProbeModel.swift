import Foundation
import Observation
import GlucoseCore

/// App state for the probe: readings from Health plus latency records.
/// Runs the Health stream while the app is in the foreground.
@MainActor
@Observable
final class ProbeModel {
    static let windowDays = 30

    private(set) var readings: [GlucoseReading] = []
    private(set) var latencyRecords: [LatencyRecord] = []
    private(set) var isUnavailable = false
    private(set) var isRunning = false
    private(set) var errorMessage: String?
    private(set) var lastBatchSummary: String?

    private let health = GlucoseHealthStore()
    private let log = LatencyLog()
    private var observing: Task<Void, Never>?

    var latest: GlucoseReading? { readings.last }

    var diagnostics: [SourceDiagnostics] { ReadingDiagnostics.bySource(readings) }

    var latencySummary: LatencySummary { LatencyStats.summary(of: latencyRecords, now: .now) }

    /// Call when the app becomes active. Safe to call repeatedly.
    func start() async {
        guard !isRunning else { return }
        guard health.isAvailable else {
            isUnavailable = true
            return
        }
        isRunning = true
        errorMessage = nil
        latencyRecords = log.load()

        do {
            try await health.requestAuthorization()
            readings = try await health.loadRecent(days: Self.windowDays)
        } catch {
            errorMessage = error.localizedDescription
            isRunning = false
            return
        }

        observing = Task { [weak self, health] in
            do {
                for try await batch in await health.observe(days: Self.windowDays) {
                    await self?.handle(batch)
                }
            } catch is CancellationError {
                // stopped on purpose
            } catch {
                await self?.report(error)
            }
        }
    }

    /// Call when the app leaves the foreground. The next `start()` catches up from the saved anchor.
    func stop() {
        observing?.cancel()
        observing = nil
        isRunning = false
    }

    private func handle(_ batch: HealthBatch) {
        lastBatchSummary = "\(batch.mode.displayName)：\(batch.readings.count) 筆"
        guard !batch.readings.isEmpty else { return }

        // Merge without duplicates; the initial window was already loaded for display.
        let known = Set(readings)
        let added = batch.readings.filter { !known.contains($0) }
        if !added.isEmpty {
            readings = (readings + added).sorted { $0.date < $1.date }
        }

        let records = LatencyStats.records(forNewReadings: batch.readings, seenAt: batch.receivedAt, mode: batch.mode)
        if !records.isEmpty {
            latencyRecords = log.append(records)
        }
    }

    private func report(_ error: Error) {
        errorMessage = error.localizedDescription
        isRunning = false
    }
}
