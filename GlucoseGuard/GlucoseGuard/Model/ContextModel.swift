import Foundation
import Observation
import GlucoseCore

/// Where the cycle data currently comes from, for the settings screen.
enum CycleSourceStatus: Equatable {
    case notChecked
    case unavailable
    case noRecords
    case loaded(days: Int)
    case failed(String)
}

/// Cycle data from Health, temperature and location. Pure decisions live in GlucoseCore;
/// this class holds the app-side state and talks to Health, location and the weather service.
@MainActor
@Observable
final class ContextModel {
    private(set) var healthFlow: [FlowRecord] = []
    private(set) var cycleStatus: CycleSourceStatus = .notChecked
    private(set) var locationMessage: String?
    private(set) var isLocating = false

    let weather = WeatherService()
    private let cycleStore = CycleHealthStore()
    private let location = LocationProvider()

    /// Asks Health for menstrual data (separate from glucose), then reads it.
    func requestCycleAuthorization() async {
        guard cycleStore.isAvailable else {
            cycleStatus = .unavailable
            return
        }
        do {
            try await cycleStore.requestAuthorization()
        } catch {
            cycleStatus = .failed(error.localizedDescription)
            return
        }
        await reloadFlow()
    }

    /// Reads the last three years of bleeding days. Without permission Health simply returns nothing.
    func reloadFlow(now: Date = .now) async {
        guard cycleStore.isAvailable else {
            cycleStatus = .unavailable
            return
        }
        do {
            let start = now.addingTimeInterval(-3 * 365 * 86_400)
            healthFlow = try await cycleStore.loadFlow(since: start)
            cycleStatus = healthFlow.isEmpty ? .noRecords : .loaded(days: healthFlow.count)
        } catch {
            cycleStatus = .failed(error.localizedDescription)
        }
    }

    /// One-time location, only when the user asks. Returns nil (keeping the old location) on failure.
    func currentLocation() async -> (latitude: Double, longitude: Double)? {
        isLocating = true
        defer { isLocating = false }
        do {
            let result = try await location.requestOnce()
            locationMessage = nil
            return result
        } catch {
            locationMessage = error.localizedDescription
            return nil
        }
    }
}
