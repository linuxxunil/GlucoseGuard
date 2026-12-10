import XCTest
@testable import GlucoseCore

final class ContextResolverTests: XCTestCase {
    var cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()
    func day(_ m: Int, _ d: Int, hour: Int = 0) -> Date {
        cal.date(from: DateComponents(year: 2027, month: m, day: d, hour: hour))!
    }
    func cycle(_ starts: [Date], bleeding: Int = 5) -> CycleAnalyzer {
        let flow = starts.flatMap { s in
            (0..<bleeding).map { FlowRecord(date: cal.date(byAdding: .day, value: $0, to: s)!, isCycleStart: $0 == 0) }
        }
        return CycleAnalyzer(flow: flow, calendar: cal)
    }
    func temps(_ table: [Date: Double]) -> (Date) -> Double? { { table[self.cal.startOfDay(for: $0)] } }
    func meal(_ time: Date, phase: String? = nil, estimate: Bool? = nil, temp: Double? = nil) throws -> MealRecord {
        try MealRecord(time: time, units: 4, carbs: 50, cyclePhase: phase, temperatureC: temp, cyclePhaseIsEstimate: estimate)
    }

    // 3/1 period start, 28-day cycle observed (next start 3/29) -> 3/20 is cycle day 20: luteal, actual.
    var knownCycle: CycleAnalyzer { cycle([day(3, 1), day(3, 29)]) }

    func testLutealDayWith29Degrees() {
        let ctx = ContextResolver.resolve(date: day(3, 20, hour: 12), cycle: knownCycle,
                                          temperature: temps([day(3, 20): 29]), calendar: cal)
        XCTAssertEqual(ctx.phase, .luteal)
        XCTAssertEqual(ctx.phaseIsEstimate, false)
        XCTAssertEqual(ctx.temperatureC, 29)
    }

    func testBackdatedMealUsesItsOwnDay() {
        let table = [day(3, 5): 18.0, day(3, 8): 25.0]
        let ctx = ContextResolver.resolve(date: day(3, 5, hour: 19), cycle: knownCycle,
                                          temperature: temps(table), calendar: cal)
        XCTAssertEqual(ctx.phase, .menstrual)
        XCTAssertEqual(ctx.temperatureC, 18)
    }

    func testNoCycleDataLeavesPhaseEmptyButKeepsTemperature() {
        let ctx = ContextResolver.resolve(date: day(3, 5), cycle: nil,
                                          temperature: temps([day(3, 5): 20]), calendar: cal)
        XCTAssertNil(ctx.phase)
        XCTAssertNil(ctx.phaseIsEstimate)
        XCTAssertEqual(ctx.temperatureC, 20)
    }

    func testOfflineLeavesTemperatureEmpty() {
        let ctx = ContextResolver.resolve(date: day(3, 5), cycle: knownCycle, temperature: temps([:]), calendar: cal)
        XCTAssertNil(ctx.temperatureC)
        XCTAssertEqual(ctx.phase, .menstrual)
    }

    func testCurrentCyclePhaseIsMarkedEstimate() {
        let ctx = ContextResolver.resolve(date: day(3, 20), cycle: cycle([day(3, 1)]), temperature: temps([:]), calendar: cal)
        XCTAssertEqual(ctx.phaseIsEstimate, true)
    }

    func testBackfillAddsTemperatureLater() throws {
        let m = try meal(day(3, 5, hour: 12), phase: "menstrual", estimate: false)
        let r = ContextResolver.backfill([m], cycle: knownCycle, temperature: temps([day(3, 5): 22]), calendar: cal)
        XCTAssertTrue(r.changed)
        XCTAssertEqual(r.meals[0].temperatureC, 22)
        XCTAssertEqual(r.meals[0].cyclePhase, "menstrual")
    }

    func testBackfillAddsPhaseAfterPeriodStartIsAdded() throws {
        let m = try meal(day(3, 10, hour: 12), temp: 20)
        let before = ContextResolver.backfill([m], cycle: nil, temperature: temps([:]), calendar: cal)
        XCTAssertFalse(before.changed)
        let after = ContextResolver.backfill([m], cycle: knownCycle, temperature: temps([:]), calendar: cal)
        XCTAssertTrue(after.changed)
        XCTAssertEqual(after.meals[0].cyclePhase, "follicular")
        XCTAssertEqual(after.meals[0].cyclePhaseIsEstimate, false)
        XCTAssertEqual(after.meals[0].temperatureC, 20)
    }

    func testEstimateIsReplacedByActualPhase() throws {
        // 3/20 was predicted (cycle length 28 -> luteal) while only 3/1 was known; a period starting
        // 3/16 is then recorded, so 3/20 is cycle day 5: menstrual? bleeding 5 days -> day 5 menstrual.
        let m = try meal(day(3, 20, hour: 12), phase: "luteal", estimate: true, temp: 20)
        let updated = cycle([day(3, 1), day(3, 16), day(4, 13)])
        let r = ContextResolver.backfill([m], cycle: updated, temperature: temps([:]), calendar: cal)
        XCTAssertTrue(r.changed)
        XCTAssertEqual(r.meals[0].cyclePhase, "menstrual")
        XCTAssertEqual(r.meals[0].cyclePhaseIsEstimate, false)
    }

    func testEstimateStaysWhenStillOnlyPredicted() throws {
        let m = try meal(day(3, 20, hour: 12), phase: "luteal", estimate: true, temp: 20)
        let r = ContextResolver.backfill([m], cycle: cycle([day(3, 1)]), temperature: temps([:]), calendar: cal)
        XCTAssertFalse(r.changed)
        XCTAssertEqual(r.meals[0], m)
    }

    func testExistingValuesAreNeverOverwritten() throws {
        let m = try meal(day(3, 20, hour: 12), phase: "follicular", estimate: false, temp: 31)
        let r = ContextResolver.backfill([m], cycle: knownCycle, temperature: temps([day(3, 20): 10]), calendar: cal)
        XCTAssertFalse(r.changed)
        XCTAssertEqual(r.meals[0].cyclePhase, "follicular")
        XCTAssertEqual(r.meals[0].temperatureC, 31)
    }

    func testLegacyPhaseWithoutFlagIsNotOverwritten() throws {
        let m = try meal(day(3, 20, hour: 12), phase: "follicular", estimate: nil, temp: 25)
        let r = ContextResolver.backfill([m], cycle: knownCycle, temperature: temps([:]), calendar: cal)
        XCTAssertFalse(r.changed)
    }

    func testBackfillOnlyTouchesMealsThatNeedIt() throws {
        let done = try meal(day(3, 5, hour: 12), phase: "menstrual", estimate: false, temp: 21)
        let needs = try meal(day(3, 6, hour: 12), phase: "menstrual", estimate: false)
        let r = ContextResolver.backfill([done, needs], cycle: knownCycle,
                                         temperature: temps([day(3, 5): 99, day(3, 6): 23]), calendar: cal)
        XCTAssertEqual(r.meals[0], done)
        XCTAssertEqual(r.meals[1].temperatureC, 23)
    }

    func testUsabilityIsIndependentOfContextFields() throws {
        let pre = PreMealGlucose(mgdl: 120, measuredAt: day(3, 5, hour: 12).addingTimeInterval(-300),
                                 origin: .health, sourceName: "x", trend: .steady, wasFresh: true)
        let plain = try MealRecord(time: day(3, 5, hour: 12), units: 4, carbs: 50, preGlucose: pre, mealType: .lunch)
        var withContext = plain
        withContext.cyclePhase = "luteal"
        withContext.cyclePhaseIsEstimate = true
        withContext.temperatureC = 30
        let ev = RecordQualityEvaluator()
        XCTAssertEqual(ev.evaluate(plain, among: [plain], events: []),
                       ev.evaluate(withContext, among: [withContext], events: []))
        XCTAssertTrue(ev.evaluate(plain, among: [plain], events: []).usable)
    }
}
