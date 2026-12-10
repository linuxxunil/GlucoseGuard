import XCTest
@testable import GlucoseCore

final class MealOutcomeCalculatorTests: XCTestCase {
    var cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()
    func at(_ day: Int, _ h: Int, _ m: Int = 0) -> Date {
        cal.date(from: DateComponents(year: 2027, month: 1, day: day, hour: h, minute: m))!
    }

    func series(from start: Date, minutes: Int, value: (Int) -> Double) -> [GlucoseReading] {
        stride(from: 0, through: minutes, by: 3).map {
            GlucoseReading(date: start.addingTimeInterval(Double($0) * 60), mgdl: value($0), source: "x")
        }
    }

    // MARK: outcome

    func testOutcomeMinAndPeak() {
        let t = at(15, 12)
        let r = series(from: t, minutes: 240) { 100 + Double($0) / 3 } // 100 ... 180
        let o = MealOutcomeCalculator.outcome(mealTime: t, readings: r, now: at(15, 17))
        XCTAssertEqual(o?.minMgdl, 100)
        XCTAssertEqual(o?.peakMgdl, 180)
    }

    func testEndGlucoseIsReadingNearestFourHours() {
        let t = at(15, 12)
        let r = series(from: t, minutes: 270) { 100 + Double($0) / 3 } // reading at 240 min = 180
        let o = MealOutcomeCalculator.outcome(mealTime: t, readings: r, now: at(15, 18))
        XCTAssertEqual(o?.endMgdl, 180)
    }

    func testEndGlucoseNilWithoutReadingNearFourHours() {
        let t = at(15, 12)
        var r = series(from: t, minutes: 270) { _ in 100 }
        r.removeAll { $0.date > t.addingTimeInterval(3.4 * 3600) && $0.date < t.addingTimeInterval(4.6 * 3600) }
        // keep enough readings for the window itself
        let o = MealOutcomeCalculator.outcome(mealTime: t, readings: r, now: at(15, 18), minReadings: 10)
        XCTAssertNotNil(o)
        XCTAssertNil(o?.endMgdl)
    }

    func testOutcomeDecodesWithoutEndField() throws {
        let json = #"{"minMgdl":90,"peakMgdl":150}"#
        let o = try JSONDecoder().decode(MealOutcome.self, from: Data(json.utf8))
        XCTAssertNil(o.endMgdl)
        XCTAssertEqual(o.peakMgdl, 150)
    }

    func testNoOutcomeBeforeWindowEnds() {
        let t = at(15, 12)
        let r = series(from: t, minutes: 240) { _ in 120 }
        XCTAssertNil(MealOutcomeCalculator.outcome(mealTime: t, readings: r, now: at(15, 14)))
    }

    func testNoOutcomeWhenTooManyReadingsMissing() {
        let t = at(15, 12)
        let r = series(from: t, minutes: 60) { _ in 120 }
        XCTAssertNil(MealOutcomeCalculator.outcome(mealTime: t, readings: r, now: at(15, 18)))
    }

    // MARK: fasting days

    func nightReadings(day: Int, fastValue: Double, nightValue: Double? = nil) -> [GlucoseReading] {
        let start = at(day, 0)
        return series(from: start, minutes: 7 * 60 - 3) { m in
            if m < 6 * 60, let n = nightValue, m >= 60, m < 90 { return n }
            return fastValue
        }
    }

    func testFastingMeanFromWindow() {
        let r = nightReadings(day: 15, fastValue: 130)
        let days = FastingDayBuilder.days(readings: r, meals: [], now: at(15, 9), lastDays: 1, calendar: cal)
        XCTAssertEqual(days.count, 1)
        XCTAssertEqual(days[0].fastingMeanMgdl ?? 0, 130, accuracy: 1e-9)
        XCTAssertEqual(days[0].overnightLowMgdl, 130)
    }

    func testOvernightLowDetected() {
        let r = nightReadings(day: 15, fastValue: 130, nightValue: 58)
        let days = FastingDayBuilder.days(readings: r, meals: [], now: at(15, 9), lastDays: 1, calendar: cal)
        XCTAssertEqual(days[0].overnightLowMgdl, 58)
    }

    func testTodayNotIncludedUntilFastingWindowIsOver() {
        let r = nightReadings(day: 15, fastValue: 130)
        XCTAssertTrue(FastingDayBuilder.days(readings: r, meals: [], now: at(15, 6), lastDays: 1, calendar: cal).isEmpty)
    }

    func testLateMealBeforeWindowMeansNotFasting() throws {
        let r = nightReadings(day: 15, fastValue: 130)
        let meal = try MealRecord(time: at(15, 1), units: 3) // midnight snack
        let days = FastingDayBuilder.days(readings: r, meals: [meal], now: at(15, 9), lastDays: 1, calendar: cal)
        XCTAssertNil(days[0].fastingMeanMgdl)
    }

    func testEarlierMealDoesNotBlock() throws {
        let r = nightReadings(day: 15, fastValue: 130)
        let meal = try MealRecord(time: at(14, 20), units: 6)
        let days = FastingDayBuilder.days(readings: r, meals: [meal], now: at(15, 9), lastDays: 1, calendar: cal)
        XCTAssertNotNil(days[0].fastingMeanMgdl)
    }

    func testTooFewReadingsGivesNilMean() {
        let r = series(from: at(15, 4), minutes: 30) { _ in 130 }
        let days = FastingDayBuilder.days(readings: r, meals: [], now: at(15, 9), lastDays: 1, calendar: cal)
        XCTAssertNil(days[0].fastingMeanMgdl)
    }

    func testMultipleDaysAreOldestFirst() {
        let r = nightReadings(day: 14, fastValue: 120) + nightReadings(day: 15, fastValue: 140)
        let days = FastingDayBuilder.days(readings: r, meals: [], now: at(15, 9), lastDays: 2, calendar: cal)
        XCTAssertEqual(days.map { $0.fastingMeanMgdl ?? 0 }, [120, 140])
    }
}
