import XCTest
@testable import GlucoseCore

final class CycleProfileTests: XCTestCase {
    let base = CycleBaseline(typicalCycleLength: 30, typicalPeriodLength: 5)!

    func testBaselineRangesAreValidated() {
        XCTAssertNil(CycleBaseline(typicalCycleLength: 17, typicalPeriodLength: 5))
        XCTAssertNil(CycleBaseline(typicalCycleLength: 61, typicalPeriodLength: 5))
        XCTAssertNil(CycleBaseline(typicalCycleLength: 28, typicalPeriodLength: 1))
        XCTAssertNil(CycleBaseline(typicalCycleLength: 28, typicalPeriodLength: 11))
        XCTAssertNotNil(CycleBaseline(typicalCycleLength: 18, typicalPeriodLength: 10))
    }

    func testNoRealCyclesUsesTypicalValue() {
        XCTAssertEqual(CycleProfile.cycleLength(baseline: base, actualLengths: []), 30)
        XCTAssertEqual(CycleProfile.periodLength(baseline: base, actualLengths: []), 5)
    }

    func testTwoRealCyclesAreWeighted() {
        // (30*2 + 26 + 28) / 4 = 28.5 -> 29
        XCTAssertEqual(CycleProfile.cycleLength(baseline: base, actualLengths: [26, 28]), 29)
    }

    func testRealDataDominatesOverTime() {
        // (60 + 8*26 of which only the last 6 count = 156) / 8 = 27
        XCTAssertEqual(CycleProfile.cycleLength(baseline: base, actualLengths: Array(repeating: 26, count: 8)), 27)
    }

    func testImplausibleCyclesAreIgnored() {
        XCTAssertEqual(CycleProfile.cycleLength(baseline: base, actualLengths: [90, 12]), 30)
        XCTAssertEqual(CycleProfile.periodLength(baseline: base, actualLengths: [1, 15]), 5)
    }

    func testWithoutBaselineUsesAverageOrDefault() {
        XCTAssertEqual(CycleProfile.cycleLength(baseline: nil, actualLengths: []), 28)
        XCTAssertEqual(CycleProfile.cycleLength(baseline: nil, actualLengths: [28, 30]), 29)
        XCTAssertEqual(CycleProfile.periodLength(baseline: nil, actualLengths: []), 5)
    }

    func testPeriodLengthWeighted() {
        // (5*2 + 7 + 7) / 4 = 6
        XCTAssertEqual(CycleProfile.periodLength(baseline: base, actualLengths: [7, 7]), 6)
    }

    func testRegularity() {
        XCTAssertEqual(CycleProfile.regularity(actualLengths: [28, 29]), .unknown)
        XCTAssertEqual(CycleProfile.regularity(actualLengths: [27, 29, 31]), .regular)
        XCTAssertEqual(CycleProfile.regularity(actualLengths: [25, 33, 27]), .irregular(spreadDays: 8))
        // only the most recent six count
        XCTAssertEqual(CycleProfile.regularity(actualLengths: [40, 28, 28, 29, 28, 30, 29]), .regular)
    }

    func testDosingSettingsDefaultOffAndTolerantDecode() throws {
        XCTAssertEqual(CycleDosingSettings(), CycleDosingSettings(mealFactorEnabled: false, longActingPlanEnabled: false))
        let s = try JSONDecoder().decode(CycleDosingSettings.self, from: Data(#"{"mealFactorEnabled":true}"#.utf8))
        XCTAssertTrue(s.mealFactorEnabled)
        XCTAssertFalse(s.longActingPlanEnabled)
    }
}
