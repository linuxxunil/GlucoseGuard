import Foundation
import HealthKit
import GlucoseCore

/// Reads menstrual flow from Apple Health (read-only). Authorization is requested separately from
/// glucose, so declining it never affects anything else in the app.
actor CycleHealthStore {
    private let store = HKHealthStore()
    private let flowType = HKCategoryType(.menstrualFlow)
    /// Raw value of the "none" flow level. Spelled out because the enum carrying it was renamed in
    /// iOS 18 (older: `HKCategoryValueVaginalBleeding`), and the app supports iOS 17.
    private static let noFlowValue = 5

    nonisolated var isAvailable: Bool { HKHealthStore.isHealthDataAvailable() }

    /// iOS shows the sheet only the first time, and never reveals whether read access was granted.
    func requestAuthorization() async throws {
        guard HKHealthStore.isHealthDataAvailable() else { throw HealthStoreError.unavailable }
        try await store.requestAuthorization(toShare: [], read: [flowType])
    }

    /// Bleeding days since `start`, oldest first. Samples marked "none" are not bleeding and are skipped.
    func loadFlow(since start: Date) async throws -> [FlowRecord] {
        let predicate = HKQuery.predicateForSamples(withStart: start, end: nil, options: [])
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.categorySample(type: flowType, predicate: predicate)],
            sortDescriptors: [SortDescriptor(\.startDate)],
            limit: HKObjectQueryNoLimit
        )
        let samples = try await descriptor.result(for: store)
        return samples.compactMap { sample in
            guard sample.value != Self.noFlowValue else { return nil }
            let isStart = (sample.metadata?[HKMetadataKeyMenstrualCycleStart] as? Bool) ?? false
            return FlowRecord(date: sample.startDate, isCycleStart: isStart)
        }
    }
}
