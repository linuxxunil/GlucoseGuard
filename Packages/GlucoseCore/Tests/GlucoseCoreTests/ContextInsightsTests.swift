import XCTest
@testable import GlucoseCore

final class ContextInsightsTests: XCTestCase {
    var cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()
    let t0 = Date(timeIntervalSince1970: 1_800_000_000)
    let insights = ContextInsights()
    var counter = 0

    /// A usable meal on its own day (days apart, so spacing never interferes).
    func meal(type: MealType = .lunch, units: Double = 5, carbs: Double? = 50,
                       phase: CyclePhase? = nil, temp: Double? = nil) throws -> MealRecord {
        counter += 1
        let time = t0.addingTimeInterval(Double(counter) * 86400)
        let pre = PreMealGlucose(mgdl: 120, measuredAt: time, origin: .health, wasFresh: true)
        return try MealRecord(time: time, units: units, carbs: carbs, preGlucose: pre, mealType: type,
                              cyclePhase: phase?.rawValue, temperatureC: temp, cyclePhaseIsEstimate: phase == nil ? nil : false)
    }

    func run(_ meals: [MealRecord], fasting: [FastingDay] = [], cycle: CycleAnalyzer? = nil) -> ContextInsightsResult {
        insights.compute(meals: meals, events: [], fastingDays: fasting, cycle: cycle, calendar: cal)
    }

    func testMedianPerTenGramsByPhase() throws {
        var m: [MealRecord] = []
        // luteal: units 6,7,8,9,10 with 50 g -> 1.2,1.4,1.6,1.8,2.0 per 10 g, median 1.6
        for u in [6.0, 7, 8, 9, 10] { m.append(try meal(units: u, phase: .luteal)) }
        let r = run(m)
        let lunch = try XCTUnwrap(r.meals.first { $0.mealType == .lunch })
        let luteal = try XCTUnwrap(lunch.byPhase.first { $0.key == .luteal })
        XCTAssertEqual(luteal.count, 5)
        XCTAssertEqual(try XCTUnwrap(luteal.value), 1.6, accuracy: 1e-9)
    }

    func testEvenCountMedianAveragesMiddleTwo() throws {
        var m: [MealRecord] = []
        for u in [5.0, 5, 6, 7, 8, 9] { m.append(try meal(units: u, phase: .follicular)) }
        let g = try XCTUnwrap(run(m).meals.first?.byPhase.first)
        XCTAssertEqual(try XCTUnwrap(g.value), 1.3, accuracy: 1e-9) // (6+7)/2 = 6.5 per 50 g
    }

    func testThreeSamplesHideTheValueButReportCount() throws {
        var m: [MealRecord] = []
        for _ in 0..<3 { m.append(try meal(phase: .ovulatory)) }
        let g = try XCTUnwrap(run(m).meals.first?.byPhase.first)
        XCTAssertEqual(g.count, 3)
        XCTAssertNil(g.value)
        XCTAssertFalse(g.hasEnoughData)
    }

    func testFiveSamplesShow() throws {
        var m: [MealRecord] = []
        for _ in 0..<5 { m.append(try meal(phase: .ovulatory)) }
        XCTAssertTrue(try XCTUnwrap(run(m).meals.first?.byPhase.first).hasEnoughData)
    }

    func testUnknownPhaseStillCountsInTemperatureGroup() throws {
        var m: [MealRecord] = []
        for _ in 0..<5 { m.append(try meal(phase: nil, temp: 30)) }
        let lunch = try XCTUnwrap(run(m).meals.first)
        XCTAssertTrue(lunch.byPhase.isEmpty)
        XCTAssertEqual(lunch.byTemperature.first?.key, .hot)
        XCTAssertEqual(lunch.byTemperature.first?.count, 5)
    }

    func testUnknownTemperatureStillCountsInPhaseGroup() throws {
        var m: [MealRecord] = []
        for _ in 0..<5 { m.append(try meal(phase: .luteal, temp: nil)) }
        let lunch = try XCTUnwrap(run(m).meals.first)
        XCTAssertTrue(lunch.byTemperature.isEmpty)
        XCTAssertEqual(lunch.byPhase.count, 1)
    }

    func testMealTypesAreSeparate() throws {
        var m: [MealRecord] = []
        for _ in 0..<5 { m.append(try meal(type: .breakfast, units: 3, phase: .luteal)) }
        for _ in 0..<5 { m.append(try meal(type: .dinner, units: 8, phase: .luteal)) }
        let r = run(m)
        XCTAssertEqual(r.meals.map(\.mealType), [.breakfast, .dinner])
        XCTAssertEqual(try XCTUnwrap(r.meals[0].byPhase[0].value), 0.6, accuracy: 1e-9)
        XCTAssertEqual(try XCTUnwrap(r.meals[1].byPhase[0].value), 1.6, accuracy: 1e-9)
    }

    func testZeroCarbMealsAreExcluded() throws {
        var m: [MealRecord] = []
        for _ in 0..<5 { m.append(try meal(carbs: 0, phase: .luteal, temp: 30)) }
        XCTAssertTrue(run(m).meals.isEmpty)
    }

    func testUnusableMealsAreExcluded() throws {
        var m: [MealRecord] = []
        for _ in 0..<5 { m.append(try meal(carbs: nil, phase: .luteal)) }
        XCTAssertTrue(run(m).meals.isEmpty)
    }

    func testGroupsAreSortedByPhaseAndBand() throws {
        var m: [MealRecord] = []
        for _ in 0..<2 { m.append(try meal(phase: .luteal, temp: 30)) }
        for _ in 0..<2 { m.append(try meal(phase: .menstrual, temp: 10)) }
        let lunch = try XCTUnwrap(run(m).meals.first)
        XCTAssertEqual(lunch.byPhase.map(\.key), [.menstrual, .luteal])
        XCTAssertEqual(lunch.byTemperature.map(\.key), [.cold, .hot])
    }

    func testFastingByPhase() throws {
        // period 3/1 and 3/29: 3/3 is menstrual, 3/20 is luteal
        let flow = [FlowRecord(date: day(3, 1), isCycleStart: true), FlowRecord(date: day(3, 29), isCycleStart: true)]
        let cycle = CycleAnalyzer(flow: flow, calendar: cal)
        var days: [FastingDay] = []
        for d in 2...6 { days.append(FastingDay(day: day(3, d), fastingMeanMgdl: 100)) }      // menstrual (day 2-5), follicular day 6
        for d in 16...20 { days.append(FastingDay(day: day(3, d), fastingMeanMgdl: 130)) }    // luteal
        days.append(FastingDay(day: day(3, 21), fastingMeanMgdl: nil))                        // no data
        let r = run([], fasting: days, cycle: cycle)
        let luteal = try XCTUnwrap(r.fastingByPhase.first { $0.key == .luteal })
        XCTAssertEqual(luteal.count, 5)
        XCTAssertEqual(try XCTUnwrap(luteal.value), 130, accuracy: 1e-9)
        let menstrual = try XCTUnwrap(r.fastingByPhase.first { $0.key == .menstrual })
        XCTAssertEqual(menstrual.count, 4)
        XCTAssertNil(menstrual.value)  // only 4 days
    }

    func testFastingWithoutCycleDataProducesNoGroups() {
        let days = (1...6).map { FastingDay(day: day(3, $0), fastingMeanMgdl: 100) }
        XCTAssertTrue(run([], fasting: days, cycle: nil).fastingByPhase.isEmpty)
    }

    func day(_ m: Int, _ d: Int) -> Date { cal.date(from: DateComponents(year: 2027, month: m, day: d))! }

    func testFiveDosingPhasesComeFromMealDate() throws {
        // 28-day cycle 3/1–3/28: 3/8 is follicular (6–12), 3/24 late luteal (22–28).
        let flow = [FlowRecord(date: day(3, 1), isCycleStart: true), FlowRecord(date: day(3, 29), isCycleStart: true)]
        let cycle = CycleAnalyzer(flow: flow, calendar: cal)
        var meals: [MealRecord] = []
        for (d, units) in [(8, 5.0), (24, 6.0)] {
            for hour in [8, 13, 19] {
                // One meal per slot, older records without a stored phase.
                let time = day(3, d).addingTimeInterval(Double(hour) * 3600)
                let pre = PreMealGlucose(mgdl: 120, measuredAt: time, origin: .health, wasFresh: true)
                meals.append(try MealRecord(time: time, units: units, carbs: 50, preGlucose: pre, mealType: .lunch))
            }
        }
        let fasting = (22...27).map { FastingDay(day: day(3, $0), fastingMeanMgdl: 140) }
        let insights = ContextInsights(minSamples: 1)
        let r = insights.compute(meals: meals, events: [], fastingDays: fasting, cycle: cycle, calendar: cal)
        let lunch = try XCTUnwrap(r.meals.first)
        XCTAssertEqual(lunch.byDosingPhase.map(\.key), [.follicular, .lateLuteal])
        XCTAssertEqual(try XCTUnwrap(lunch.byDosingPhase.last?.value), 1.2, accuracy: 1e-9)
        XCTAssertEqual(r.fastingByDosingPhase.map(\.key), [.lateLuteal])
        XCTAssertEqual(r.fastingByDosingPhase.first?.count, 6)
    }
}
