import Foundation

/// Builds Open-Meteo requests and parses their replies. No networking here.
///
/// Privacy: the only values placed in a URL are the location rounded to two decimals,
/// the date range and the requested temperature fields.
public enum OpenMeteo {
    static let forecastHost = "api.open-meteo.com"
    static let forecastPath = "/v1/forecast"
    static let archiveHost = "archive-api.open-meteo.com"
    static let archivePath = "/v1/archive"
    /// Days back from today that the forecast service still serves reliably;
    /// older days come from the (delayed) historical service.
    public static let recentWindowDays = 60
    static let dailyFields = "temperature_2m_mean,temperature_2m_max,temperature_2m_min"

    public static func rounded(_ value: Double) -> Double {
        (value * 100).rounded() / 100
    }

    /// One or two URLs covering `from...to` (days). Days within the recent window use the
    /// forecast service, older days use the archive service.
    public static func requests(from: Date, to: Date, today: Date,
                                latitude: Double, longitude: Double,
                                calendar: Calendar = .current) -> [URL] {
        let first = calendar.startOfDay(for: from)
        let last = calendar.startOfDay(for: to)
        guard first <= last else { return [] }
        let todayStart = calendar.startOfDay(for: today)
        let cutoff = calendar.date(byAdding: .day, value: -recentWindowDays, to: todayStart)!

        var urls: [URL] = []
        if first < cutoff {
            let archiveEnd = min(last, calendar.date(byAdding: .day, value: -1, to: cutoff)!)
            if let u = url(host: archiveHost, path: archivePath, from: first, to: archiveEnd,
                           latitude: latitude, longitude: longitude, calendar: calendar) { urls.append(u) }
        }
        if last >= cutoff {
            let recentStart = max(first, cutoff)
            if let u = url(host: forecastHost, path: forecastPath, from: recentStart, to: last,
                           latitude: latitude, longitude: longitude, calendar: calendar) { urls.append(u) }
        }
        return urls
    }

    static func url(host: String, path: String, from: Date, to: Date,
                    latitude: Double, longitude: Double, calendar: Calendar) -> URL? {
        var c = URLComponents()
        c.scheme = "https"
        c.host = host
        c.path = path
        c.queryItems = [
            URLQueryItem(name: "latitude", value: String(format: "%.2f", rounded(latitude))),
            URLQueryItem(name: "longitude", value: String(format: "%.2f", rounded(longitude))),
            URLQueryItem(name: "start_date", value: dayString(from, calendar)),
            URLQueryItem(name: "end_date", value: dayString(to, calendar)),
            URLQueryItem(name: "daily", value: dailyFields),
            URLQueryItem(name: "timezone", value: "auto"),
        ]
        return c.url
    }

    static func dayString(_ date: Date, _ calendar: Calendar) -> String {
        let p = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", p.year ?? 0, p.month ?? 0, p.day ?? 0)
    }

    static func parseDay(_ s: String, _ calendar: Calendar) -> Date? {
        let parts = s.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }

    /// Parses a daily response. Days without any temperature are skipped; a missing mean is
    /// replaced by the average of max and min. Malformed input yields an empty list.
    public static func parse(_ data: Data, calendar: Calendar = .current) -> [DailyWeather] {
        guard let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let daily = root["daily"] as? [String: Any],
              let times = daily["time"] as? [String] else { return [] }

        func series(_ key: String) -> [Double?] {
            guard let raw = daily[key] as? [Any] else { return [] }
            return raw.map { ($0 as? NSNumber)?.doubleValue }
        }
        let mean = series("temperature_2m_mean")
        let maxs = series("temperature_2m_max")
        let mins = series("temperature_2m_min")

        var out: [DailyWeather] = []
        for (i, t) in times.enumerated() {
            guard let day = parseDay(t, calendar) else { continue }
            let m = i < mean.count ? mean[i] : nil
            let hi = i < maxs.count ? maxs[i] : nil
            let lo = i < mins.count ? mins[i] : nil
            let value: Double
            if let m { value = m }
            else if let hi, let lo { value = (hi + lo) / 2 }
            else { continue }
            out.append(DailyWeather(day: day, meanC: value, maxC: hi, minC: lo))
        }
        return out
    }
}
