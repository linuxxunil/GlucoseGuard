import XCTest
@testable import GlucoseCore

final class PeriodRecordTests: XCTestCase {
    var cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()
    func day(_ m: Int, _ d: Int, hour: Int = 0) -> Date {
        cal.date(from: DateComponents(year: 2027, month: m, day: d, hour: hour))!
    }

    func testEndBeforeStartIsRejected() {
        let r = PeriodRecord(start: day(3, 5), end: day(3, 1))
        XCTAssertThrowsError(try PeriodLog.validate(r, among: [], calendar: cal)) {
            XCTAssertEqual($0 as? PeriodRecordError, .endBeforeStart)
        }
    }

    func testSameDayStartAndEndIsAllowed() {
        XCTAssertNoThrow(try PeriodLog.validate(PeriodRecord(start: day(3, 1, hour: 8), end: day(3, 1)),
                                                among: [], calendar: cal))
    }

    func testOverlapIsRejected() {
        let existing = PeriodRecord(start: day(3, 1), end: day(3, 5))
        let new = PeriodRecord(start: day(3, 4), end: day(3, 8))
        XCTAssertThrowsError(try PeriodLog.validate(new, among: [existing], calendar: cal)) {
            XCTAssertEqual($0 as? PeriodRecordError, .overlaps(day(3, 1)))
        }
    }

    func testStartInsideOpenRecordStartDayIsRejected() {
        let open = PeriodRecord(start: day(3, 1))
        XCTAssertThrowsError(try PeriodLog.validate(PeriodRecord(start: day(3, 1, hour: 9)), among: [open], calendar: cal))
        XCTAssertNoThrow(try PeriodLog.validate(PeriodRecord(start: day(3, 29)), among: [open], calendar: cal))
    }

    func testEditingARecordDoesNotConflictWithItself() {
        let r = PeriodRecord(start: day(3, 1), end: day(3, 5))
        var edited = r
        edited.end = day(3, 6)
        XCTAssertNoThrow(try PeriodLog.validate(edited, among: [r], calendar: cal))
    }

    func testAdjacentRecordsAreAllowed() {
        let a = PeriodRecord(start: day(3, 1), end: day(3, 5))
        XCTAssertNoThrow(try PeriodLog.validate(PeriodRecord(start: day(3, 6)), among: [a], calendar: cal))
    }

    func testNormalizedSortsAndStripsTime() {
        let r = PeriodLog.normalized([PeriodRecord(start: day(4, 2, hour: 9)), PeriodRecord(start: day(3, 1, hour: 7), end: day(3, 4, hour: 20))], calendar: cal)
        XCTAssertEqual(r.map(\.start), [day(3, 1), day(4, 2)])
        XCTAssertEqual(r[0].end, day(3, 4))
    }

    func testCodableRoundTrip() throws {
        let r = PeriodRecord(start: day(3, 1), end: day(3, 5))
        XCTAssertEqual(try JSONDecoder().decode(PeriodRecord.self, from: JSONEncoder().encode(r)), r)
        let open = PeriodRecord(start: day(3, 1))
        XCTAssertNil(try JSONDecoder().decode(PeriodRecord.self, from: JSONEncoder().encode(open)).end)
    }
}
