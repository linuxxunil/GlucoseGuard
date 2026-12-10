import XCTest
@testable import GlucoseCore

final class RatioEstimatorTests: XCTestCase {
    let t0 = Date(timeIntervalSince1970: 1_800_000_000)
    let estimator = RatioEstimator()
    var n = 0

    func good(type: MealType = .lunch, carbs: Double? = 60, units: Double = 5, pre: Double = 120,
              fresh: Bool = true, flags: Set<MealFlag> = []) throws -> MealRecord {
        n += 1
        let time = t0.addingTimeInterval(Double(n) * 86400)
        let g = PreMealGlucose(mgdl: pre, measuredAt: time, origin: .health, wasFresh: fresh)
        return try MealRecord(time: time, units: units, carbs: carbs, preGlucose: g, mealType: type, flags: flags)
    }

    func outcomes(_ meals: [MealRecord], min: Double = 90, peak: Double = 160, end: Double? = 110) -> [UUID: MealOutcome] {
        Dictionary(uniqueKeysWithValues: meals.map { ($0.id, MealOutcome(minMgdl: min, peakMgdl: peak, endMgdl: end)) })
    }

    func lunches(_ count: Int, units: Double = 5, carbs: Double = 60) throws -> [MealRecord] {
        try (0..<count).map { _ in try good(carbs: carbs, units: units) }
    }

    func testIcrMedianWithEnoughSamples() throws {
        // carbs 60: units 4,5,5,5,5,5,5,5,6,6 -> ratios 15,12,...; median of sorted ratios
        let units: [Double] = [4, 5, 5, 5, 5, 5, 5, 5, 6, 6]
        let meals = try units.map { try good(units: $0) }
        let e = estimator.estimate(meals: meals, outcomes: outcomes(meals), events: []).icr[.lunch]!
        XCTAssertEqual(e.sampleCount, 10)
        XCTAssertEqual(try XCTUnwrap(e.value), 12, accuracy: 1e-9)
        XCTAssertNotNil(e.q1)
        XCTAssertNil(e.problem)
    }

    func testSevenSamplesOnlyReportProgress() throws {
        let meals = try lunches(7)
        let e = estimator.estimate(meals: meals, outcomes: outcomes(meals), events: []).icr[.lunch]!
        XCTAssertNil(e.value)
        XCTAssertEqual(e.sampleCount, 7)
        XCTAssertEqual(e.remaining, 3)
        XCTAssertEqual(e.problem, .insufficientData)
    }

    func testHighPeakOrLowMinMealsAreExcluded() throws {
        let meals = try lunches(12)
        var o = outcomes(meals)
        o[meals[0].id] = MealOutcome(minMgdl: 90, peakMgdl: 220, endMgdl: 150)
        o[meals[1].id] = MealOutcome(minMgdl: 60, peakMgdl: 150, endMgdl: 100)
        let e = estimator.estimate(meals: meals, outcomes: o, events: []).icr[.lunch]!
        XCTAssertEqual(e.sampleCount, 10)
    }

    func testPreGlucoseOutsideRangeIsExcluded() throws {
        var meals = try lunches(10)
        meals.append(try good(pre: 240))
        let e = estimator.estimate(meals: meals, outcomes: outcomes(meals), events: []).icr[.lunch]!
        XCTAssertEqual(e.sampleCount, 10)
    }

    func testMealsWithoutOutcomeOrCarbsAreExcluded() throws {
        var meals = try lunches(10)
        meals.append(try good(carbs: nil))
        meals.append(try good(carbs: 0))
        var o = outcomes(meals)
        o[meals[0].id] = nil
        let e = estimator.estimate(meals: meals, outcomes: o, events: []).icr[.lunch]!
        XCTAssertEqual(e.sampleCount, 9)
    }

    func testMealTypesAreIndependent() throws {
        let b = try (0..<10).map { _ in try good(type: .breakfast, units: 6) }
        let l = try lunches(3)
        let meals = b + l
        let r = estimator.estimate(meals: meals, outcomes: outcomes(meals), events: []).icr
        XCTAssertEqual(r[.breakfast]?.value, 10)
        XCTAssertNil(r[.lunch]?.value)
        XCTAssertNil(r[.other])
    }

    func testWideSpreadGivesLowConfidence() throws {
        let units: [Double] = [2, 2, 3, 3, 5, 6, 8, 10, 12, 15, 4, 7]
        let meals = try units.map { try good(units: $0) }
        let e = estimator.estimate(meals: meals, outcomes: outcomes(meals), events: []).icr[.lunch]!
        XCTAssertEqual(e.confidence, .low)
    }

    func testTightSpreadAtThresholdIsCappedAtMedium() throws {
        let meals = try lunches(10)
        let e = estimator.estimate(meals: meals, outcomes: outcomes(meals), events: []).icr[.lunch]!
        XCTAssertEqual(e.confidence, .medium)
        let more = try lunches(12)
        let e2 = estimator.estimate(meals: more, outcomes: outcomes(more), events: []).icr[.lunch]!
        XCTAssertEqual(e2.confidence, .high)
    }

    func testImplausibleIcrIsNotOutput() throws {
        let meals = try (0..<10).map { _ in try good(carbs: 15, units: 10) } // 1.5 g/unit
        let e = estimator.estimate(meals: meals, outcomes: outcomes(meals), events: []).icr[.lunch]!
        XCTAssertNil(e.value)
        if case .implausible(let v)? = e.problem { XCTAssertEqual(v, 1.5, accuracy: 1e-9) } else { XCTFail("expected implausible") }
    }

    func correction(pre: Double = 200, units: Double = 2, carbs: Double? = nil) throws -> MealRecord {
        try good(carbs: carbs, units: units, pre: pre)
    }

    func testIsfMedianFromCorrections() throws {
        // pre 200, end 110, 2 units -> 45 per unit
        let meals = try (0..<6).map { _ in try correction() }
        let e = estimator.estimate(meals: meals, outcomes: outcomes(meals), events: []).isf
        XCTAssertEqual(e.sampleCount, 6)
        XCTAssertEqual(try XCTUnwrap(e.value), 45, accuracy: 1e-9)
    }

    func testIsfNeedsFiveSamples() throws {
        let meals = try (0..<4).map { _ in try correction() }
        let e = estimator.estimate(meals: meals, outcomes: outcomes(meals), events: []).isf
        XCTAssertNil(e.value)
        XCTAssertEqual(e.remaining, 1)
    }

    func testIsfExcludesRecordsWithEatingEventOrCarbsOrSmallExcess() throws {
        var meals = try (0..<5).map { _ in try correction() }
        let withEvent = try correction()
        let withCarbs = try correction(carbs: 30)
        let lowPre = try correction(pre: 130)
        meals += [withEvent, withCarbs, lowPre]
        let ev = PossibleMealEvent(time: withEvent.time.addingTimeInterval(2 * 3600))
        let e = estimator.estimate(meals: meals, outcomes: outcomes(meals), events: [ev]).isf
        XCTAssertEqual(e.sampleCount, 5)
    }

    func testIsfExcludesLowOutcomeAndMissingEndAndNoDrop() throws {
        var meals = try (0..<5).map { _ in try correction() }
        let low = try correction()
        let noEnd = try correction()
        let rose = try correction()
        meals += [low, noEnd, rose]
        var o = outcomes(meals)
        o[low.id] = MealOutcome(minMgdl: 60, peakMgdl: 200, endMgdl: 80)
        o[noEnd.id] = MealOutcome(minMgdl: 90, peakMgdl: 200, endMgdl: nil)
        o[rose.id] = MealOutcome(minMgdl: 150, peakMgdl: 260, endMgdl: 250)
        let e = estimator.estimate(meals: meals, outcomes: o, events: []).isf
        XCTAssertEqual(e.sampleCount, 5)
    }

    func testIsfExcludesCorrectionsNearAnotherMeal() throws {
        var meals = try (0..<5).map { _ in try correction() }
        let c = try correction()
        let neighbour = try MealRecord(time: c.time.addingTimeInterval(3600), units: 4, carbs: 40,
                                       preGlucose: PreMealGlucose(mgdl: 120, measuredAt: c.time, origin: .health, wasFresh: true),
                                       mealType: .lunch)
        meals += [c, neighbour]
        let e = estimator.estimate(meals: meals, outcomes: outcomes(meals), events: []).isf
        XCTAssertEqual(e.sampleCount, 5)
    }

    func testQuantileInterpolates() {
        XCTAssertEqual(RatioEstimator.quantile([1, 2, 3, 4], 0.5), 2.5, accuracy: 1e-9)
        XCTAssertEqual(RatioEstimator.quantile([1, 2, 3, 4], 0.25), 1.75, accuracy: 1e-9)
        XCTAssertEqual(RatioEstimator.quantile([7], 0.5), 7)
    }
}
