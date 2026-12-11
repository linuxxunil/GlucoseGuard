import XCTest
@testable import GlucoseCore

final class CycleLongActingPlannerTests: XCTestCase {
    var cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()
    let t0 = { () -> Date in
        var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "UTC")!
        return c.date(from: DateComponents(year: 2027, month: 3, day: 1))!
    }()
    func plus(_ d: Date, _ n: Int, hours: Int = 0) -> Date {
        cal.date(byAdding: .hour, value: hours, to: cal.date(byAdding: .day, value: n, to: d)!)!
    }

    var planner: CycleLongActingPlanner { CycleLongActingPlanner(settings: InsulinSettings(), calendar: cal) }

    /// Period starts after each length, beginning at t0.
    func starts(_ lengths: [Int]) -> [Date] {
        var out = [t0]
        for l in lengths { out.append(plus(out.last!, l)) }
        return out
    }

    func analyzer(_ starts: [Date]) -> CycleAnalyzer {
        CycleAnalyzer.build(health: [], periods: starts.map { PeriodRecord(start: $0, end: plus($0, 4)) },
                            baseline: nil, calendar: cal)!
    }

    /// One fasting day per calendar day of every cycle: follicular `foll`, late luteal `late`, others 115.
    func fasting(_ a: CycleAnalyzer, until end: Date, foll: Double = 110, late: Double = 135,
                 lateNightLow: Double? = nil, elevatedCycles: Set<Int>? = nil) -> [FastingDay] {
        var out: [FastingDay] = []
        var d = t0
        let cycleStarts = a.periods.map(\.start)
        while d < end {
            if let info = a.dosingDay(for: d) {
                let index = cycleStarts.firstIndex(of: info.cycleStart) ?? 0
                let elevated = elevatedCycles?.contains(index) ?? true
                var mean = 115.0
                var night: Double? = 100
                if info.phase == .follicular { mean = foll }
                if info.phase == .lateLuteal {
                    mean = elevated ? late : foll
                    if let lateNightLow { night = lateNightLow }
                }
                out.append(FastingDay(day: d, fastingMeanMgdl: mean, overnightLowMgdl: night))
            }
            d = plus(d, 1)
        }
        return out
    }

    // MARK: status

    func testAvailableWithThreeElevatedRegularCycles() {
        let s = starts([28, 28, 28])
        let a = analyzer(s)
        guard case .available(let ev) = planner.status(cycle: a, fastingDays: fasting(a, until: s.last!)) else {
            return XCTFail("expected available")
        }
        XCTAssertEqual(ev.cyclesChecked, 3)
        XCTAssertEqual(ev.cyclesElevated, 3)
        XCTAssertEqual(ev.meanDifference ?? 0, 25, accuracy: 1e-9)
    }

    func testTwoCyclesAreNotEnough() {
        let s = starts([28, 28])
        let a = analyzer(s)
        XCTAssertEqual(planner.status(cycle: a, fastingDays: fasting(a, until: s.last!)), .insufficientCycles(have: 2, need: 3))
        XCTAssertEqual(planner.status(cycle: nil, fastingDays: []), .insufficientCycles(have: 0, need: 3))
    }

    func testOnlyOneElevatedCycleIsNoConsistentDifference() {
        let s = starts([28, 28, 28])
        let a = analyzer(s)
        let status = planner.status(cycle: a, fastingDays: fasting(a, until: s.last!, elevatedCycles: [0]))
        guard case .noConsistentDifference(let ev) = status else { return XCTFail("\(status)") }
        XCTAssertEqual(ev.cyclesElevated, 1)
    }

    func testIrregularCyclesOnlyRemind() {
        let s = starts([25, 33, 27])
        let a = analyzer(s)
        guard case .reminderOnly(_, .irregular) = planner.status(cycle: a, fastingDays: fasting(a, until: s.last!)) else {
            return XCTFail("expected reminder for irregular cycles")
        }
    }

    func testNightLowInLateLutealOnlyReminds() {
        let s = starts([28, 28, 28])
        let a = analyzer(s)
        guard case .reminderOnly(_, .overnightLow) =
                planner.status(cycle: a, fastingDays: fasting(a, until: s.last!, lateNightLow: 62)) else {
            return XCTFail("expected reminder for night low")
        }
    }

    // MARK: daily plan (current cycle starts at s.last, predicted 28 days)

    struct Setup {
        let a: CycleAnalyzer
        let current: Date
        let fasting: [FastingDay]
    }

    func setup() -> Setup {
        let s = starts([28, 28, 28])
        let a = analyzer(s)
        return Setup(a: a, current: s.last!, fasting: fasting(a, until: plus(s.last!, 28)))
    }

    func cycleDay(_ s: Setup, _ n: Int, hours: Int = 0) -> Date { plus(s.current, n - 1, hours: hours) }

    func plan(_ s: Setup, day n: Int, doses: [LongActingEntry], fasting: [FastingDay]? = nil,
              illness: [Date] = [], analyzer: CycleAnalyzer? = nil) -> CyclePlanDay {
        planner.plan(on: cycleDay(s, n), cycle: analyzer ?? s.a, fastingDays: fasting ?? s.fasting,
                     longActing: doses, illnessDays: illness)
    }

    func testIncreaseAndReturnSchedule() {
        let s = setup()
        let doses = [LongActingEntry(time: cycleDay(s, 10, hours: 8), units: 20)]
        XCTAssertEqual(plan(s, day: 18, doses: doses).state, .notActive)
        XCTAssertNil(plan(s, day: 18, doses: doses).targetUnits)
        let first = plan(s, day: 19, doses: doses)
        XCTAssertEqual(first.state, .increase(day: 1))
        XCTAssertEqual(first.targetUnits, 21)
        XCTAssertEqual(first.baselineDose, 20)
        XCTAssertEqual(plan(s, day: 25, doses: doses).state, .increase(day: 7))
        XCTAssertEqual(plan(s, day: 25, doses: doses).targetUnits, 21)
        let back = plan(s, day: 26, doses: doses)
        XCTAssertEqual(back.state, .backToBaseline)
        XCTAssertEqual(back.targetUnits, 20)
    }

    func testBaselineIsLastDoseBeforeWindow() {
        let s = setup()
        let doses = [LongActingEntry(time: cycleDay(s, 8, hours: 8), units: 20),
                     LongActingEntry(time: cycleDay(s, 16, hours: 8), units: 22),
                     LongActingEntry(time: cycleDay(s, 19, hours: 8), units: 23)]
        XCTAssertEqual(plan(s, day: 20, doses: doses).baselineDose, 22)
        XCTAssertEqual(plan(s, day: 20, doses: doses).targetUnits, 23)
    }

    func testNoDoseBeforeWindowNeedsBaseline() {
        let s = setup()
        XCTAssertEqual(plan(s, day: 20, doses: []).state, .needsBaseline)
        XCTAssertNil(plan(s, day: 20, doses: []).targetUnits)
    }

    func testNightLowDuringIncreaseCancels() {
        let s = setup()
        let doses = [LongActingEntry(time: cycleDay(s, 10, hours: 8), units: 20)]
        var f = s.fasting
        let lowDay = cycleDay(s, 20)
        f.removeAll { cal.isDate($0.day, inSameDayAs: lowDay) }
        f.append(FastingDay(day: lowDay, fastingMeanMgdl: 120, overnightLowMgdl: 65))
        XCTAssertEqual(plan(s, day: 20, doses: doses, fasting: f).state, .cancelled(.overnightLow))
        let later = plan(s, day: 23, doses: doses, fasting: f)
        XCTAssertEqual(later.state, .cancelled(.overnightLow))
        XCTAssertEqual(later.targetUnits, 20)
    }

    func testLowFastingDuringIncreaseCancels() {
        let s = setup()
        let doses = [LongActingEntry(time: cycleDay(s, 10, hours: 8), units: 20)]
        var f = s.fasting
        let d = cycleDay(s, 21)
        f.removeAll { cal.isDate($0.day, inSameDayAs: d) }
        f.append(FastingDay(day: d, fastingMeanMgdl: 85, overnightLowMgdl: 80))
        XCTAssertEqual(plan(s, day: 22, doses: doses, fasting: f).state, .cancelled(.fastingLow))
    }

    func testIllnessInCycleCancels() {
        let s = setup()
        let doses = [LongActingEntry(time: cycleDay(s, 10, hours: 8), units: 20)]
        XCTAssertEqual(plan(s, day: 21, doses: doses, illness: [cycleDay(s, 15, hours: 12)]).state, .cancelled(.illness))
    }

    func testPeriodStartingEarlyReturnsToBaseline() {
        let s = setup()
        let doses = [LongActingEntry(time: cycleDay(s, 10, hours: 8), units: 20),
                     LongActingEntry(time: cycleDay(s, 23, hours: 8), units: 21)]
        // A new period starts on cycle day 24.
        var periods = starts([28, 28, 28]).map { PeriodRecord(start: $0, end: plus($0, 4)) }
        periods.append(PeriodRecord(start: cycleDay(s, 24)))
        let a = CycleAnalyzer.build(health: [], periods: periods, baseline: nil, calendar: cal)!
        let p = planner.plan(on: cycleDay(s, 24), cycle: a, fastingDays: s.fasting, longActing: doses, illnessDays: [])
        XCTAssertEqual(p.state, .periodStarted)
        XCTAssertEqual(p.targetUnits, 20)
    }

    func testPastPredictedDateReturnsToBaseline() {
        let s = setup()
        let doses = [LongActingEntry(time: cycleDay(s, 10, hours: 8), units: 20),
                     LongActingEntry(time: cycleDay(s, 24, hours: 8), units: 21)]
        let p = plan(s, day: 29, doses: doses)
        XCTAssertEqual(p.state, .periodStarted)
        XCTAssertEqual(p.targetUnits, 20)
    }

    func testAfterReturningNothingMoreIsAsked() {
        let s = setup()
        let doses = [LongActingEntry(time: cycleDay(s, 10, hours: 8), units: 20),
                     LongActingEntry(time: cycleDay(s, 27, hours: 8), units: 20)]
        XCTAssertEqual(plan(s, day: 29, doses: doses).state, .notActive)
    }

    func testNotificationDates() {
        let s = setup()
        let dates = planner.notificationDates(on: cycleDay(s, 5, hours: 10), cycle: s.a)
        XCTAssertEqual(dates?.increase, cycleDay(s, 19))
        XCTAssertEqual(dates?.back, cycleDay(s, 26))
    }

    func testMessages() {
        let s = setup()
        let doses = [LongActingEntry(time: cycleDay(s, 10, hours: 8), units: 20)]
        XCTAssertTrue(plan(s, day: 19, doses: doses).message.contains("加量第 1 天"))
        XCTAssertTrue(plan(s, day: 26, doses: doses).message.contains("回到基準"))
    }
}

final class LongActingCyclePlanMergeTests: XCTestCase {
    let cal: Calendar = {
        var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "UTC")!; return c
    }()
    var suggester: LongActingSuggester { LongActingSuggester(settings: InsulinSettings(), calendar: cal) }

    func days(_ means: [Double], nightLow: Double = 100) -> [FastingDay] {
        let start = cal.date(from: DateComponents(year: 2027, month: 3, day: 1))!
        return means.enumerated().map {
            FastingDay(day: cal.date(byAdding: .day, value: $0.offset, to: start)!, fastingMeanMgdl: $0.element,
                       overnightLowMgdl: nightLow)
        }
    }

    func increaseDay(_ n: Int = 2) -> CyclePlanDay {
        CyclePlanDay(state: .increase(day: n), baselineDose: 20, increment: 1, targetUnits: 21)
    }

    func testPlanOffLeavesDailyUnchanged() {
        let d = days([150, 150, 150])
        XCTAssertEqual(suggester.suggest(previousDose: 20, days: d, cyclePlan: nil),
                       suggester.suggest(previousDose: 20, days: d))
        let notActive = CyclePlanDay(state: .notActive, baselineDose: nil, increment: 0, targetUnits: nil)
        XCTAssertEqual(suggester.suggest(previousDose: 20, days: d, cyclePlan: notActive),
                       suggester.suggest(previousDose: 20, days: d))
    }

    func testPlanSetsTargetWhenDailyMaintains() {
        let s = suggester.suggest(previousDose: 20, days: days([110, 112, 108]), cyclePlan: increaseDay(1))
        XCTAssertEqual(s.units, 21)
        XCTAssertEqual(s.action, .increase)
        XCTAssertEqual(s.cyclePlan?.state, .increase(day: 1))
        XCTAssertTrue(s.message.contains("週期長效計畫"))
    }

    func testPlanPlusDailyIncreaseIsCappedAtBaselinePlusLimit() {
        // Already on 21 (plan day 2), daily rule wants +1 → 22; cap is 20 + 2.
        let s = suggester.suggest(previousDose: 21, days: days([150, 150, 150]), cyclePlan: increaseDay())
        XCTAssertEqual(s.units, 22)
        let big = InsulinSettings()
        var settings = big; settings.longActingAdjustLimit = 2
        let s2 = LongActingSuggester(settings: settings, calendar: cal)
            .suggest(previousDose: 22, days: days([150, 150, 150]), cyclePlan: increaseDay())
        XCTAssertLessThanOrEqual(s2.units ?? 99, 22)
    }

    func testDailyLowProtectionPreventsIncrease() {
        let night = suggester.suggest(previousDose: 20, days: days([110, 110, 110], nightLow: 60), cyclePlan: increaseDay(1))
        XCTAssertEqual(night.units, 20)
        XCTAssertEqual(night.reason, .overnightLow)
        let fasting = suggester.suggest(previousDose: 20, days: days([60, 62, 65]), cyclePlan: increaseDay(1))
        XCTAssertEqual(fasting.units, 19)
    }

    func testBackToBaseline() {
        let back = CyclePlanDay(state: .backToBaseline, baselineDose: 20, increment: 1, targetUnits: 20)
        let s = suggester.suggest(previousDose: 21, days: days([110, 110, 110]), cyclePlan: back)
        XCTAssertEqual(s.units, 20)
        XCTAssertEqual(s.action, .decrease)
    }

    func testNeedsBaselineAddsMessageOnly() {
        let need = CyclePlanDay(state: .needsBaseline, baselineDose: nil, increment: 0, targetUnits: nil)
        let s = suggester.suggest(previousDose: 20, days: days([110, 110, 110]), cyclePlan: need)
        XCTAssertEqual(s.units, 20)
        XCTAssertTrue(s.message.contains("加量前的劑量"))
    }
}
