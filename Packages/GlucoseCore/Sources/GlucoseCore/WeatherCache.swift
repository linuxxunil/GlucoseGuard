import Foundation

/// Daily temperatures already fetched, keyed by rounded location and day.
/// A different (rounded) location never reads another location's entries.
public struct WeatherCache: Codable, Equatable, Sendable {
    public private(set) var entries: [String: DailyWeather]

    public init(entries: [String: DailyWeather] = [:]) {
        self.entries = entries
    }

    static func key(latitude: Double, longitude: Double, day: Date, calendar: Calendar) -> String {
        let lat = String(format: "%.2f", OpenMeteo.rounded(latitude))
        let lon = String(format: "%.2f", OpenMeteo.rounded(longitude))
        return "\(lat),\(lon)|\(OpenMeteo.dayString(day, calendar))"
    }

    public mutating func store(_ days: [DailyWeather], latitude: Double, longitude: Double,
                               calendar: Calendar = .current) {
        for d in days {
            entries[Self.key(latitude: latitude, longitude: longitude, day: d.day, calendar: calendar)] = d
        }
    }

    public func weather(on day: Date, latitude: Double, longitude: Double,
                        calendar: Calendar = .current) -> DailyWeather? {
        entries[Self.key(latitude: latitude, longitude: longitude, day: day, calendar: calendar)]
    }

    /// Days in `from...to` with no cached value for this location, oldest first.
    public func missingDays(from: Date, to: Date, latitude: Double, longitude: Double,
                            calendar: Calendar = .current) -> [Date] {
        var out: [Date] = []
        var d = calendar.startOfDay(for: from)
        let last = calendar.startOfDay(for: to)
        while d <= last {
            if weather(on: d, latitude: latitude, longitude: longitude, calendar: calendar) == nil { out.append(d) }
            guard let next = calendar.date(byAdding: .day, value: 1, to: d) else { break }
            d = next
        }
        return out
    }
}
