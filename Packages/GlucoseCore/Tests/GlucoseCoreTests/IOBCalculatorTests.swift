import XCTest
@testable import GlucoseCore

final class IOBCalculatorTests: XCTestCase {
    let now = Date(timeIntervalSince1970: 1_800_000_000)

    func dose(_ minutesAgo: Double, _ units: Double) -> InsulinDose {
        InsulinDose(time: now.addingTimeInterval(-minutesAgo * 60), units: units)
    }

    func testJustInjectedIsFullAmount() {
        XCTAssertEqual(IOBCalculator.iob(doses: [dose(0, 6)], now: now, diaHours: 4), 6, accuracy: 1e-9)
    }

    func testHalfwayIsHalf() {
        XCTAssertEqual(IOBCalculator.iob(doses: [dose(120, 6)], now: now, diaHours: 4), 3, accuracy: 1e-9)
    }

    func testAfterDIAIsZero() {
        XCTAssertEqual(IOBCalculator.iob(doses: [dose(240, 6)], now: now, diaHours: 4), 0)
        XCTAssertEqual(IOBCalculator.iob(doses: [dose(500, 6)], now: now, diaHours: 4), 0)
    }

    func testMultipleDosesAdd() {
        let total = IOBCalculator.iob(doses: [dose(0, 4), dose(120, 6)], now: now, diaHours: 4)
        XCTAssertEqual(total, 7, accuracy: 1e-9)
    }

    func testFutureDosesAreIgnored() {
        XCTAssertEqual(IOBCalculator.iob(doses: [dose(-30, 5)], now: now, diaHours: 4), 0)
    }
}
