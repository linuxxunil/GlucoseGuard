import XCTest
@testable import GlucoseCore

final class MealDetectorTests: XCTestCase {
    let t0 = Date(timeIntervalSince1970: 1_800_000_000)
    let detector = MealDetector()

    /// A reading every 3 minutes following `values`, starting at t0 + startMinutes.
    func readings(_ values: [Double], startMinutes: Double = 0) -> [GlucoseReading] {
        values.enumerated().map {
            GlucoseReading(date: t0.addingTimeInterval((startMinutes + Double($0.offset) * 3) * 60), mgdl: $0.element, source: "安耐糖")
        }
    }

    func flat(_ n: Int, _ v: Double = 110) -> [Double] { Array(repeating: v, count: n) }

    func testFlatGlucoseHasNoEvents() {
        XCTAssertTrue(detector.detect(readings: readings(flat(100)), meals: []).isEmpty)
    }

    func testFastRiseWithoutMealCreatesEvent() {
        // flat, then +50 over 24 minutes
        let values = flat(10) + stride(from: 115.0, through: 165.0, by: 7).map { $0 } + flat(5, 165)
        let events = detector.detect(readings: readings(values), meals: [])
        XCTAssertEqual(events.count, 1)
        XCTAssertEqual(events[0].time.timeIntervalSince(t0), 27 * 60, accuracy: 3 * 60)
    }

    func testSlowRiseIsIgnored() {
        // +50 over 90 minutes
        let values = (0..<31).map { 110 + Double($0) * 50 / 30 }
        XCTAssertTrue(detector.detect(readings: readings(values), meals: []).isEmpty)
    }

    func testNearbyMealRecordSuppressesEvent() throws {
        let values = flat(10) + [120, 135, 150, 160, 165] + flat(5, 165)
        let meal = try MealRecord(time: t0.addingTimeInterval(20 * 60), units: 5)
        XCTAssertTrue(detector.detect(readings: readings(values), meals: [meal]).isEmpty)
    }

    func testFarAwayMealDoesNotSuppress() throws {
        let values = flat(10) + [120, 135, 150, 160, 165] + flat(5, 165)
        let meal = try MealRecord(time: t0.addingTimeInterval(-5 * 3600), units: 5)
        XCTAssertEqual(detector.detect(readings: readings(values), meals: [meal]).count, 1)
    }

    func testOneRiseIsReportedOnce() {
        let values = flat(10) + stride(from: 120.0, through: 200.0, by: 10).map { $0 } + flat(20, 200)
        XCTAssertEqual(detector.detect(readings: readings(values), meals: []).count, 1)
    }

    func testDismissedEventsAreFilteredOut() {
        let values = flat(10) + [120, 135, 150, 160, 165] + flat(5, 165)
        let all = detector.detect(readings: readings(values), meals: [])
        XCTAssertEqual(detector.pending(events: all, dismissed: []).count, 1)
        XCTAssertTrue(detector.pending(events: all, dismissed: [all[0].time.addingTimeInterval(60)]).isEmpty)
        XCTAssertEqual(detector.pending(events: all, dismissed: [all[0].time.addingTimeInterval(3 * 3600)]).count, 1)
    }

    func testEmptyAndSingleReadingAreSafe() {
        XCTAssertTrue(detector.detect(readings: [], meals: []).isEmpty)
        XCTAssertTrue(detector.detect(readings: readings([110]), meals: []).isEmpty)
    }
}
