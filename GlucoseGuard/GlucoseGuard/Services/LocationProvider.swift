import Foundation
import CoreLocation
import GlucoseCore

enum LocationError: LocalizedError {
    case denied
    case failed

    var errorDescription: String? {
        switch self {
        case .denied: return "沒有定位權限，已保留原本的位置。你可以改用手動輸入經緯度。"
        case .failed: return "暫時無法取得位置，已保留原本的位置。你可以改用手動輸入經緯度。"
        }
    }
}

/// Gets the device location once, only when the user taps the button. No background location,
/// no continuous updates; the result is rounded to two decimals (about 1 km).
@MainActor
final class LocationProvider: NSObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private var continuation: CheckedContinuation<(latitude: Double, longitude: Double), Error>?

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
    }

    func requestOnce() async throws -> (latitude: Double, longitude: Double) {
        guard continuation == nil else { throw LocationError.failed }
        switch manager.authorizationStatus {
        case .denied, .restricted:
            throw LocationError.denied
        default:
            break
        }
        return try await withCheckedThrowingContinuation { cont in
            continuation = cont
            switch manager.authorizationStatus {
            case .notDetermined:
                manager.requestWhenInUseAuthorization()
            default:
                manager.requestLocation()
            }
        }
    }

    private func finish(_ result: Result<(latitude: Double, longitude: Double), Error>) {
        guard let cont = continuation else { return }
        continuation = nil
        cont.resume(with: result)
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in
            guard self.continuation != nil else { return }
            switch status {
            case .authorizedWhenInUse, .authorizedAlways:
                self.manager.requestLocation()
            case .denied, .restricted:
                self.finish(.failure(LocationError.denied))
            default:
                break
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let last = locations.last else { return }
        let lat = OpenMeteo.rounded(last.coordinate.latitude)
        let lon = OpenMeteo.rounded(last.coordinate.longitude)
        Task { @MainActor in self.finish(.success((lat, lon))) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        let denied = (error as? CLError)?.code == .denied
        Task { @MainActor in self.finish(.failure(denied ? LocationError.denied : LocationError.failed)) }
    }
}
