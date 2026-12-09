import XCTest
@testable import GlucoseCore

final class DoseValidationTests: XCTestCase {
    func testWholeUnitPenRejectsHalfUnit() {
        let v = DoseValidator(increment: 1, maxDose: 30)
        XCTAssertEqual(v.issues(for: 5.5), [.offIncrement(1)])
        XCTAssertTrue(v.issues(for: 5).isEmpty)
    }

    func testHalfUnitPenAcceptsHalfUnit() {
        let v = DoseValidator(increment: 0.5, maxDose: 30)
        XCTAssertTrue(v.issues(for: 5.5).isEmpty)
        XCTAssertEqual(v.issues(for: 5.3), [.offIncrement(0.5)])
    }

    func testAboveMaxFlaggedButNotBlocking() {
        let v = DoseValidator(increment: 1, maxDose: 30)
        let issues = v.issues(for: 31)
        XCTAssertEqual(issues, [.aboveMax(30)])
        XCTAssertFalse(issues.contains { $0.isBlocking })
    }

    func testZeroAndNegativeAreBlocked() {
        let v = DoseValidator(increment: 1, maxDose: 30)
        XCTAssertEqual(v.issues(for: 0), [.notPositive])
        XCTAssertEqual(v.issues(for: -2), [.notPositive])
        XCTAssertTrue(v.issues(for: 0).allSatisfy { $0.isBlocking })
    }

    func testMessagesAreReadable() {
        XCTAssertTrue(DoseIssue.offIncrement(1).message.contains("1 單位"))
        XCTAssertTrue(DoseIssue.aboveMax(30).message.contains("30"))
    }

    func testRoundingToIncrement() {
        let whole = DoseValidator(increment: 1, maxDose: 30)
        XCTAssertEqual(whole.round(5.4), 5)
        XCTAssertEqual(whole.round(5.5), 6)
        XCTAssertEqual(whole.round(-1), 0)
        let half = DoseValidator(increment: 0.5, maxDose: 30)
        XCTAssertEqual(half.round(5.3), 5.5)
        XCTAssertEqual(half.round(5.2), 5)
    }
}
