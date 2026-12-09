import Foundation
import HealthKit
import GlucoseCore

enum HealthStoreError: LocalizedError {
    case unavailable

    var errorDescription: String? {
        switch self {
        case .unavailable: return "此裝置不支援 Apple 健康資料。"
        }
    }
}

/// Readings the app has just received from Health, tagged with how it received them.
struct HealthBatch: Sendable {
    let readings: [GlucoseReading]
    let mode: AcquisitionMode
    let receivedAt: Date
}

/// Reads blood glucose from Apple Health (read-only).
///
/// - `loadRecent` returns the last N days for display.
/// - `observe` returns an anchored stream: the first batch is "everything new since the saved
///   anchor" (or the whole window on first run), later batches arrive live while the app is
///   running. The anchor is saved so the next launch can tell which readings are new.
actor GlucoseHealthStore {
    private static let anchorKey = "glucose.anchor.v1"

    private let store = HKHealthStore()
    private let glucoseType = HKQuantityType(.bloodGlucose)
    private let mgdlUnit = HKUnit.gramUnit(with: .milli).unitDivided(by: .literUnit(with: .deci))

    nonisolated var isAvailable: Bool { HKHealthStore.isHealthDataAvailable() }

    /// Asks for read access to blood glucose. iOS shows the sheet only the first time, and never
    /// tells the app whether read access was granted.
    func requestAuthorization() async throws {
        guard HKHealthStore.isHealthDataAvailable() else { throw HealthStoreError.unavailable }
        try await store.requestAuthorization(toShare: [], read: [glucoseType])
    }

    /// All glucose samples of the last `days` days, oldest first, from every source.
    func loadRecent(days: Int, now: Date = .now) async throws -> [GlucoseReading] {
        let predicate = windowPredicate(days: days, now: now)
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.quantitySample(type: glucoseType, predicate: predicate)],
            sortDescriptors: [SortDescriptor(\.endDate)],
            limit: HKObjectQueryNoLimit
        )
        let samples = try await descriptor.result(for: store)
        return samples.map(reading(from:))
    }

    /// Glucose samples between two dates, oldest first, from every source.
    func loadRange(from start: Date, to end: Date) async throws -> [GlucoseReading] {
        let predicate = HKQuery.predicateForSamples(withStart: start, end: end, options: [])
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.quantitySample(type: glucoseType, predicate: predicate)],
            sortDescriptors: [SortDescriptor(\.endDate)],
            limit: HKObjectQueryNoLimit
        )
        let samples = try await descriptor.result(for: store)
        return samples.map(reading(from:))
    }

    /// Streams newly added samples. Cancel the consuming task (or stop iterating) to stop it.
    func observe(days: Int, now: Date = .now) -> AsyncThrowingStream<HealthBatch, Error> {
        let predicate = windowPredicate(days: days, now: now)
        let savedAnchor = loadAnchor()
        let hadAnchor = savedAnchor != nil
        let descriptor = HKAnchoredObjectQueryDescriptor(
            predicates: [.quantitySample(type: glucoseType, predicate: predicate)],
            anchor: savedAnchor
        )
        let store = self.store

        return AsyncThrowingStream { continuation in
            let task = Task {
                var isFirstBatch = true
                do {
                    for try await result in descriptor.results(for: store) {
                        await self.saveAnchor(result.newAnchor)
                        let readings = result.addedSamples.map(self.reading(from:))
                        let mode: AcquisitionMode
                        if isFirstBatch {
                            // No saved anchor: everything is history that was already in Health.
                            mode = hadAnchor ? .returnedToForeground : .initialLoad
                        } else {
                            mode = .foreground
                        }
                        isFirstBatch = false
                        continuation.yield(HealthBatch(readings: readings, mode: mode, receivedAt: .now))
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    // MARK: - Helpers

    private func windowPredicate(days: Int, now: Date) -> NSPredicate {
        let start = Calendar.current.date(byAdding: .day, value: -days, to: now) ?? now
        return HKQuery.predicateForSamples(withStart: start, end: nil, options: [])
    }

    nonisolated private func reading(from sample: HKQuantitySample) -> GlucoseReading {
        GlucoseReading(
            date: sample.endDate,
            mgdl: sample.quantity.doubleValue(for: mgdlUnit),
            source: sample.sourceRevision.source.name
        )
    }

    private func loadAnchor() -> HKQueryAnchor? {
        guard let data = UserDefaults.standard.data(forKey: Self.anchorKey) else { return nil }
        return try? NSKeyedUnarchiver.unarchivedObject(ofClass: HKQueryAnchor.self, from: data)
    }

    private func saveAnchor(_ anchor: HKQueryAnchor) {
        guard let data = try? NSKeyedArchiver.archivedData(withRootObject: anchor, requiringSecureCoding: true) else { return }
        UserDefaults.standard.set(data, forKey: Self.anchorKey)
    }
}
