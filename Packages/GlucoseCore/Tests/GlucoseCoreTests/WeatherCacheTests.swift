import XCTest
@testable import GlucoseCore

final class WeatherCacheTests: XCTestCase {
    var cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()
    func day(_ m: Int, _ d: Int) -> Date { cal.date(from: DateComponents(year: 2027, month: m, day: d))! }
    func w(_ m: Int, _ d: Int, _ t: Double) -> DailyWeather { DailyWeather(day: day(m, d), meanC: t) }

    func testCachedDaysAreNotMissing() {
        var c = WeatherCache()
        c.store([w(5, 1, 24), w(5, 2, 25)], latitude: 25.03, longitude: 121.56, calendar: cal)
        let missing = c.missingDays(from: day(5, 1), to: day(5, 4), latitude: 25.03, longitude: 121.56, calendar: cal)
        XCTAssertEqual(missing, [day(5, 3), day(5, 4)])
        XCTAssertEqual(c.weather(on: day(5, 2), latitude: 25.03, longitude: 121.56, calendar: cal)?.meanC, 25)
    }

    func testChangingLocationMakesEverythingMissing() {
        var c = WeatherCache()
        c.store([w(5, 1, 24)], latitude: 25.03, longitude: 121.56, calendar: cal)
        XCTAssertNil(c.weather(on: day(5, 1), latitude: 22.63, longitude: 120.30, calendar: cal))
        XCTAssertEqual(c.missingDays(from: day(5, 1), to: day(5, 1), latitude: 22.63, longitude: 120.30, calendar: cal), [day(5, 1)])
    }

    func testOldLocationEntriesStayAvailableForOldLocation() {
        var c = WeatherCache()
        c.store([w(5, 1, 24)], latitude: 25.03, longitude: 121.56, calendar: cal)
        c.store([w(5, 1, 30)], latitude: 22.63, longitude: 120.30, calendar: cal)
        XCTAssertEqual(c.weather(on: day(5, 1), latitude: 25.03, longitude: 121.56, calendar: cal)?.meanC, 24)
        XCTAssertEqual(c.weather(on: day(5, 1), latitude: 22.63, longitude: 120.30, calendar: cal)?.meanC, 30)
    }

    func testRoundedLocationsShareKey() {
        var c = WeatherCache()
        c.store([w(5, 1, 24)], latitude: 25.0330, longitude: 121.5654, calendar: cal)
        XCTAssertNotNil(c.weather(on: day(5, 1), latitude: 25.0299, longitude: 121.5650, calendar: cal))
    }

    func testStoringAgainReplacesValue() {
        var c = WeatherCache()
        c.store([w(5, 1, 24)], latitude: 25.03, longitude: 121.56, calendar: cal)
        c.store([w(5, 1, 26)], latitude: 25.03, longitude: 121.56, calendar: cal)
        XCTAssertEqual(c.weather(on: day(5, 1), latitude: 25.03, longitude: 121.56, calendar: cal)?.meanC, 26)
        XCTAssertEqual(c.entries.count, 1)
    }

    func testCodableRoundTrip() throws {
        var c = WeatherCache()
        c.store([w(5, 1, 24), w(5, 2, 25.5)], latitude: 25.03, longitude: 121.56, calendar: cal)
        let data = try JSONEncoder().encode(c)
        let back = try JSONDecoder().decode(WeatherCache.self, from: data)
        XCTAssertEqual(back, c)
    }

    func testEmptyRangeIsNotMissing() {
        XCTAssertTrue(WeatherCache().missingDays(from: day(5, 2), to: day(5, 1), latitude: 25, longitude: 121, calendar: cal).isEmpty)
    }
}
