import XCTest
@testable import GlucoseCore

final class CycleAnalyzerTests: XCTestCase {
    var cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()

    func day(_ month: Int, _ d: Int, year: Int = 2027) -> Date {
        cal.date(from: DateComponents(year: year, month: month, day: d))!
    }

    /// Bleeding records for `count` consecutive days starting at `start`.
    func bleeding(_ start: Date, days count: Int) -> [FlowRecord] {
        (0..<count).map { FlowRecord(date: cal.date(byAdding: .day, value: $0, to: start)!, isCycleStart: $0 == 0) }
    }

    func analyzer(_ flow: [FlowRecord]) -> CycleAnalyzer { CycleAnalyzer(flow: flow, calendar: cal) }

    func testConsecutiveBleedingDaysAreOnePeriod() {
        let a = analyzer(bleeding(day(3, 1), days: 4))
        XCTAssertEqual(a.periods.count, 1)
        XCTAssertEqual(a.periods[0].start, day(3, 1))
        XCTAssertEqual(a.periods[0].bleedingDays, 4)
    }

    func testTwoPeriods() {
        let a = analyzer(bleeding(day(3, 1), days: 4) + bleeding(day(3, 29), days: 5))
        XCTAssertEqual(a.periods.map(\.start), [day(3, 1), day(3, 29)])
    }

    func testGapOfSevenDaysOrLessIsSamePeriod() {
        let flow = [FlowRecord(date: day(3, 1)), FlowRecord(date: day(3, 2)), FlowRecord(date: day(3, 9))]
        XCTAssertEqual(analyzer(flow).periods.count, 1)
        let split = [FlowRecord(date: day(3, 1)), FlowRecord(date: day(3, 10))]
        XCTAssertEqual(analyzer(split).periods.count, 2)
    }

    func testOnlyOnePeriodUsesDefaultCycleLength() {
        XCTAssertEqual(analyzer(bleeding(day(3, 1), days: 5)).averageCycleLength, 28)
    }

    func testNoRecordsUsesDefaultAndNoInfo() {
        let a = analyzer([])
        XCTAssertEqual(a.averageCycleLength, 28)
        XCTAssertNil(a.info(for: day(3, 1)))
        XCTAssertNil(a.lastPeriodStart)
    }

    func testAverageCycleLengthFromRecentCycles() {
        // starts 3/1, 3/29 (28), 4/28 (30)
        let flow = bleeding(day(3, 1), days: 5) + bleeding(day(3, 29), days: 5) + bleeding(day(4, 28), days: 5)
        XCTAssertEqual(analyzer(flow).averageCycleLength, 29)
    }

    func testNinetyDayGapIsNotCounted() {
        // 3/1 -> 5/30 is 90 days: ignored, so the default applies
        let flow = bleeding(day(3, 1), days: 5) + bleeding(day(5, 30), days: 5)
        XCTAssertEqual(analyzer(flow).averageCycleLength, 28)
    }

    func testPhasesOfA28DayCycleWithFiveBleedingDays() {
        let flow = bleeding(day(3, 1), days: 5) + bleeding(day(3, 29), days: 5)
        let a = analyzer(flow)
        func phase(_ cycleDay: Int) -> CyclePhase? {
            a.info(for: cal.date(byAdding: .day, value: cycleDay - 1, to: day(3, 1))!)?.phase
        }
        for d in 1...5 { XCTAssertEqual(phase(d), .menstrual, "day \(d)") }
        for d in 6...12 { XCTAssertEqual(phase(d), .follicular, "day \(d)") }
        for d in 13...15 { XCTAssertEqual(phase(d), .ovulatory, "day \(d)") }
        for d in 16...28 { XCTAssertEqual(phase(d), .luteal, "day \(d)") }
        XCTAssertEqual(a.info(for: day(3, 10))?.isPredicted, false)
    }

    func testCurrentCycleIsMarkedPredicted() {
        let a = analyzer(bleeding(day(3, 1), days: 5))
        let info = a.info(for: day(3, 20))
        XCTAssertEqual(info?.isPredicted, true)
        XCTAssertEqual(info?.cycleDay, 20)
        XCTAssertEqual(info?.cycleLength, 28)
    }

    func testOnlyFirstDayLoggedAssumesFiveBleedingDays() {
        let a = analyzer([FlowRecord(date: day(3, 1), isCycleStart: true)])
        XCTAssertEqual(a.info(for: day(3, 5))?.phase, .menstrual)
        XCTAssertEqual(a.info(for: day(3, 6))?.phase, .follicular)
    }

    func testDaysBeforeFirstRecordHaveNoPhase() {
        let a = analyzer(bleeding(day(3, 1), days: 5))
        XCTAssertNil(a.info(for: day(2, 20)))
    }

    func testPhaseUnknownLongAfterExpectedCycleEnd() {
        let a = analyzer(bleeding(day(3, 1), days: 5))
        XCTAssertNotNil(a.info(for: cal.date(byAdding: .day, value: 34, to: day(3, 1))!)) // day 35
        XCTAssertNil(a.info(for: cal.date(byAdding: .day, value: 35, to: day(3, 1))!))    // day 36
        XCTAssertNil(a.info(for: cal.date(byAdding: .day, value: 39, to: day(3, 1))!))    // day 40
    }

    func testPredictedNextPeriod() {
        let a = analyzer(bleeding(day(3, 1), days: 5))
        XCTAssertEqual(a.predictedNextPeriod, day(3, 29))
    }

    func testTemperatureBands() {
        XCTAssertEqual(TemperatureBand.of(10), .cold)
        XCTAssertEqual(TemperatureBand.of(15), .cool)
        XCTAssertEqual(TemperatureBand.of(21.9), .cool)
        XCTAssertEqual(TemperatureBand.of(22), .warm)
        XCTAssertEqual(TemperatureBand.of(27.9), .warm)
        XCTAssertEqual(TemperatureBand.of(28), .hot)
    }
}
