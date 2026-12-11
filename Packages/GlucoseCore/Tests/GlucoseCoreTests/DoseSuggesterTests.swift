import XCTest
@testable import GlucoseCore

final class DoseSuggesterTests: XCTestCase {
    let now = Date(timeIntervalSince1970: 1_800_000_000)

    func glucose(_ mgdl: Double, trend: GlucoseTrend? = nil, fresh: Bool = true) -> PreMealGlucose {
        PreMealGlucose(mgdl: mgdl, measuredAt: now, origin: .health, trend: trend, wasFresh: fresh)
    }

    func settings(icr: Double? = 10, isf: Double? = nil, target: Double? = nil, tdd: Double? = nil) -> InsulinSettings {
        var s = InsulinSettings(totalDailyDose: tdd)
        s.setRatios(RatioSet(icr: icr, isf: isf, target: target), for: .lunch)
        return s
    }

    func input(carbs: Double? = 60, bg: PreMealGlucose? = nil, doses: [InsulinDose] = [],
               history: [HistoricalMeal] = []) -> SuggestionInput {
        SuggestionInput(carbs: carbs, glucose: bg ?? glucose(110), mealType: .lunch, now: now,
                        history: history, recentRapidDoses: doses)
    }

    func past(carbs: Double, bg: Double, units: Double, minV: Double = 90, peak: Double = 160) throws -> HistoricalMeal {
        let rec = try MealRecord(time: now.addingTimeInterval(-86400), units: units, carbs: carbs,
                                 preGlucose: glucose(bg), mealType: .lunch)
        return HistoricalMeal(record: rec, outcome: MealOutcome(minMgdl: minV, peakMgdl: peak))
    }

    // MARK: user ratio

    func testSixtyGramsAtIcrTenIsSixUnits() {
        let s = DoseSuggester(settings: settings()).suggest(input())
        XCTAssertEqual(s.units, 6)
        XCTAssertEqual(s.basis, .userRatio(.user))
        XCTAssertEqual(s.confidence, .medium)
        XCTAssertNil(s.withheld)
    }

    func testCorrectionAddedWhenAboveTarget() {
        let s = DoseSuggester(settings: settings(isf: 50, target: 100)).suggest(input(carbs: 60, bg: glucose(200)))
        // 6 + (200-100)/50 = 8
        XCTAssertEqual(s.units, 8)
        XCTAssertEqual(s.correctionPart, 2, accuracy: 1e-9)
    }

    func testNoNegativeCorrectionBelowTarget() {
        let s = DoseSuggester(settings: settings(isf: 50, target: 120)).suggest(input(carbs: 60, bg: glucose(90)))
        XCTAssertEqual(s.correctionPart, 0)
        XCTAssertEqual(s.units, 6)
    }

    func testDoctorRatioHasHighConfidence() {
        var st = InsulinSettings()
        st.setRatios(RatioSet(icr: 10, source: .doctor), for: .lunch)
        XCTAssertEqual(DoseSuggester(settings: st).suggest(input()).confidence, .high)
    }

    func testEstimatedRatioIsLabelledAndConfidenceCapped() {
        var st = InsulinSettings()
        st.setRatios(RatioSet().adopting(icr: 12, confidence: .high, at: now), for: .lunch)
        let s = DoseSuggester(settings: st).suggest(input())
        XCTAssertEqual(s.basis, .userRatio(.estimated))
        XCTAssertEqual(s.confidence, .medium)   // never high without a doctor
        XCTAssertEqual(s.units, 5)

        var low = InsulinSettings()
        low.setRatios(RatioSet().adopting(icr: 12, confidence: .low, at: now), for: .lunch)
        XCTAssertEqual(DoseSuggester(settings: low).suggest(input()).confidence, .low)
    }

    func testEstimatedRatioStillObeysGuards() {
        var st = InsulinSettings()
        st.setRatios(RatioSet().adopting(icr: 3, confidence: .medium, at: now), for: .lunch)
        XCTAssertEqual(DoseSuggester(settings: st).suggest(input(bg: glucose(62))).withheld, .lowGlucose)
        let big = DoseSuggester(settings: st).suggest(input(carbs: 300))   // 100 units wanted
        XCTAssertTrue(big.cappedByMax)
        XCTAssertLessThanOrEqual(try XCTUnwrap(big.units), st.maxSingleDose)
    }

    func testUserAndDoctorSourcesUnchanged() {
        var st = InsulinSettings()
        st.setRatios(RatioSet(icr: 10, source: .user), for: .lunch)
        XCTAssertEqual(DoseSuggester(settings: st).suggest(input()).confidence, .medium)
    }

    // MARK: cycle factor

    func cycleInput(carbs: Double = 60, bg: Double = 110, factor: Double) -> SuggestionInput {
        var i = input(carbs: carbs, bg: glucose(bg))
        i.cycleAdjustment = CycleAdjustment(phase: .lateLuteal, factor: factor, cycles: 4, reducedForIrregularity: false)
        return i
    }

    func testNoCycleAdjustmentLeavesSuggestionUnchanged() {
        let s = DoseSuggester(settings: settings()).suggest(input())
        XCTAssertEqual(s.units, 6)
        XCTAssertNil(s.cycleAdjustment)
    }

    func testCycleFactorScalesMealPartAndIsLabelled() {
        let s = DoseSuggester(settings: settings()).suggest(cycleInput(factor: 1.1))   // 6 x 1.1 = 6.6
        XCTAssertEqual(s.units, 7)
        XCTAssertEqual(s.mealPart, 6.6, accuracy: 1e-9)
        XCTAssertEqual(s.cycleAdjustment?.factor, 1.1)
        XCTAssertTrue(s.notes.contains { $0.contains("黃體晚期 ×1.10（依你 4 個週期的資料）") })
    }

    func testCycleFactorScalesCorrection() {
        let s = DoseSuggester(settings: settings(isf: 50, target: 110)).suggest(cycleInput(carbs: 0, bg: 210, factor: 1.2))
        XCTAssertEqual(s.correctionPart, 2.4, accuracy: 1e-9)
    }

    func testFactorOfOneIsNotShown() {
        let s = DoseSuggester(settings: settings()).suggest(cycleInput(factor: 1))
        XCTAssertNil(s.cycleAdjustment)
        XCTAssertFalse(s.notes.contains { $0.contains("週期調整") })
    }

    func testGuardsStillApplyWithCycleFactor() {
        XCTAssertEqual(DoseSuggester(settings: settings()).suggest(cycleInput(bg: 62, factor: 1.2)).withheld, .lowGlucose)
        let big = DoseSuggester(settings: settings()).suggest(cycleInput(carbs: 300, factor: 1.2))   // 36 wanted
        XCTAssertTrue(big.cappedByMax)
        XCTAssertLessThanOrEqual(big.units ?? 99, settings().maxSingleDose)
    }

    // MARK: guards

    func testLowGlucoseWithholdsSuggestion() {
        let s = DoseSuggester(settings: settings()).suggest(input(bg: glucose(62)))
        XCTAssertNil(s.units)
        XCTAssertEqual(s.withheld, .lowGlucose)
    }

    func testExactlyAtThresholdIsNotWithheld() {
        let s = DoseSuggester(settings: settings()).suggest(input(bg: glucose(70)))
        XCTAssertNotNil(s.units)
    }

    func testFastFallingNearLowWithholds() {
        let s = DoseSuggester(settings: settings()).suggest(input(bg: glucose(95, trend: .fallingFast)))
        XCTAssertEqual(s.withheld, .fallingWithLowGlucose)
        XCTAssertNil(DoseSuggester(settings: settings()).suggest(input(bg: glucose(150, trend: .fallingFast))).withheld)
    }

    func testCappedAtMaxAndFlagged() {
        let s = DoseSuggester(settings: settings()).suggest(input(carbs: 340))
        XCTAssertEqual(s.units, 30)
        XCTAssertTrue(s.cappedByMax)
        XCTAssertTrue(s.notes.contains { $0.contains("上限") })
    }

    func testIOBIsDeducted() {
        let doses = [InsulinDose(time: now.addingTimeInterval(-120 * 60), units: 4)] // 2 U left
        let s = DoseSuggester(settings: settings()).suggest(input(doses: doses))
        XCTAssertEqual(s.iob, 2, accuracy: 1e-9)
        XCTAssertEqual(s.units, 4)
        XCTAssertTrue(s.notes.contains { $0.contains("作用中") })
    }

    func testIOBCannotMakeNegativeDose() {
        let doses = [InsulinDose(time: now, units: 20)]
        XCTAssertEqual(DoseSuggester(settings: settings()).suggest(input(carbs: 10, doses: doses)).units, 0)
    }

    func testStaleGlucoseIsFlaggedAndLowersConfidence() {
        let s = DoseSuggester(settings: settings()).suggest(input(bg: glucose(110, fresh: false)))
        XCTAssertTrue(s.glucoseStale)
        XCTAssertEqual(s.confidence, .low)
        XCTAssertTrue(s.notes.contains { $0.contains("過舊") })
    }

    func testRoundsToPenStep() {
        var st = settings(icr: 10)
        st.rapidPenID = "novopen-echo" // 0.5 step
        XCTAssertEqual(DoseSuggester(settings: st).suggest(input(carbs: 57)).units, 5.5)
    }

    func testNoBasisWithholds() {
        let s = DoseSuggester(settings: InsulinSettings()).suggest(input())
        XCTAssertEqual(s.withheld, .noBasis)
        XCTAssertNil(s.units)
    }

    func testMissingBothCarbsAndGlucoseWithholds() {
        let s = DoseSuggester(settings: settings()).suggest(
            SuggestionInput(carbs: nil, glucose: nil, mealType: .lunch, now: now))
        XCTAssertEqual(s.withheld, .missingInput)
    }

    // MARK: history

    func testFourSimilarMealsAreNotEnough() throws {
        let hist = try (0..<4).map { _ in try past(carbs: 60, bg: 110, units: 6) }
        let s = DoseSuggester(settings: InsulinSettings()).suggest(input(history: hist))
        XCTAssertEqual(s.withheld, .noBasis)
    }

    func testFiveSimilarMealsUseMedianUnits() throws {
        let units = [5.0, 6, 6, 7, 9]
        let hist = try units.map { try past(carbs: 62, bg: 120, units: $0) }
        let s = DoseSuggester(settings: InsulinSettings()).suggest(input(history: hist))
        XCTAssertEqual(s.units, 6)
        XCTAssertEqual(s.basis, .history(count: 5))
        XCTAssertEqual(s.confidence, .medium)
    }

    func testMealsOutsideTargetAreExcluded() throws {
        var hist = try (0..<4).map { _ in try past(carbs: 60, bg: 110, units: 6) }
        hist.append(try past(carbs: 60, bg: 110, units: 6, minV: 55)) // went low
        hist.append(try past(carbs: 60, bg: 110, units: 6, peak: 260)) // went high
        let s = DoseSuggester(settings: InsulinSettings()).suggest(input(history: hist))
        XCTAssertEqual(s.withheld, .noBasis)
    }

    func testDissimilarMealsAreExcluded() throws {
        let hist = try (0..<5).map { _ in try past(carbs: 100, bg: 110, units: 9) }
        XCTAssertEqual(DoseSuggester(settings: InsulinSettings()).suggest(input(history: hist)).withheld, .noBasis)
        let hist2 = try (0..<5).map { _ in try past(carbs: 60, bg: 220, units: 9) }
        XCTAssertEqual(DoseSuggester(settings: InsulinSettings()).suggest(input(history: hist2)).withheld, .noBasis)
    }

    // MARK: starting estimate and priority

    func testStartingEstimateRatiosFromTotalDailyDose() {
        let r = StartingEstimate.ratios(totalDailyDose: 40)
        XCTAssertEqual(r?.icr ?? 0, 12.5, accuracy: 1e-9)
        XCTAssertEqual(r?.isf ?? 0, 45, accuracy: 1e-9)
        XCTAssertNil(StartingEstimate.ratios(totalDailyDose: 0))
    }

    func testStartingEstimateIsLowConfidenceAndLabelled() {
        let st = InsulinSettings(totalDailyDose: 40)
        let s = DoseSuggester(settings: st).suggest(input(carbs: 50))
        XCTAssertEqual(s.basis, .startingEstimate)
        XCTAssertEqual(s.confidence, .low)
        XCTAssertEqual(s.units, 4)
    }

    func testStartingEstimateCanBeDisabled() {
        var st = InsulinSettings(totalDailyDose: 40)
        st.useStartingEstimate = false
        XCTAssertEqual(DoseSuggester(settings: st).suggest(input()).withheld, .noBasis)
    }

    func testUserRatioBeatsHistoryAndEstimate() throws {
        var st = settings(icr: 10, tdd: 40)
        st.useStartingEstimate = true
        let hist = try (0..<6).map { _ in try past(carbs: 60, bg: 110, units: 9) }
        let s = DoseSuggester(settings: st).suggest(input(history: hist))
        XCTAssertEqual(s.basis, .userRatio(.user))
        XCTAssertEqual(s.units, 6)
    }

    func testHistoryBeatsStartingEstimate() throws {
        let st = InsulinSettings(totalDailyDose: 40)
        let hist = try (0..<5).map { _ in try past(carbs: 60, bg: 110, units: 7) }
        XCTAssertEqual(DoseSuggester(settings: st).suggest(input(history: hist)).basis, .history(count: 5))
    }
}
