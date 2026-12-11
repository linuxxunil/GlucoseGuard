import XCTest
@testable import GlucoseCore

final class CycleMealFactorEstimatorTests: XCTestCase {
    var cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()
    func day(_ m: Int, _ d: Int) -> Date { cal.date(from: DateComponents(year: 2027, month: m, day: d))! }
    func plus(_ date: Date, days: Int, hours: Int = 0) -> Date {
        cal.date(byAdding: .hour, value: hours, to: cal.date(byAdding: .day, value: days, to: date)!)!
    }

    /// Cycle starts every 28 days from 3/1; `count` starts gives count-1 completed cycles.
    func starts(_ count: Int) -> [Date] { (0..<count).map { plus(day(3, 1), days: 28 * $0) } }

    func analyzer(_ starts: [Date]) -> CycleAnalyzer {
        CycleAnalyzer.build(health: [], periods: starts.map { PeriodRecord(start: $0, end: plus($0, days: 4)) },
                            baseline: nil, calendar: cal)!
    }

    /// Lunch (50 g, pre 120) on the given cycle days of each cycle start.
    func meals(starts: [Date], cycleDays: [Int], units: Double) throws -> [MealRecord] {
        try starts.flatMap { s in
            try cycleDays.map { d in
                let t = plus(s, days: d - 1, hours: 12)
                return try MealRecord(time: t, units: units, carbs: 50,
                                      preGlucose: PreMealGlucose(mgdl: 120, measuredAt: t, origin: .health, wasFresh: true),
                                      mealType: .lunch)
            }
        }
    }

    func good(_ meals: [MealRecord]) -> [UUID: MealOutcome] {
        Dictionary(uniqueKeysWithValues: meals.map { ($0.id, MealOutcome(minMgdl: 90, peakMgdl: 160)) })
    }

    func estimate(lateUnits: Double, cycles: Int = 3) throws -> (CycleMealFactors, CycleAnalyzer) {
        let s = starts(cycles + 1)
        let completed = Array(s.dropLast())
        let all = try meals(starts: completed, cycleDays: [6, 7], units: 6)
            + meals(starts: completed, cycleDays: [22, 23], units: lateUnits)
        let a = analyzer(s)
        return (CycleMealFactorEstimator().estimate(meals: all, outcomes: good(all), events: [], cycle: a), a)
    }

    func testLateLutealFactor() throws {
        let (f, _) = try estimate(lateUnits: 6.6)   // 1.32 vs 1.20 per 10 g
        XCTAssertEqual(f.completedCycles, 3)
        XCTAssertEqual(try XCTUnwrap(f.baselineMedian), 1.2, accuracy: 1e-9)
        let late = try XCTUnwrap(f.phases[.lateLuteal])
        XCTAssertEqual(try XCTUnwrap(late.factor), 1.1, accuracy: 1e-9)
        XCTAssertEqual(late.sampleCount, 6)
        XCTAssertFalse(late.capped)
    }

    func testTwoCyclesOnlyReportProgress() throws {
        let (f, _) = try estimate(lateUnits: 6.6, cycles: 2)
        XCTAssertNil(f.phases[.lateLuteal]?.factor)
        XCTAssertEqual(f.remainingCycles, 1)
        XCTAssertEqual(f.factor(for: .lateLuteal), 1)
    }

    func testLargeDifferenceIsCapped() throws {
        let (f, _) = try estimate(lateUnits: 8.1)   // 1.35
        let late = try XCTUnwrap(f.phases[.lateLuteal])
        XCTAssertEqual(late.factor, 1.2)
        XCTAssertTrue(late.capped)
        XCTAssertEqual(try XCTUnwrap(late.rawRatio), 1.35, accuracy: 1e-9)
    }

    func testLowerBoundCap() throws {
        let (f, _) = try estimate(lateUnits: 4.8)   // 0.8
        XCTAssertEqual(f.phases[.lateLuteal]?.factor, 0.9)
        XCTAssertEqual(f.phases[.lateLuteal]?.capped, true)
    }

    func testSmallDifferenceIsOne() throws {
        let (f, _) = try estimate(lateUnits: 6.18)  // 3%
        XCTAssertEqual(f.phases[.lateLuteal]?.factor, 1)
    }

    func testOvulatoryWithoutDataIsOne() throws {
        let (f, _) = try estimate(lateUnits: 6.6)
        XCTAssertNil(f.phases[.ovulatory]?.factor)
        XCTAssertEqual(f.factor(for: .ovulatory), 1)
    }

    func testMealsInPredictedCycleAreNotCounted() throws {
        let s = starts(4)
        let completed = Array(s.dropLast())
        var all = try meals(starts: completed, cycleDays: [6, 7], units: 6)
            + meals(starts: completed, cycleDays: [22, 23], units: 6.6)
        all += try meals(starts: [s.last!], cycleDays: [22, 23, 24], units: 10)   // current, predicted cycle
        let f = CycleMealFactorEstimator().estimate(meals: all, outcomes: good(all), events: [], cycle: analyzer(s))
        XCTAssertEqual(f.phases[.lateLuteal]?.sampleCount, 6)
        XCTAssertEqual(f.phases[.lateLuteal]?.factor, 1.1)
    }

    func testBadOutcomeMealsAreNotCounted() throws {
        let s = starts(4)
        let completed = Array(s.dropLast())
        let base = try meals(starts: completed, cycleDays: [6, 7], units: 6)
        let late = try meals(starts: completed, cycleDays: [22, 23], units: 6.6)
        var outcomes = good(base + late)
        for m in late.prefix(2) { outcomes[m.id] = MealOutcome(minMgdl: 90, peakMgdl: 240) }
        let f = CycleMealFactorEstimator().estimate(meals: base + late, outcomes: outcomes, events: [], cycle: analyzer(s))
        XCTAssertEqual(f.phases[.lateLuteal]?.sampleCount, 4)
        XCTAssertNil(f.phases[.lateLuteal]?.factor)   // 4 < 5
    }

    func testNoCycleDataGivesNothing() {
        let f = CycleMealFactorEstimator().estimate(meals: [], outcomes: [:], events: [], cycle: nil)
        XCTAssertEqual(f.completedCycles, 0)
        XCTAssertEqual(f.factor(for: .lateLuteal), 1)
    }

    // MARK: today's adjustment

    func testAdjustmentRules() throws {
        let (f, a) = try estimate(lateUnits: 6.6)
        let current = a.periods.last!.start          // predicted cycle, 28 days
        let lateDay = plus(current, days: 21)        // cycle day 22
        XCTAssertNil(f.adjustment(on: lateDay, cycle: a, enabled: false))
        let adj = try XCTUnwrap(f.adjustment(on: lateDay, cycle: a, enabled: true))
        XCTAssertEqual(adj.phase, .lateLuteal)
        XCTAssertEqual(adj.factor, 1.1)
        XCTAssertTrue(adj.note.contains("黃體晚期 ×1.10"))
        XCTAssertNil(f.adjustment(on: plus(current, days: 2), cycle: a, enabled: true))    // menstrual
        XCTAssertNil(f.adjustment(on: plus(current, days: 7), cycle: a, enabled: true))    // follicular
        XCTAssertNil(f.adjustment(on: plus(current, days: 28), cycle: a, enabled: true))   // past predicted period
    }

    func testPeriodStartingEarlyResetsFactor() throws {
        let (f, _) = try estimate(lateUnits: 6.6)
        // A new period is logged on what would have been cycle day 22.
        var periods = starts(4).map { PeriodRecord(start: $0, end: plus($0, days: 4)) }
        let early = plus(starts(4).last!, days: 21)
        periods.append(PeriodRecord(start: early))
        let a = CycleAnalyzer.build(health: [], periods: periods, baseline: nil, calendar: cal)!
        XCTAssertNil(f.adjustment(on: early, cycle: a, enabled: true))
    }

    func testIrregularCycleHalvesIncrease() {
        // cycles of 25, 33 and 27 days -> irregular
        let s = [day(3, 1), plus(day(3, 1), days: 25), plus(day(3, 1), days: 58), plus(day(3, 1), days: 85)]
        let a = analyzer(s)
        XCTAssertEqual(a.regularity, .irregular(spreadDays: 8))
        let factors = CycleMealFactors(
            completedCycles: 3, neededCycles: 3, minSamples: 5, baselineMedian: 1.2, baselineCount: 6,
            phases: [.lateLuteal: PhaseFactor(phase: .lateLuteal, factor: 1.2, rawRatio: 1.2, median: 1.44,
                                             sampleCount: 6, capped: false)])
        let current = s.last!
        let lateDay = plus(current, days: a.dosingDay(for: current)!.lateLutealStartDay - 1)
        let adj = factors.adjustment(on: lateDay, cycle: a, enabled: true)
        XCTAssertEqual(adj?.factor, 1.1)
        XCTAssertEqual(adj?.reducedForIrregularity, true)
    }
}
