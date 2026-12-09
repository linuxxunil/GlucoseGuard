import XCTest
@testable import GlucoseCore

final class DiagnosticsSummaryTests: XCTestCase {
    let now = Date(timeIntervalSince1970: 1_800_000_000)

    func testSummaryHasCountsAndLatencyButNoGlucoseValues() {
        let readings = (0..<100).map {
            GlucoseReading(date: now.addingTimeInterval(Double($0 - 100) * 180), mgdl: 187 + Double($0 % 3), source: "安耐糖")
        }
        let sources = ReadingDiagnostics.bySource(readings)
        let recs = [LatencyRecord(readingDate: now.addingTimeInterval(-120), firstSeen: now, mode: .foreground)]
        let text = DiagnosticsSummary.text(sources: sources, latencyRecords: recs, cgmAppUpdated: 3, cgmAppNotUpdated: 1,
                                           windowDays: 30, freshnessMinutes: 15, now: now)
        XCTAssertTrue(text.contains("[來源] 安耐糖"))
        XCTAssertTrue(text.contains("筆數：100"))
        XCTAssertTrue(text.contains("間隔中位數：3.0 分鐘"))
        XCTAssertTrue(text.contains("前景即時：樣本 1，中位數 2.0 分鐘"))
        XCTAssertTrue(text.contains("背景通知：尚無樣本"))
        XCTAssertTrue(text.contains("「健康」有更新 3 次；沒更新 1 次"))
        // No raw glucose values (187/188/189 were the readings)
        XCTAssertFalse(text.contains("187"))
        XCTAssertFalse(text.contains("188"))
        XCTAssertFalse(text.contains("189"))
    }

    func testEmptySummary() {
        let text = DiagnosticsSummary.text(sources: [], latencyRecords: [], cgmAppUpdated: 0, cgmAppNotUpdated: 0,
                                           windowDays: 30, freshnessMinutes: 15, now: now)
        XCTAssertTrue(text.contains("沒有讀到任何血糖樣本"))
        XCTAssertTrue(text.contains("全部：尚無樣本"))
    }
}
