import XCTest
@testable import GlucoseCore

final class CurrentGlucoseResolverTests: XCTestCase {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    let resolver = CurrentGlucoseResolver()

    func minutesAgo(_ m: Double) -> Date { now.addingTimeInterval(-m * 60) }
    func health(_ mgdl: Double, _ minutes: Double) -> GlucoseReading {
        GlucoseReading(date: minutesAgo(minutes), mgdl: mgdl, source: "安耐糖")
    }

    func testFreshReadingDoesNotPrompt() {
        // spec: 6 minutes ago, 142 → shown as fresh, no prompt
        let c = resolver.resolve(latestHealth: health(142, 6), manual: nil, now: now)!
        XCTAssertEqual(c.mgdl, 142)
        XCTAssertEqual(c.minutesAgo, 6, accuracy: 0.001)
        XCTAssertEqual(c.source, .health("安耐糖"))
        XCTAssertEqual(c.source.displayName, "健康")
        XCTAssertTrue(c.isFresh)
        XCTAssertFalse(resolver.shouldPrompt(current: c, dismissedForDate: nil))
    }

    func testFifteenMinutesIsStillFresh() {
        XCTAssertTrue(resolver.resolve(latestHealth: health(120, 15), manual: nil, now: now)!.isFresh)
        XCTAssertFalse(resolver.resolve(latestHealth: health(120, 15.1), manual: nil, now: now)!.isFresh)
    }

    func testStaleReadingPrompts() {
        // spec: 47 minutes ago → stale, ask
        let c = resolver.resolve(latestHealth: health(150, 47), manual: nil, now: now)!
        XCTAssertFalse(c.isFresh)
        XCTAssertTrue(resolver.shouldPrompt(current: c, dismissedForDate: nil))
    }

    func testLaterSuppressesPromptForSameReading() {
        // spec: after "later", don't ask again for the same latest value
        let c = resolver.resolve(latestHealth: health(150, 47), manual: nil, now: now)!
        XCTAssertFalse(resolver.shouldPrompt(current: c, dismissedForDate: c.date))
    }

    func testNewStaleReadingPromptsAgain() {
        let dismissed = minutesAgo(47)
        let newer = resolver.resolve(latestHealth: health(160, 20), manual: nil, now: now)!
        XCTAssertTrue(resolver.shouldPrompt(current: newer, dismissedForDate: dismissed))
    }

    func testNoDataDoesNotPrompt() {
        XCTAssertNil(resolver.resolve(latestHealth: nil, manual: nil, now: now))
        XCTAssertFalse(resolver.shouldPrompt(current: nil, dismissedForDate: nil))
    }

    func testManualEntryAccepted() throws {
        // spec: 138 mg/dL rising → "138 ↗, just now, manual"
        let entry = try CurrentGlucoseResolver.manualEntry(value: 138, unit: .mgdl, trend: .rising, now: now)
        let c = resolver.resolve(latestHealth: health(150, 47), manual: entry, now: now)!
        XCTAssertEqual(c.mgdl, 138)
        XCTAssertEqual(c.trend?.arrow, "↗")
        XCTAssertEqual(c.source, .manual)
        XCTAssertEqual(c.minutesAgo, 0)
        XCTAssertTrue(c.isFresh)
        XCTAssertFalse(resolver.shouldPrompt(current: c, dismissedForDate: nil))
    }

    func testManualEntryOutOfRange() {
        // spec: 20 mg/dL is rejected with a hint to treat the low first
        XCTAssertThrowsError(try CurrentGlucoseResolver.manualEntry(value: 20, unit: .mgdl, trend: .steady, now: now)) {
            XCTAssertEqual($0 as? ManualEntryError, .belowRange)
            XCTAssertTrue(($0 as! ManualEntryError).message.contains("低血糖"))
        }
        XCTAssertThrowsError(try CurrentGlucoseResolver.manualEntry(value: 401, unit: .mgdl, trend: .steady, now: now)) {
            XCTAssertEqual($0 as? ManualEntryError, .aboveRange)
        }
        XCTAssertNoThrow(try CurrentGlucoseResolver.manualEntry(value: 40, unit: .mgdl, trend: .steady, now: now))
        XCTAssertNoThrow(try CurrentGlucoseResolver.manualEntry(value: 400, unit: .mgdl, trend: .steady, now: now))
    }

    func testManualEntryInMmol() throws {
        let entry = try CurrentGlucoseResolver.manualEntry(value: 7.0, unit: .mmol, trend: .steady, now: now)
        XCTAssertEqual(entry.mgdl, 126)
        XCTAssertNoThrow(try CurrentGlucoseResolver.manualEntry(value: 2.2, unit: .mmol, trend: .steady, now: now))
        XCTAssertThrowsError(try CurrentGlucoseResolver.manualEntry(value: 2.0, unit: .mmol, trend: .steady, now: now))
    }

    func testNewerHealthReadingReplacesManual() throws {
        // spec: Health later has a reading newer than the manual entry → show Health
        let entry = try CurrentGlucoseResolver.manualEntry(value: 138, unit: .mgdl, trend: .rising,
                                                           now: minutesAgo(10))
        let c = resolver.resolve(latestHealth: health(141, 2), manual: entry, now: now)!
        XCTAssertEqual(c.mgdl, 141)
        XCTAssertEqual(c.source, .health("安耐糖"))
        XCTAssertNil(c.trend)
    }

    func testOutcomeAfterOpeningCGMApp() {
        // spec: came back and Health has a 2-minute-old reading → updated
        XCTAssertEqual(resolver.outcomeAfterOpeningCGMApp(latestHealth: health(130, 2), now: now), .updated)
        // spec: still 47 minutes old → not updated
        XCTAssertEqual(resolver.outcomeAfterOpeningCGMApp(latestHealth: health(130, 47), now: now), .notUpdated)
        XCTAssertEqual(resolver.outcomeAfterOpeningCGMApp(latestHealth: nil, now: now), .notUpdated)
    }

    func testCustomThreshold() {
        let r = CurrentGlucoseResolver(freshnessMinutes: 30)
        XCTAssertTrue(r.resolve(latestHealth: health(120, 25), manual: nil, now: now)!.isFresh)
    }
}
