import XCTest
@testable import GlucoseCore

final class LatencyStatsTests: XCTestCase {
    let now = Date(timeIntervalSince1970: 1_800_000_000)

    func minutesAgo(_ m: Double) -> Date { now.addingTimeInterval(-m * 60) }

    func testOneMinuteLatency() {
        // spec: written 1 minute after measurement and seen immediately → about 1 minute
        let reading = GlucoseReading(date: minutesAgo(1), mgdl: 120, source: "安耐糖")
        let recs = LatencyStats.records(forNewReadings: [reading], seenAt: now, mode: .foreground)
        XCTAssertEqual(recs.count, 1)
        XCTAssertEqual(recs[0].latencyMinutes, 1, accuracy: 0.001)
        let s = LatencyStats.summary(of: recs, now: now)
        XCTAssertEqual(s.sampleCount, 1)
        XCTAssertEqual(s.medianMinutes ?? -1, 1, accuracy: 0.001)
    }

    func testInitialLoadIsNotCounted() {
        // spec: first install loads 30 days of history → "no samples yet"
        let history = (0..<14_400).map { GlucoseReading(date: minutesAgo(Double($0) * 3), mgdl: 110) }
        let recs = LatencyStats.records(forNewReadings: history, seenAt: now, mode: .initialLoad)
        XCTAssertTrue(recs.isEmpty)
        XCTAssertFalse(LatencyStats.summary(of: recs, now: now).hasSamples)

        // Even if such a record slipped in, the summary ignores it.
        let stray = [LatencyRecord(readingDate: minutesAgo(9_000), firstSeen: now, mode: .initialLoad)]
        XCTAssertFalse(LatencyStats.summary(of: stray, now: now).hasSamples)
    }

    func testMedianAndP90() {
        // latencies 1...10 minutes
        let recs = (1...10).map { LatencyRecord(readingDate: minutesAgo(Double($0)), firstSeen: now, mode: .foreground) }
        let s = LatencyStats.summary(of: recs, now: now)
        XCTAssertEqual(s.sampleCount, 10)
        XCTAssertEqual(s.medianMinutes ?? -1, 5.5, accuracy: 0.001)
        XCTAssertEqual(s.p90Minutes ?? -1, 9, accuracy: 0.001)
    }

    func testOnlyLastSevenDays() {
        let old = LatencyRecord(readingDate: minutesAgo(8 * 1440 + 180), firstSeen: minutesAgo(8 * 1440), mode: .foreground)
        let recent = LatencyRecord(readingDate: minutesAgo(62), firstSeen: minutesAgo(60), mode: .foreground)
        let s = LatencyStats.summary(of: [old, recent], now: now)
        XCTAssertEqual(s.sampleCount, 1)
        XCTAssertEqual(s.medianMinutes ?? -1, 2, accuracy: 0.001)
    }

    func testFilterByMode() {
        let fg = LatencyRecord(readingDate: minutesAgo(3), firstSeen: now, mode: .foreground)
        let bg = LatencyRecord(readingDate: minutesAgo(180), firstSeen: now, mode: .backgroundDelivery)
        XCTAssertEqual(LatencyStats.summary(of: [fg, bg], now: now).sampleCount, 2)
        let onlyFg = LatencyStats.summary(of: [fg, bg], now: now, modes: [.foreground])
        XCTAssertEqual(onlyFg.sampleCount, 1)
        XCTAssertEqual(onlyFg.medianMinutes ?? -1, 3, accuracy: 0.001)
    }

    func testPruneKeepsFourteenDays() {
        let old = LatencyRecord(readingDate: minutesAgo(15 * 1440), firstSeen: minutesAgo(15 * 1440), mode: .foreground)
        let keep = LatencyRecord(readingDate: minutesAgo(13 * 1440), firstSeen: minutesAgo(13 * 1440), mode: .foreground)
        XCTAssertEqual(LatencyStats.pruned([old, keep], now: now), [keep])
    }

    func testRecordsRoundTripAsJSON() throws {
        let rec = LatencyRecord(readingDate: minutesAgo(5), firstSeen: now, mode: .backgroundDelivery)
        let data = try JSONEncoder().encode([rec])
        XCTAssertEqual(try JSONDecoder().decode([LatencyRecord].self, from: data), [rec])
    }
}
