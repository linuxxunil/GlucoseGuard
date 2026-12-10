import XCTest
@testable import GlucoseCore

final class MealStoreFormatTests: XCTestCase {
    let t0 = Date(timeIntervalSince1970: 1_800_000_000)

    func sample() throws -> StoreSnapshot {
        var settings = InsulinSettings(rapidPenID: "novopen-echo", totalDailyDose: 40)
        settings.setRatios(RatioSet(icr: 10, isf: 45, target: 110), for: .lunch)
        return StoreSnapshot(
            meals: [try MealRecord(time: t0, units: 6, carbs: 60, mealType: .lunch),
                    try MealRecord(time: t0.addingTimeInterval(86400), units: 4)],
            myMeals: [MyMeal(name: "燒餅油條", carbs: 55)],
            longActing: [LongActingEntry(time: t0, units: 18)],
            settings: settings,
            dismissedEvents: [t0])
    }

    func testRoundTrip() throws {
        let snap = try sample()
        let result = StoreCoding.decode(try StoreCoding.encode(snap))
        XCTAssertFalse(result.wasCorrupted)
        XCTAssertEqual(result.skippedRecords, 0)
        XCTAssertEqual(result.snapshot, snap)
    }

    func testOlderSchemaVersionIsReadable() {
        let json = """
        {"schemaVersion": 1, "meals": [{"id":"11111111-1111-1111-1111-111111111111","time":"2027-01-15T08:00:00Z","units":4}]}
        """
        let result = StoreCoding.decode(Data(json.utf8))
        XCTAssertEqual(result.snapshot.meals.count, 1)
        XCTAssertEqual(result.snapshot.meals[0].units, 4)
        XCTAssertTrue(result.snapshot.myMeals.isEmpty)
        XCTAssertEqual(result.snapshot.settings, InsulinSettings())
        XCTAssertFalse(result.isFromNewerVersion)
    }

    func testMissingVersionIsTreatedAsOne() {
        XCTAssertEqual(StoreCoding.decode(Data("{}".utf8)).snapshot.schemaVersion, 1)
    }

    func testUnknownFieldsAreIgnored() {
        let json = """
        {"schemaVersion": 1, "futureThing": [1,2,3],
         "meals": [{"id":"11111111-1111-1111-1111-111111111111","time":"2027-01-15T08:00:00Z","units":4,"mood":"happy"}]}
        """
        let result = StoreCoding.decode(Data(json.utf8))
        XCTAssertEqual(result.snapshot.meals.count, 1)
        XCTAssertEqual(result.skippedRecords, 0)
    }

    func testNewerVersionIsFlaggedButStillRead() {
        let json = #"{"schemaVersion": 99, "meals": []}"#
        let result = StoreCoding.decode(Data(json.utf8))
        XCTAssertTrue(result.isFromNewerVersion)
        XCTAssertFalse(result.wasCorrupted)
    }

    func testOneBadRecordDoesNotLoseTheOthers() {
        let json = """
        {"schemaVersion": 1, "meals": [
          {"id":"11111111-1111-1111-1111-111111111111","time":"2027-01-15T08:00:00Z","units":4},
          {"id":"not-a-uuid","time":"garbage","units":"x"},
          {"id":"22222222-2222-2222-2222-222222222222","time":"2027-01-16T08:00:00Z","units":5}
        ]}
        """
        let result = StoreCoding.decode(Data(json.utf8))
        XCTAssertEqual(result.snapshot.meals.map(\.units), [4, 5])
        XCTAssertEqual(result.skippedRecords, 1)
    }

    func testGarbageFileIsFlaggedCorruptedWithoutCrashing() {
        let result = StoreCoding.decode(Data("this is not json {{{".utf8))
        XCTAssertTrue(result.wasCorrupted)
        XCTAssertTrue(result.snapshot.meals.isEmpty)
        XCTAssertTrue(StoreCoding.decode(Data()).wasCorrupted)
    }

    func testDamagedSettingsFallBackToDefaults() {
        let json = #"{"schemaVersion": 1, "settings": {"rapidPenID": 5}}"#
        let result = StoreCoding.decode(Data(json.utf8))
        XCTAssertEqual(result.snapshot.settings, InsulinSettings())
    }

    func testContextFieldsRoundTrip() throws {
        var snap = try sample()
        snap.manualPeriodStarts = [t0, t0.addingTimeInterval(28 * 86400)]
        snap.contextSettings = ContextSettings(weatherEnabled: false, latitude: 22.63, longitude: 120.3)
        let result = StoreCoding.decode(try StoreCoding.encode(snap))
        XCTAssertEqual(result.snapshot.manualPeriodStarts, snap.manualPeriodStarts)
        XCTAssertEqual(result.snapshot.contextSettings, snap.contextSettings)
        XCTAssertEqual(result.snapshot, snap)
    }

    func testOldFileWithoutContextFieldsUsesDefaults() {
        let json = #"{"schemaVersion": 1, "meals": []}"#
        let snap = StoreCoding.decode(Data(json.utf8)).snapshot
        XCTAssertTrue(snap.manualPeriodStarts.isEmpty)
        XCTAssertEqual(snap.contextSettings, ContextSettings())
        XCTAssertTrue(snap.contextSettings.weatherEnabled)
        XCTAssertEqual(snap.contextSettings.latitude, 25.03)
        XCTAssertEqual(snap.contextSettings.longitude, 121.56)
    }

    func testPartialContextSettingsFillDefaults() {
        let json = #"{"schemaVersion": 1, "contextSettings": {"weatherEnabled": false}}"#
        let s = StoreCoding.decode(Data(json.utf8)).snapshot.contextSettings
        XCTAssertFalse(s.weatherEnabled)
        XCTAssertEqual(s.latitude, 25.03)
    }

    func testDamagedContextSettingsFallBackToDefaults() {
        let json = #"{"schemaVersion": 1, "contextSettings": "oops", "manualPeriodStarts": [1, 2]}"#
        let result = StoreCoding.decode(Data(json.utf8))
        XCTAssertFalse(result.wasCorrupted)
        XCTAssertEqual(result.snapshot.contextSettings, ContextSettings())
        XCTAssertTrue(result.snapshot.manualPeriodStarts.isEmpty)
    }
}
