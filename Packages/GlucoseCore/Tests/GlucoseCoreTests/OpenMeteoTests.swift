import XCTest
@testable import GlucoseCore

final class OpenMeteoTests: XCTestCase {
    var cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()
    func day(_ m: Int, _ d: Int) -> Date {
        cal.date(from: DateComponents(year: 2027, month: m, day: d))!
    }
    func query(_ url: URL) -> [String: String] {
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        return Dictionary(uniqueKeysWithValues: items.map { ($0.name, $0.value ?? "") })
    }

    func testRecentRangeUsesForecastServiceAndOnlyAllowedParameters() {
        let urls = OpenMeteo.requests(from: day(4, 20), to: day(5, 1), today: day(5, 1),
                                      latitude: 25.0330, longitude: 121.5654, calendar: cal)
        XCTAssertEqual(urls.count, 1)
        XCTAssertEqual(urls[0].host, "api.open-meteo.com")
        let q = query(urls[0])
        XCTAssertEqual(Set(q.keys), ["latitude", "longitude", "start_date", "end_date", "daily", "timezone"])
        XCTAssertEqual(q["latitude"], "25.03")
        XCTAssertEqual(q["longitude"], "121.57")
        XCTAssertEqual(q["start_date"], "2027-04-20")
        XCTAssertEqual(q["end_date"], "2027-05-01")
        XCTAssertEqual(q["daily"], "temperature_2m_mean,temperature_2m_max,temperature_2m_min")
        XCTAssertEqual(q["timezone"], "auto")
    }

    func testUrlDoesNotContainFullPrecisionCoordinates() {
        let u = OpenMeteo.requests(from: day(5, 1), to: day(5, 1), today: day(5, 1),
                                   latitude: 25.033012, longitude: 121.565418, calendar: cal)[0]
        XCTAssertFalse(u.absoluteString.contains("25.0330"))
        XCTAssertFalse(u.absoluteString.contains("121.5654"))
    }

    func testOldRangeUsesArchiveService() {
        let urls = OpenMeteo.requests(from: day(1, 1), to: day(1, 10), today: day(5, 1),
                                      latitude: 25.03, longitude: 121.56, calendar: cal)
        XCTAssertEqual(urls.count, 1)
        XCTAssertEqual(urls[0].host, "archive-api.open-meteo.com")
    }

    func testRangeSpanningTheCutoffIsSplit() {
        // today 5/1, cutoff = 60 days earlier = 3/2
        let urls = OpenMeteo.requests(from: day(2, 20), to: day(4, 1), today: day(5, 1),
                                      latitude: 25.03, longitude: 121.56, calendar: cal)
        XCTAssertEqual(urls.count, 2)
        XCTAssertEqual(urls[0].host, "archive-api.open-meteo.com")
        XCTAssertEqual(query(urls[0])["end_date"], "2027-03-01")
        XCTAssertEqual(urls[1].host, "api.open-meteo.com")
        XCTAssertEqual(query(urls[1])["start_date"], "2027-03-02")
    }

    func testReversedRangeProducesNoRequest() {
        XCTAssertTrue(OpenMeteo.requests(from: day(5, 2), to: day(5, 1), today: day(5, 2),
                                         latitude: 25, longitude: 121, calendar: cal).isEmpty)
    }

    func testParseSample() {
        let json = """
        {"latitude":25.03,"daily":{"time":["2027-04-30","2027-05-01"],
         "temperature_2m_mean":[24.5,26.0],"temperature_2m_max":[28.0,30.1],"temperature_2m_min":[21.0,22.0]}}
        """
        let r = OpenMeteo.parse(Data(json.utf8), calendar: cal)
        XCTAssertEqual(r.count, 2)
        XCTAssertEqual(r[0], DailyWeather(day: day(4, 30), meanC: 24.5, maxC: 28.0, minC: 21.0))
        XCTAssertEqual(r[1].meanC, 26.0)
    }

    func testMissingMeanUsesMaxMinAverage() {
        let json = """
        {"daily":{"time":["2027-05-01"],"temperature_2m_mean":[null],
         "temperature_2m_max":[30.0],"temperature_2m_min":[20.0]}}
        """
        let r = OpenMeteo.parse(Data(json.utf8), calendar: cal)
        XCTAssertEqual(r.first?.meanC, 25.0)
    }

    func testDaysWithoutAnyTemperatureAreSkipped() {
        let json = """
        {"daily":{"time":["2027-05-01","2027-05-02","2027-05-03"],
         "temperature_2m_mean":[null,null,20.0],
         "temperature_2m_max":[null,31.0,null],"temperature_2m_min":[null,null,null]}}
        """
        let r = OpenMeteo.parse(Data(json.utf8), calendar: cal)
        XCTAssertEqual(r.map(\.day), [day(5, 3)])
    }

    func testEmptyAndMalformedResponsesDoNotCrash() {
        XCTAssertTrue(OpenMeteo.parse(Data(), calendar: cal).isEmpty)
        XCTAssertTrue(OpenMeteo.parse(Data("not json".utf8), calendar: cal).isEmpty)
        XCTAssertTrue(OpenMeteo.parse(Data("{}".utf8), calendar: cal).isEmpty)
        XCTAssertTrue(OpenMeteo.parse(Data(#"{"daily":{"time":["bad-date"],"temperature_2m_mean":[1]}}"#.utf8), calendar: cal).isEmpty)
        XCTAssertTrue(OpenMeteo.parse(Data(#"{"daily":{"time":["2027-05-01"]}}"#.utf8), calendar: cal).isEmpty)
        XCTAssertTrue(OpenMeteo.parse(Data(#"{"error":true,"reason":"x"}"#.utf8), calendar: cal).isEmpty)
    }
}
