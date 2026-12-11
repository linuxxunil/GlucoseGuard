import XCTest
@testable import GlucoseCore

final class DosingPhaseTests: XCTestCase {
    var cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()
    func day(_ m: Int, _ d: Int) -> Date { cal.date(from: DateComponents(year: 2027, month: m, day: d))! }
    func plus(_ date: Date, _ n: Int) -> Date { cal.date(byAdding: .day, value: n, to: date)! }

    func analyzer(_ periods: [PeriodRecord], health: [FlowRecord] = [], baseline: CycleBaseline? = nil) -> CycleAnalyzer {
        CycleAnalyzer.build(health: health, periods: periods, baseline: baseline, calendar: cal)!
    }

    func phases(_ a: CycleAnalyzer, from start: Date, days: Int) -> [DosingPhase?] {
        (0..<days).map { a.dosingDay(for: plus(start, $0))?.phase }
    }

    func testTwentyEightDayCycleSegments() {
        let a = analyzer([PeriodRecord(start: day(3, 1), end: day(3, 5)), PeriodRecord(start: day(3, 29), end: day(4, 2))])
        let p = phases(a, from: day(3, 1), days: 28)
        XCTAssertEqual(Array(p[0..<5]), Array(repeating: .menstrual, count: 5))
        XCTAssertEqual(Array(p[5..<12]), Array(repeating: .follicular, count: 7))
        XCTAssertEqual(Array(p[12..<15]), Array(repeating: .ovulatory, count: 3))
        XCTAssertEqual(Array(p[15..<21]), Array(repeating: .earlyLuteal, count: 6))
        XCTAssertEqual(Array(p[21..<28]), Array(repeating: .lateLuteal, count: 7))
        XCTAssertEqual(a.dosingDay(for: day(3, 10))?.isPredicted, false)
        XCTAssertEqual(a.dosingDay(for: day(3, 10))?.lateLutealStartDay, 22)
    }

    func testThirtyTwoDayCycle() {
        let a = analyzer([PeriodRecord(start: day(3, 1), end: day(3, 4)), PeriodRecord(start: day(4, 2), end: day(4, 5))])
        let p = phases(a, from: day(3, 1), days: 32)
        XCTAssertEqual(p[3], .menstrual)
        XCTAssertEqual(p[4], .follicular)       // day 5
        XCTAssertEqual(p[15], .follicular)      // day 16
        XCTAssertEqual(p[16], .ovulatory)       // day 17 (ovulation day 18)
        XCTAssertEqual(p[18], .ovulatory)       // day 19
        XCTAssertEqual(p[19], .earlyLuteal)     // day 20
        XCTAssertEqual(p[24], .earlyLuteal)     // day 25
        XCTAssertEqual(p[25], .lateLuteal)      // day 26
        XCTAssertEqual(p[31], .lateLuteal)      // day 32
    }

    func testMissingEndUsesEstimatedPeriodLength() {
        let base = CycleBaseline(typicalCycleLength: 28, typicalPeriodLength: 4)!
        let a = analyzer([PeriodRecord(start: day(3, 1))], baseline: base)
        XCTAssertEqual(a.dosingDay(for: day(3, 4))?.phase, .menstrual)
        XCTAssertEqual(a.dosingDay(for: day(3, 5))?.phase, .follicular)
    }

    func testCurrentCycleIsPredictedAndUsesBaselineLength() {
        let base = CycleBaseline(typicalCycleLength: 30, typicalPeriodLength: 5)!
        let a = analyzer([PeriodRecord(start: day(3, 1), end: day(3, 5))], baseline: base)
        let d = a.dosingDay(for: day(3, 20))
        XCTAssertEqual(d?.isPredicted, true)
        XCTAssertEqual(d?.cycleLength, 30)
    }

    func testBeyondPredictedLengthIsUnknown() {
        let a = analyzer([PeriodRecord(start: day(3, 1), end: day(3, 5))])   // default 28
        XCTAssertNotNil(a.dosingDay(for: day(3, 28)))
        XCTAssertNil(a.dosingDay(for: day(3, 29)))
        XCTAssertNil(a.dosingDay(for: day(3, 30)))
    }

    func testBeforeFirstPeriodIsUnknown() {
        XCTAssertNil(analyzer([PeriodRecord(start: day(3, 1))]).dosingDay(for: day(2, 27)))
    }

    func testHealthAndLoggedDaysMergeWithoutDuplicates() {
        let health = (1...5).map { FlowRecord(date: day(3, $0)) }
        let merged = CycleSources.merge(health: health, periods: [PeriodRecord(start: day(3, 1), end: day(3, 5))],
                                        assumedPeriodDays: 5, calendar: cal)
        XCTAssertEqual(merged.count, 5)
        XCTAssertTrue(merged[0].isCycleStart)
        let a = analyzer([PeriodRecord(start: day(3, 1), end: day(3, 5))], health: health)
        XCTAssertEqual(a.periods.count, 1)
        XCTAssertEqual(a.periods[0].bleedingDays, 5)
    }

    func testExpandAndKnownLengths() {
        let periods = [PeriodRecord(start: day(3, 1), end: day(3, 3)), PeriodRecord(start: day(3, 29))]
        let flow = CycleSources.expand(periods, assumedPeriodDays: 4, calendar: cal)
        XCTAssertEqual(flow.count, 7)
        XCTAssertEqual(flow.filter(\.isCycleStart).map(\.date), [day(3, 1), day(3, 29)])
        XCTAssertEqual(CycleSources.knownPeriodLengths(periods, calendar: cal), [3])
    }

    func testAnalyzerUsesWeightedCycleLength() {
        let base = CycleBaseline(typicalCycleLength: 30, typicalPeriodLength: 5)!
        // real cycles 26 and 28 -> (60 + 54) / 4 = 28.5 -> 29
        let a = analyzer([PeriodRecord(start: day(3, 1), end: day(3, 5)),
                          PeriodRecord(start: day(3, 27), end: day(3, 31)),
                          PeriodRecord(start: day(4, 24), end: day(4, 28))], baseline: base)
        XCTAssertEqual(a.actualCycleLengths, [26, 28])
        XCTAssertEqual(a.averageCycleLength, 29)
        XCTAssertEqual(a.completedCycles.count, 2)
        XCTAssertEqual(a.regularity, .unknown)
    }

    func testNoDataBuildsNothing() {
        XCTAssertNil(CycleAnalyzer.build(health: [], periods: [], baseline: nil, calendar: cal))
    }
}
