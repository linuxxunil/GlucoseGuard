import XCTest
@testable import GlucoseCore

final class CycleSourcesTests: XCTestCase {
    var cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()
    func day(_ m: Int, _ d: Int, hour: Int = 0) -> Date {
        cal.date(from: DateComponents(year: 2027, month: m, day: d, hour: hour))!
    }

    func testManualOnly() {
        let r = CycleSources.merge(health: [], manualStarts: [day(3, 1, hour: 15)], calendar: cal)
        XCTAssertEqual(r, [FlowRecord(date: day(3, 1), isCycleStart: true)])
    }

    func testHealthOnlyKeepsFlags() {
        let h = [FlowRecord(date: day(3, 1), isCycleStart: true), FlowRecord(date: day(3, 2))]
        XCTAssertEqual(CycleSources.merge(health: h, manualStarts: [], calendar: cal), h)
    }

    func testSameDayIsNotDuplicated() {
        let h = [FlowRecord(date: day(3, 1), isCycleStart: false)]
        let r = CycleSources.merge(health: h, manualStarts: [day(3, 1, hour: 9)], calendar: cal)
        XCTAssertEqual(r.count, 1)
        XCTAssertTrue(r[0].isCycleStart)
    }

    func testDuplicateHealthDaysCollapse() {
        let h = [FlowRecord(date: day(3, 1, hour: 8)), FlowRecord(date: day(3, 1, hour: 20), isCycleStart: true)]
        let r = CycleSources.merge(health: h, manualStarts: [], calendar: cal)
        XCTAssertEqual(r.count, 1)
        XCTAssertTrue(r[0].isCycleStart)
    }

    func testManualStartBeginsNewPeriodWithinSevenDayGap() {
        // Health has 3/1–3/2 bleeding; the user says a new period started 3/6
        // (a 4-day gap would otherwise merge into the same period).
        let h = [FlowRecord(date: day(3, 1)), FlowRecord(date: day(3, 2)), FlowRecord(date: day(3, 7))]
        let withoutManual = CycleAnalyzer(flow: CycleSources.merge(health: h, manualStarts: [], calendar: cal), calendar: cal)
        XCTAssertEqual(withoutManual.periods.count, 1)
        let merged = CycleSources.merge(health: h, manualStarts: [day(3, 6)], calendar: cal)
        let a = CycleAnalyzer(flow: merged, calendar: cal)
        XCTAssertEqual(a.periods.map(\.start), [day(3, 1), day(3, 6)])
    }

    func testOutputSortedByDate() {
        let r = CycleSources.merge(health: [FlowRecord(date: day(3, 9))], manualStarts: [day(3, 1)], calendar: cal)
        XCTAssertEqual(r.map(\.date), [day(3, 1), day(3, 9)])
    }
}
