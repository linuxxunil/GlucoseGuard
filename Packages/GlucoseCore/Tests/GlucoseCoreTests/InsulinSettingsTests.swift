import XCTest
@testable import GlucoseCore

final class InsulinSettingsTests: XCTestCase {
    func testUnknownPenUsesWholeUnitsAndMax30() {
        let s = InsulinSettings()
        XCTAssertEqual(s.rapidPenID, InsulinCatalog.unknownPenID)
        XCTAssertEqual(s.increment, 1)
        XCTAssertEqual(s.maxSingleDose, 30)
    }

    func testKnownPenValues() {
        XCTAssertEqual(InsulinSettings(rapidPenID: "novopen-echo").increment, 0.5)
        XCTAssertEqual(InsulinSettings(rapidPenID: "novopen-echo").maxSingleDose, 30)
        XCTAssertEqual(InsulinSettings(rapidPenID: "novopen-6").maxSingleDose, 60)
    }

    func testUserOverridesWinOverBuiltIn() {
        var s = InsulinSettings(rapidPenID: "novopen-6")
        s.maxDoseOverride = 20
        s.incrementOverride = 0.5
        s.diaHoursOverride = 3.5
        XCTAssertEqual(s.maxSingleDose, 20)
        XCTAssertEqual(s.increment, 0.5)
        XCTAssertEqual(s.diaHours, 3.5)
    }

    func testDefaultDIAComesFromProduct() {
        XCTAssertEqual(InsulinSettings().diaHours, 4)
    }

    func testUnknownPenIDFallsBackToUnknown() {
        XCTAssertEqual(InsulinSettings(rapidPenID: "no-such-pen").increment, 1)
    }

    func testRatiosCanStayEmpty() {
        let s = InsulinSettings()
        XCTAssertTrue(s.ratios(for: .lunch).isEmpty)
        XCTAssertNil(s.ratios(for: .lunch).icr)
    }

    func testRatiosPerMealType() {
        var s = InsulinSettings()
        s.setRatios(RatioSet(icr: 8), for: .breakfast)
        XCTAssertEqual(s.ratios(for: .breakfast).icr, 8)
        XCTAssertEqual(s.ratios(for: .breakfast).source, .user)
        XCTAssertTrue(s.ratios(for: .lunch).isEmpty)
        s.setRatios(RatioSet(), for: .breakfast)
        XCTAssertTrue(s.ratios(for: .breakfast).isEmpty)
    }

    func testCatalogContainsRequiredProducts() {
        XCTAssertNotNil(InsulinCatalog.product(id: "novorapid-penfill"))
        XCTAssertEqual(InsulinCatalog.product(id: "tresiba-flextouch-u100")?.kind, .longActing)
        XCTAssertTrue(InsulinCatalog.pens.contains { $0.id == InsulinCatalog.unknownPenID })
    }

    func testBuiltInPenValuesRecordVerificationDate() {
        for pen in InsulinCatalog.pens where pen.id != InsulinCatalog.unknownPenID {
            XCTAssertNotNil(pen.verifiedOn, pen.name)
        }
    }

    func testSettingsCodableRoundTrip() throws {
        var s = InsulinSettings(rapidPenID: "novopen-echo", totalDailyDose: 40)
        s.setRatios(RatioSet(icr: 10, isf: 45, target: 110), for: .lunch)
        let back = try JSONDecoder().decode(InsulinSettings.self, from: JSONEncoder().encode(s))
        XCTAssertEqual(back, s)
    }

    let adoptTime = Date(timeIntervalSince1970: 1_800_000_000)

    func testAdoptingIcrOnlyChangesIcrAndMarksEstimated() {
        let base = RatioSet(icr: 15, isf: 40, target: 110, source: .doctor)
        let r = base.adopting(icr: 12, confidence: .medium, at: adoptTime)
        XCTAssertEqual(r.icr, 12)
        XCTAssertEqual(r.isf, 40)
        XCTAssertEqual(r.target, 110)
        XCTAssertEqual(r.source, .estimated)
        XCTAssertEqual(r.estimateConfidence, .medium)
        XCTAssertEqual(r.adoptedAt, adoptTime)
    }

    func testAdoptingIsfOnlyChangesIsf() {
        let r = RatioSet(icr: 15).adopting(isf: 45, confidence: .high, at: adoptTime)
        XCTAssertEqual(r.icr, 15)
        XCTAssertEqual(r.isf, 45)
        XCTAssertEqual(r.source, .estimated)
    }

    func testSecondAdoptionKeepsLowerConfidence() {
        let r = RatioSet().adopting(icr: 12, confidence: .low, at: adoptTime)
            .adopting(isf: 45, confidence: .high, at: adoptTime.addingTimeInterval(60))
        XCTAssertEqual(r.estimateConfidence, .low)
        XCTAssertEqual(r.adoptedAt, adoptTime.addingTimeInterval(60))
    }

    func testOldRatioSetWithoutNewFieldsDecodes() throws {
        let json = #"{"icr":10,"source":"doctor"}"#
        let r = try JSONDecoder().decode(RatioSet.self, from: Data(json.utf8))
        XCTAssertEqual(r.source, .doctor)
        XCTAssertNil(r.estimateConfidence)
        XCTAssertNil(r.adoptedAt)
    }

    func testEstimatedRatioSetRoundTrips() throws {
        let r = RatioSet().adopting(icr: 12, confidence: .medium, at: adoptTime)
        let enc = JSONEncoder(); enc.dateEncodingStrategy = .iso8601
        let dec = JSONDecoder(); dec.dateDecodingStrategy = .iso8601
        XCTAssertEqual(try dec.decode(RatioSet.self, from: enc.encode(r)), r)
    }
}
