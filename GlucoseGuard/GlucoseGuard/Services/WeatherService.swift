import Foundation
import GlucoseCore

/// Daily temperatures from Open-Meteo, cached on the phone.
///
/// Only the location rounded to two decimals, a date range and the temperature fields are sent
/// (see `OpenMeteo`). When weather is switched off nothing is requested. Failures never block
/// recording: the cache is used and missing days are fetched on a later refresh.
@MainActor
final class WeatherService {
    private(set) var cache: WeatherCache
    private let fileURL: URL
    private let session: URLSession

    init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let directory = base.appendingPathComponent("GlucoseGuard", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        fileURL = directory.appendingPathComponent("weather-cache.json")
        if let data = try? Data(contentsOf: fileURL),
           let loaded = try? JSONDecoder().decode(WeatherCache.self, from: data) {
            cache = loaded
        } else {
            cache = WeatherCache()
        }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 15
        configuration.waitsForConnectivity = false
        session = URLSession(configuration: configuration)
    }

    /// Cached mean temperature of `day` at the configured location, if known.
    func temperature(on day: Date, settings: ContextSettings) -> Double? {
        guard settings.weatherEnabled else { return nil }
        return cache.weather(on: day, latitude: settings.latitude, longitude: settings.longitude)?.meanC
    }

    /// Fetches the days in `days` that are not cached yet. Returns true when the cache gained data.
    @discardableResult
    func refresh(days: [Date], settings: ContextSettings, now: Date = .now) async -> Bool {
        guard settings.weatherEnabled, !days.isEmpty else { return false }
        let calendar = Calendar.current
        let wanted = Set(days.map { calendar.startOfDay(for: $0) }).filter { $0 <= calendar.startOfDay(for: now) }
        guard let first = wanted.min(), let last = wanted.max() else { return false }
        let missing = cache.missingDays(from: first, to: last,
                                        latitude: settings.latitude, longitude: settings.longitude)
            .filter { wanted.contains($0) }
        guard let from = missing.min(), let to = missing.max() else { return false }

        var gained = false
        for url in OpenMeteo.requests(from: from, to: to, today: now,
                                      latitude: settings.latitude, longitude: settings.longitude) {
            guard let (data, response) = try? await session.data(from: url),
                  (response as? HTTPURLResponse)?.statusCode == 200 else { continue }
            let parsed = OpenMeteo.parse(data)
            guard !parsed.isEmpty else { continue }
            cache.store(parsed, latitude: settings.latitude, longitude: settings.longitude)
            gained = true
        }
        if gained { save() }
        return gained
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(cache) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }
}
