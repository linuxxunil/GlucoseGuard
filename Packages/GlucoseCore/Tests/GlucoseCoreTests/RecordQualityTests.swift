import XCTest
@testable import GlucoseCore

final class RecordQualityTests: XCTestCase {
    let t0 = Date(timeIntervalSince1970: 1_800_000_000)
    let eval = RecordQualityEvaluator()

    func pre(fresh: Bool = true) -> PreMealGlucose {
        PreMealGlucose(mgdl: 120, measuredAt: t0, origin: .health, wasFresh: fresh)
    }

    func meal(hoursFromT0: Double = 0, carbs: Double? = 60, pre p: PreMealGlucose?? = .some(nil),
              type: MealType = .lunch, flags: Set<MealFlag> = []) throws -> MealRecord {
        let glucose: PreMealGlucose? = { if case .some(let v) = p, v != nil { return v } else if p == nil { return nil } else { return pre() } }()
        return try MealRecord(time: t0.addingTimeInterval(hoursFromT0 * 3600), units: 6, carbs: carbs,
                              preGlucose: glucose, mealType: type, flags: flags)
    }

    func testCleanMealIsUsable() throws {
        let m = try meal()
        let q = eval.evaluate(m, among: [m], events: [])
        XCTAssertTrue(q.usable)
        XCTAssertTrue(q.reasons.isEmpty)
    }

    func testMissingCarbsIsUnusableButRecordKept() throws {
        let m = try meal(carbs: nil)
        let q = eval.evaluate(m, among: [m], events: [])
        XCTAssertFalse(q.usable)
        XCTAssertEqual(q.reasons, [.missingCarbs])
    }

    func testMissingAndStalePreGlucose() throws {
        let none = try meal(pre: .none)
        XCTAssertEqual(eval.evaluate(none, among: [none], events: []).reasons, [.missingPreGlucose])
        let stale = try meal(pre: .some(pre(fresh: false)))
        XCTAssertEqual(eval.evaluate(stale, among: [stale], events: []).reasons, [.stalePreGlucose])
    }

    func testNinetyMinutesApartMarksLaterMealTooClose() throws {
        let a = try meal(hoursFromT0: 0)
        let b = try meal(hoursFromT0: 1.5)
        XCTAssertTrue(eval.evaluate(b, among: [a, b], events: []).reasons.contains(.tooCloseToPreviousMeal))
        XCTAssertTrue(eval.evaluate(a, among: [a, b], events: []).reasons.contains(.tooCloseToNextMeal))
    }

    func testThreeHoursApartIsFine() throws {
        let a = try meal(hoursFromT0: 0)
        let b = try meal(hoursFromT0: 3)
        XCTAssertTrue(eval.evaluate(a, among: [a, b], events: []).usable)
        XCTAssertTrue(eval.evaluate(b, among: [a, b], events: []).usable)
    }

    func testUnloggedEatingAfterMealMakesItUnusable() throws {
        let m = try meal()
        let ev = PossibleMealEvent(time: t0.addingTimeInterval(2.5 * 3600))
        XCTAssertEqual(eval.evaluate(m, among: [m], events: [ev]).reasons, [.possibleUnloggedEating])
        let late = PossibleMealEvent(time: t0.addingTimeInterval(5 * 3600))
        XCTAssertTrue(eval.evaluate(m, among: [m], events: [late]).usable)
    }

    func testUserFlagMakesUnusableButKept() throws {
        let m = try meal(flags: [.exercise])
        let q = eval.evaluate(m, among: [m], events: [])
        XCTAssertFalse(q.usable)
        XCTAssertEqual(q.reasons, [.userFlag(.exercise)])
    }

    func testReasonsAreNeutralWording() {
        let all: [UnusableReason] = [.missingCarbs, .missingPreGlucose, .stalePreGlucose, .tooCloseToPreviousMeal,
                                     .tooCloseToNextMeal, .possibleUnloggedEating, .userFlag(.illness)]
        for r in all {
            for bad in ["錯", "失敗", "警告", "不良", "超標"] {
                XCTAssertFalse(r.message.contains(bad), r.message)
            }
        }
    }

    func testProgressCountsOnlyUsableMealsPerType() throws {
        var meals: [MealRecord] = []
        for d in 0..<4 { meals.append(try meal(hoursFromT0: Double(d) * 24)) }            // 4 usable lunches
        meals.append(try meal(hoursFromT0: 100, carbs: nil))                                // unusable lunch
        meals.append(try meal(hoursFromT0: 200, type: .dinner))
        let progress = eval.progress(meals: meals, events: [])
        let lunch = progress.first { $0.mealType == .lunch }!
        XCTAssertEqual(lunch.usableCount, 4)
        XCTAssertEqual(lunch.needed, 10)
        XCTAssertEqual(lunch.remaining, 6)
        XCTAssertFalse(lunch.isUnlocked)
        XCTAssertEqual(progress.first { $0.mealType == .dinner }!.usableCount, 1)
        XCTAssertEqual(progress.count, 4)
    }

    func testMissingADayDoesNotReduceProgress() throws {
        var meals = [try meal(hoursFromT0: 0), try meal(hoursFromT0: 24)]
        let before = eval.progress(meals: meals, events: []).first { $0.mealType == .lunch }!.usableCount
        meals.append(try meal(hoursFromT0: 96)) // days 2 and 3 have nothing
        let after = eval.progress(meals: meals, events: []).first { $0.mealType == .lunch }!.usableCount
        XCTAssertEqual(before, 2)
        XCTAssertEqual(after, 3)
    }

    func testUnlocksAtNeededCount() throws {
        let meals = try (0..<10).map { try meal(hoursFromT0: Double($0) * 24) }
        XCTAssertTrue(eval.progress(meals: meals, events: []).first { $0.mealType == .lunch }!.isUnlocked)
    }
}
