import XCTest
@testable import GlucoseCore

final class CGMMetricsTests: XCTestCase {
    let start = Date(timeIntervalSince1970: 1_800_000_000)

    func readings(_ values: [Double], every minutes: Double = 3) -> [GlucoseReading] {
        values.enumerated().map {
            GlucoseReading(date: start.addingTimeInterval(Double($0.offset) * minutes * 60), mgdl: $0.element)
        }
    }

    func testSpecScenarioShares() throws {
        // 100 readings: 70 in range, 4 at 60, 1 at 50, 25 at 200.
        let values = Array(repeating: 120.0, count: 70) + Array(repeating: 60.0, count: 4) + [50]
            + Array(repeating: 200.0, count: 25)
        let m = CGMMetrics.compute(readings: readings(values), start: start,
                                   end: start.addingTimeInterval(300 * 60))
        XCTAssertEqual(try XCTUnwrap(m.inRange), 0.70, accuracy: 1e-9)
        XCTAssertEqual(try XCTUnwrap(m.below70), 0.05, accuracy: 1e-9)
        XCTAssertEqual(try XCTUnwrap(m.below54), 0.01, accuracy: 1e-9)
        XCTAssertEqual(try XCTUnwrap(m.above180), 0.25, accuracy: 1e-9)
        XCTAssertEqual(try XCTUnwrap(m.above250), 0, accuracy: 1e-9)
        XCTAssertEqual(m.coverage, 1, accuracy: 1e-9)
        XCTAssertTrue(m.hasEnoughData)
    }

    func testMeanGMIAndCV() throws {
        let m = CGMMetrics.compute(readings: readings([100, 200]), start: start, end: start.addingTimeInterval(360))
        XCTAssertEqual(try XCTUnwrap(m.meanMgdl), 150, accuracy: 1e-9)
        XCTAssertEqual(try XCTUnwrap(m.gmi), 3.31 + 0.02392 * 150, accuracy: 1e-9)
        XCTAssertEqual(try XCTUnwrap(m.cv), 50.0 / 150, accuracy: 1e-9)
    }

    func testLowCoverageIsFlagged() {
        // 14 days, readings every 3 minutes for 60% of the time.
        let days = 14.0
        let count = Int(days * 24 * 20 * 0.6)
        let m = CGMMetrics.compute(readings: readings(Array(repeating: 120, count: count)), start: start,
                                   end: start.addingTimeInterval(days * 86_400))
        XCTAssertEqual(m.coverage, 0.6, accuracy: 0.001)
        XCTAssertFalse(m.hasEnoughData)
    }

    func testReadingsOutsidePeriodAreIgnored() {
        var r = readings([120, 120])
        r.append(GlucoseReading(date: start.addingTimeInterval(-60), mgdl: 40))
        r.append(GlucoseReading(date: start.addingTimeInterval(3600), mgdl: 40))
        let m = CGMMetrics.compute(readings: r, start: start, end: start.addingTimeInterval(3600))
        XCTAssertEqual(m.readingCount, 2)
        XCTAssertEqual(m.below70, 0)
    }

    func testEmpty() {
        let m = CGMMetrics.compute(readings: [], start: start, end: start.addingTimeInterval(86_400))
        XCTAssertEqual(m.readingCount, 0)
        XCTAssertNil(m.meanMgdl)
        XCTAssertNil(m.inRange)
        XCTAssertFalse(m.hasEnoughData)
    }
}
