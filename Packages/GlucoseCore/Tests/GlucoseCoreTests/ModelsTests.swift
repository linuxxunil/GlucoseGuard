import XCTest
@testable import GlucoseCore

final class ModelsTests: XCTestCase {
    func testMmolConvertsToMgdl() {
        // spec glucose-source: 6.0 mmol/L is stored as about 108 mg/dL
        XCTAssertEqual(GlucoseUnit.mgdl(fromMmol: 6.0), 108.1, accuracy: 0.1)
        XCTAssertEqual(GlucoseUnit.mmol.toMgdl(6.0), 108.1, accuracy: 0.1)
        XCTAssertEqual(GlucoseUnit.mgdl.toMgdl(142), 142)
    }

    func testFormatting() {
        XCTAssertEqual(GlucoseUnit.mgdl.format(142.4), "142")
        XCTAssertEqual(GlucoseUnit.mmol.format(108.1), "6.0")
        XCTAssertEqual(GlucoseUnit.mmol.value(fromMgdl: 180.16), 10.0, accuracy: 0.001)
    }

    func testTargetStatus() {
        let t = GlucoseTargets.standard
        XCTAssertEqual(t.status(of: 62), .low)
        XCTAssertEqual(t.status(of: 70), .inRange)
        XCTAssertEqual(t.status(of: 180), .inRange)
        XCTAssertEqual(t.status(of: 181), .high)
    }

    func testReadingKeepsSource() {
        let r = GlucoseReading(date: Date(timeIntervalSince1970: 0), mgdl: 100, source: "安耐糖")
        XCTAssertEqual(r.source, "安耐糖")
    }
}
