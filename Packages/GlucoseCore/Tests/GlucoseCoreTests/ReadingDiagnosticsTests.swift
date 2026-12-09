import XCTest
@testable import GlucoseCore

final class ReadingDiagnosticsTests: XCTestCase {
    var calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Asia/Taipei")!
        return c
    }()

    func day(_ d: Int) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: d))!
    }

    /// Readings every `step` minutes from `start`, `count` of them.
    func series(from start: Date, every step: Double = 3, count: Int, source: String = "安耐糖") -> [GlucoseReading] {
        (0..<count).map { GlucoseReading(date: start.addingTimeInterval(Double($0) * step * 60), mgdl: 120, source: source) }
    }

    func testFullDayEveryThreeMinutes() {
        // spec: 480 readings, median interval 3, no gaps
        let d = ReadingDiagnostics.diagnose(source: "安耐糖", readings: series(from: day(1), count: 480), calendar: calendar)
        XCTAssertEqual(d.totalCount, 480)
        XCTAssertEqual(d.days.count, 1)
        XCTAssertEqual(d.days[0].count, 480)
        XCTAssertEqual(d.medianIntervalMinutes, 3)
        XCTAssertEqual(d.gapCount, 0)
        XCTAssertNil(d.longestGapMinutes)
        XCTAssertEqual(d.days[0].gapCount, 0)
    }

    func testTwoHourSensorGap() {
        // spec: one 2-hour gap → gap count 1, longest 120 minutes
        let morning = series(from: day(1), count: 200)            // 00:00 – 09:57
        let gapStart = morning.last!.date
        let afternoon = series(from: gapStart.addingTimeInterval(120 * 60), count: 100)
        let d = ReadingDiagnostics.diagnose(source: "安耐糖", readings: (afternoon + morning).shuffled(), calendar: calendar)
        XCTAssertEqual(d.gapCount, 1)
        XCTAssertEqual(d.longestGapMinutes, 120)
        XCTAssertEqual(d.days.first?.gapCount, 1)
        XCTAssertEqual(d.days.first?.longestGapMinutes, 120)
        XCTAssertEqual(d.medianIntervalMinutes, 3)
    }

    func testSixteenMinutesIsAGapButFifteenIsNot() {
        let r = [0.0, 15, 31].map { GlucoseReading(date: day(1).addingTimeInterval($0 * 60), mgdl: 100) }
        let d = ReadingDiagnostics.diagnose(source: "", readings: r, calendar: calendar)
        XCTAssertEqual(d.gapCount, 1)
        XCTAssertEqual(d.longestGapMinutes, 16)
    }

    func testSourcesAreSeparated() {
        let cgm = series(from: day(1), count: 100, source: "安耐糖")
        let meter = series(from: day(1), every: 240, count: 3, source: "Meter")
        let result = ReadingDiagnostics.bySource(cgm + meter, calendar: calendar)
        XCTAssertEqual(result.map(\.source), ["安耐糖", "Meter"])
        XCTAssertEqual(result[0].totalCount, 100)
        XCTAssertEqual(result[0].gapCount, 0)
        XCTAssertEqual(result[1].totalCount, 3)
        XCTAssertEqual(result[1].gapCount, 2)
    }

    func testDailyCountsAcrossDays() {
        let d = ReadingDiagnostics.diagnose(source: "安耐糖", readings: series(from: day(1), count: 960), calendar: calendar)
        XCTAssertEqual(d.days.map(\.count), [480, 480])
        XCTAssertEqual(d.days.map(\.day), [day(1), day(2)])
    }

    func testMinutesSinceLatest() {
        let r = series(from: day(1), count: 2)   // latest at 00:03
        let d = ReadingDiagnostics.diagnose(source: "安耐糖", readings: r, calendar: calendar)
        XCTAssertEqual(d.minutesSinceLatest(now: day(1).addingTimeInterval(9 * 60)), 6)
    }

    func testEmpty() {
        let d = ReadingDiagnostics.diagnose(source: "x", readings: [], calendar: calendar)
        XCTAssertEqual(d.totalCount, 0)
        XCTAssertNil(d.medianIntervalMinutes)
        XCTAssertNil(d.latest)
        XCTAssertTrue(d.days.isEmpty)
    }
}
