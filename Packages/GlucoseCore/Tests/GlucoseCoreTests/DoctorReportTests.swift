import XCTest
@testable import GlucoseCore

final class DoctorReportTests: XCTestCase {
    let cal: Calendar = {
        var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "UTC")!; return c
    }()
    func day(_ m: Int, _ d: Int, _ h: Int = 0) -> Date {
        cal.date(from: DateComponents(year: 2027, month: m, day: d, hour: h))!
    }
    var builder: DoctorReportBuilder { DoctorReportBuilder(calendar: cal) }
    var now: Date { day(3, 31, 10) }

    func input(meals: [MealRecord] = [], outcomes: [UUID: MealOutcome] = [:], longActing: [LongActingEntry] = [],
               readings: [GlucoseReading] = [], settings: InsulinSettings = InsulinSettings(),
               cycle: CycleAnalyzer? = nil, dosing: CycleDosingSettings = CycleDosingSettings(),
               days: Int = 30) -> DoctorReportInput {
        DoctorReportInput(days: days, now: now, readings: readings, meals: meals, outcomes: outcomes, events: [],
                          longActing: longActing, settings: settings, cycle: cycle, cycleDosing: dosing)
    }

    func meal(_ d: Int, _ type: MealType, units: Double, suggested: Double? = nil, carbs: Double? = 50,
              month: Int = 3) throws -> MealRecord {
        let hour = type == .breakfast ? 8 : (type == .lunch ? 12 : 19)
        return try MealRecord(time: day(month, d, hour), units: units, suggestedUnits: suggested, carbs: carbs,
                              mealType: type)
    }

    func testPeriodIsCompleteDaysBeforeToday() {
        let p = builder.period(days: 30, now: now)
        XCTAssertEqual(p.start, day(3, 1))
        XCTAssertEqual(p.end, day(3, 31))
        XCTAssertEqual(DoctorReportBuilder.defaultDays, 30)
        XCTAssertEqual(DoctorReportBuilder.periodChoices, [14, 30, 90])
    }

    func testSettingsKeepRatioSource() {
        var s = InsulinSettings()
        let adopted = day(2, 10)
        s.setRatios(RatioSet().adopting(icr: 12, confidence: .medium, at: adopted), for: .lunch)
        let r = builder.build(input(settings: s))
        XCTAssertEqual(r.settings.ratios[.lunch]?.source, .estimated)
        XCTAssertEqual(r.settings.ratios[.lunch]?.adoptedAt, adopted)
        XCTAssertEqual(r.settings.ratios[.lunch]?.icr, 12)
        XCTAssertNil(r.settings.ratios[.breakfast]?.icr)
        XCTAssertEqual(r.settings.increment, s.increment)
    }

    func testMealRowSuggestionComparison() throws {
        var meals: [MealRecord] = []
        for d in 1...6 { meals.append(try meal(d, .lunch, units: 5, suggested: 5)) }
        for d in 7...9 { meals.append(try meal(d, .lunch, units: 6, suggested: 5)) }
        meals.append(try meal(10, .lunch, units: 3, suggested: 5))
        meals.append(try meal(11, .lunch, units: 4))                     // no suggestion
        let lunch = try XCTUnwrap(builder.build(input(meals: meals)).meals.first { $0.mealType == .lunch })
        XCTAssertEqual(lunch.count, 11)
        XCTAssertEqual(lunch.asSuggested, 6)
        XCTAssertEqual(lunch.aboveSuggested, 3)
        XCTAssertEqual(lunch.belowSuggested, 1)
        XCTAssertEqual(lunch.deviationMedian, 1)
        XCTAssertEqual(lunch.carbsMedian, 50)
        XCTAssertEqual(lunch.unitsMedian, 5)
        XCTAssertEqual(lunch.unitsPer10gMedian, 1)
    }

    func testFewMealsHaveNoMedians() throws {
        let meals = [try meal(1, .breakfast, units: 4), try meal(2, .breakfast, units: 5)]
        let b = try XCTUnwrap(builder.build(input(meals: meals)).meals.first { $0.mealType == .breakfast })
        XCTAssertEqual(b.count, 2)
        XCTAssertFalse(b.hasEnoughData)
        XCTAssertNil(b.unitsMedian)
        XCTAssertNil(b.unitsPer10gMedian)
    }

    func testMealsOutsidePeriodAreExcluded() throws {
        let meals = [try meal(20, .dinner, units: 5, month: 2), try meal(31, .dinner, units: 5),
                     try meal(5, .dinner, units: 5)]
        let d = try XCTUnwrap(builder.build(input(meals: meals)).meals.first { $0.mealType == .dinner })
        XCTAssertEqual(d.count, 1)
    }

    func testOutcomesInTargetAndLows() throws {
        let meals = try (1...4).map { try meal($0, .dinner, units: 5) }
        let outcomes: [UUID: MealOutcome] = [
            meals[0].id: MealOutcome(minMgdl: 90, peakMgdl: 170),
            meals[1].id: MealOutcome(minMgdl: 100, peakMgdl: 220),
            meals[2].id: MealOutcome(minMgdl: 62, peakMgdl: 150),
        ]
        let d = try XCTUnwrap(builder.build(input(meals: meals, outcomes: outcomes)).meals.first { $0.mealType == .dinner })
        XCTAssertEqual(d.outcomeCount, 3)
        XCTAssertEqual(try XCTUnwrap(d.inTargetShare), 1.0 / 3, accuracy: 1e-9)
        XCTAssertEqual(d.lowsAfter, 1)
    }

    func testLongActingDaysAndCounts() {
        let entries = [LongActingEntry(time: day(3, 2, 22), units: 20, suggestedUnits: 20),
                       LongActingEntry(time: day(3, 3, 22), units: 21, suggestedUnits: 20),
                       LongActingEntry(time: day(3, 4, 22), units: 18, suggestedUnits: 20),
                       LongActingEntry(time: day(3, 5, 22), units: 20)]
        let la = builder.build(input(longActing: entries)).longActing
        XCTAssertEqual(la.days.count, 30)
        XCTAssertEqual(la.days.first?.day, day(3, 1))
        XCTAssertNil(la.days[0].units)
        XCTAssertEqual(la.days[1].units, 20)
        XCTAssertEqual(la.days[2].suggested, 20)
        XCTAssertNil(la.days[1].fastingMean)
        XCTAssertNil(la.days[1].planState)
        XCTAssertEqual(la.asSuggested, 1)
        XCTAssertEqual(la.aboveSuggested, 1)
        XCTAssertEqual(la.belowSuggested, 1)
    }

    func testCGMUsesPeriodOnly() {
        let readings = [GlucoseReading(date: day(3, 10, 8), mgdl: 120),
                        GlucoseReading(date: day(3, 31, 8), mgdl: 40)]
        let r = builder.build(input(readings: readings))
        XCTAssertEqual(r.cgm.readingCount, 1)
        XCTAssertEqual(r.profile.count, 24)
    }

    func testNoCycleDataOmitsSection() {
        XCTAssertNil(builder.build(input()).cycle)
    }

    func testCycleSectionShowsSwitches() throws {
        let flow = [FlowRecord(date: day(1, 1), isCycleStart: true), FlowRecord(date: day(1, 29), isCycleStart: true),
                    FlowRecord(date: day(2, 26), isCycleStart: true)]
        let cycle = CycleAnalyzer(flow: flow, calendar: cal)
        let r = builder.build(input(cycle: cycle, dosing: CycleDosingSettings(mealFactorEnabled: false,
                                                                              longActingPlanEnabled: true)))
        let c = try XCTUnwrap(r.cycle)
        XCTAssertFalse(c.mealFactorEnabled)
        XCTAssertTrue(c.longActingPlanEnabled)
        XCTAssertEqual(c.completedCycles, 2)
        XCTAssertEqual(c.planStatus, .insufficientCycles(have: 2, need: 3))
    }

    func testThresholdsComeFromParameters() {
        let t = builder.build(input()).thresholds
        XCTAssertTrue(t.contains(ReportThreshold(name: "週期餐前係數上下限", value: "0.9–1.2")))
        XCTAssertTrue(t.contains { $0.value == "≥ 20 mg/dL" })
        XCTAssertTrue(t.contains { $0.name.contains("提前") && $0.value == "3 天" })
        XCTAssertTrue(t.contains { $0.name == "低血糖門檻" && $0.value == "70 mg/dL" })
    }
}
