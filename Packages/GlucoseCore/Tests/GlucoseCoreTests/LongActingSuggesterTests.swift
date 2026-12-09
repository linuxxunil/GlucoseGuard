import XCTest
@testable import GlucoseCore

final class LongActingSuggesterTests: XCTestCase {
    var cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()

    func day(_ d: Int) -> Date { cal.date(from: DateComponents(year: 2027, month: 1, day: d))! }

    func days(_ means: [Double?], lows: [Double?]? = nil, start: Int = 10) -> [FastingDay] {
        means.enumerated().map { i, m in
            FastingDay(day: day(start + i), fastingMeanMgdl: m, overnightLowMgdl: lows?[i])
        }
    }

    func suggester(limit: Double = 2) -> LongActingSuggester {
        var s = InsulinSettings()
        s.longActingAdjustLimit = limit
        return LongActingSuggester(settings: s, calendar: cal)
    }

    func testNoPreviousDoseGivesNoNumber() {
        let r = suggester().suggest(previousDose: nil, days: days([120, 120, 120]))
        XCTAssertNil(r.units)
        XCTAssertEqual(r.reason, .noPreviousDose)
    }

    func testDefaultIsMaintainYesterday() {
        let r = suggester().suggest(previousDose: 18, days: days([105, 118, 112]))
        XCTAssertEqual(r.units, 18)
        XCTAssertEqual(r.action, .maintain)
        XCTAssertEqual(r.reason, .withinTarget)
    }

    func testThreeHighDaysSuggestSmallIncreaseWithinLimit() {
        let r = suggester().suggest(previousDose: 18, days: days([150, 160, 155], lows: [nil, nil, nil]))
        XCTAssertEqual(r.action, .increase)
        XCTAssertEqual(r.units, 19)
        XCTAssertEqual(r.recentFastingMeans, [150, 160, 155])
        XCTAssertTrue(r.discussWithTeam)
    }

    func testStepIsClampedToAdjustLimit() {
        // 5% of 60 is 3, limit is 2
        let r = suggester(limit: 2).suggest(previousDose: 60, days: days([150, 160, 155]))
        XCTAssertEqual(r.units, 62)
        let r1 = suggester(limit: 1).suggest(previousDose: 60, days: days([150, 160, 155]))
        XCTAssertEqual(r1.units, 61)
    }

    func testOvernightLowBlocksIncrease() {
        let r = suggester().suggest(previousDose: 18, days: days([150, 160, 155], lows: [nil, 62, nil]))
        XCTAssertEqual(r.action, .maintain)
        XCTAssertEqual(r.reason, .overnightLow)
        XCTAssertEqual(r.units, 18)
        XCTAssertTrue(r.discussWithTeam)
    }

    func testPersistentLowFastingSuggestsSmallDecrease() {
        let r = suggester().suggest(previousDose: 18, days: days([62, 66, 60]))
        XCTAssertEqual(r.action, .decrease)
        XCTAssertEqual(r.units, 17)
    }

    func testTooFewDaysMaintains() {
        let r = suggester().suggest(previousDose: 18, days: days([150, 160]))
        XCTAssertEqual(r.reason, .insufficientData)
        XCTAssertEqual(r.units, 18)
    }

    func testMissingFastingDataMaintains() {
        let r = suggester().suggest(previousDose: 18, days: days([150, nil, 155]))
        XCTAssertEqual(r.reason, .insufficientData)
    }

    func testNonConsecutiveDaysMaintain() {
        let d = [FastingDay(day: day(10), fastingMeanMgdl: 150), FastingDay(day: day(12), fastingMeanMgdl: 150),
                 FastingDay(day: day(13), fastingMeanMgdl: 150)]
        XCTAssertEqual(suggester().suggest(previousDose: 18, days: d).reason, .insufficientData)
    }

    func testMixedDaysDoNotTriggerAdjustment() {
        let r = suggester().suggest(previousDose: 18, days: days([150, 100, 160]))
        XCTAssertEqual(r.action, .maintain)
    }

    func testOnlyMostRecentDaysAreConsidered() {
        let r = suggester().suggest(previousDose: 18, days: days([60, 60, 150, 160, 155]))
        XCTAssertEqual(r.action, .increase)
    }
}
