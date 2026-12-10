import XCTest
@testable import GlucoseCore

final class MealRecordTests: XCTestCase {
    let t0 = Date(timeIntervalSince1970: 1_800_000_000)

    func testMinimalRecordWithUnitsAndTime() throws {
        let r = try MealRecord(time: t0, units: 6)
        XCTAssertEqual(r.units, 6)
        XCTAssertTrue(r.isMissingCarbs)
        XCTAssertNil(r.photoFile)
        XCTAssertNil(r.cyclePhase)
        XCTAssertNil(r.temperatureC)
    }

    func testMissingOrInvalidUnitsRejected() {
        for bad in [0.0, -1, .nan, .infinity] {
            XCTAssertThrowsError(try MealRecord(time: t0, units: bad)) {
                XCTAssertEqual($0 as? MealRecordError, .missingUnits)
            }
        }
    }

    func testCodableRoundTripKeepsAllFields() throws {
        let pre = PreMealGlucose(mgdl: 142, measuredAt: t0.addingTimeInterval(-300), origin: .health,
                                 sourceName: "安耐糖", trend: .rising, wasFresh: true)
        let r = try MealRecord(time: t0, units: 5.5, suggestedUnits: 6, carbs: 55, preGlucose: pre,
                               mealType: .lunch, note: "燒餅油條", photoFile: "a.jpg",
                               flags: [.exercise], cyclePhase: "luteal", temperatureC: 31.5)
        let enc = JSONEncoder(); enc.dateEncodingStrategy = .iso8601
        let dec = JSONDecoder(); dec.dateDecodingStrategy = .iso8601
        let back = try dec.decode(MealRecord.self, from: enc.encode(r))
        XCTAssertEqual(back, r)
    }

    func testOlderFileWithoutNewerFieldsStillDecodes() throws {
        let json = #"{"id":"11111111-1111-1111-1111-111111111111","time":"2027-01-15T08:00:00Z","units":4}"#
        let dec = JSONDecoder(); dec.dateDecodingStrategy = .iso8601
        let r = try dec.decode(MealRecord.self, from: Data(json.utf8))
        XCTAssertEqual(r.units, 4)
        XCTAssertEqual(r.mealType, .other)
        XCTAssertEqual(r.note, "")
        XCTAssertTrue(r.flags.isEmpty)
    }

    func testPhaseEstimateFlagRoundTripsAndDefaultsToNil() throws {
        let r = try MealRecord(time: t0, units: 5, cyclePhase: "luteal", temperatureC: 29,
                               cyclePhaseIsEstimate: true)
        let enc = JSONEncoder(); enc.dateEncodingStrategy = .iso8601
        let dec = JSONDecoder(); dec.dateDecodingStrategy = .iso8601
        let back = try dec.decode(MealRecord.self, from: enc.encode(r))
        XCTAssertEqual(back.cyclePhaseIsEstimate, true)
        XCTAssertEqual(back, r)

        let old = #"{"id":"11111111-1111-1111-1111-111111111111","time":"2027-01-15T08:00:00Z","units":4,"cyclePhase":"luteal"}"#
        let decoded = try dec.decode(MealRecord.self, from: Data(old.utf8))
        XCTAssertEqual(decoded.cyclePhase, "luteal")
        XCTAssertNil(decoded.cyclePhaseIsEstimate)
    }
}
