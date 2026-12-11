import XCTest
@testable import GlucoseCore

final class DailyProfileTests: XCTestCase {
    func cal(_ tz: String) -> Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: tz)!
        return c
    }

    func testPercentileInterpolates() {
        let s = (1...11).map(Double.init)   // 1...11
        XCTAssertEqual(DailyProfile.percentile(s, 0.5), 6)
        XCTAssertEqual(DailyProfile.percentile(s, 0.25), 3.5)
        XCTAssertEqual(DailyProfile.percentile(s, 0.95), 10.5, accuracy: 1e-9)
        XCTAssertEqual(DailyProfile.percentile([7], 0.9), 7)
    }

    func testHoursWithFewReadingsAreEmpty() throws {
        let utc = cal("UTC")
        let day = utc.date(from: DateComponents(year: 2027, month: 3, day: 1))!
        var readings: [GlucoseReading] = []
        // 8:00 hour: 20 readings 100...119; 3:00 hour: 6 readings.
        for i in 0..<20 { readings.append(GlucoseReading(date: day.addingTimeInterval(8 * 3600 + Double(i) * 180), mgdl: 100 + Double(i))) }
        for i in 0..<6 { readings.append(GlucoseReading(date: day.addingTimeInterval(3 * 3600 + Double(i) * 180), mgdl: 90)) }
        let profile = DailyProfile.compute(readings: readings, start: day, end: day.addingTimeInterval(86_400), calendar: utc)
        XCTAssertEqual(profile.count, 24)
        XCTAssertNil(profile[3])
        let eight = try XCTUnwrap(profile[8])
        XCTAssertEqual(eight.count, 20)
        XCTAssertEqual(eight.p50, 109.5, accuracy: 1e-9)
        XCTAssertEqual(eight.p5, 100.95, accuracy: 1e-9)
    }

    func testUsesCalendarTimeZone() {
        let utc = cal("UTC")
        let day = utc.date(from: DateComponents(year: 2027, month: 3, day: 1, hour: 0))!
        let readings = (0..<12).map { GlucoseReading(date: day.addingTimeInterval(Double($0) * 180), mgdl: 120) }
        let taipei = DailyProfile.compute(readings: readings, start: day, end: day.addingTimeInterval(3600), calendar: cal("Asia/Taipei"))
        XCTAssertNotNil(taipei[8])   // 00:00 UTC is 08:00 in Taipei
        XCTAssertNil(taipei[0])
    }
}
