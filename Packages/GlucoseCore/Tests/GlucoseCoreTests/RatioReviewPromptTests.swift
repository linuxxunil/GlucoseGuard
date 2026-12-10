import XCTest
@testable import GlucoseCore

final class RatioReviewPromptTests: XCTestCase {
    let t0 = Date(timeIntervalSince1970: 1_800_000_000)

    func meals(_ count: Int, after offsetDays: Int = 1, type: MealType = .lunch) throws -> [MealRecord] {
        try (0..<count).map { i in
            let time = t0.addingTimeInterval(Double(offsetDays + i) * 86400)
            let g = PreMealGlucose(mgdl: 120, measuredAt: time, origin: .health, wasFresh: true)
            return try MealRecord(time: time, units: 5, carbs: 60, preGlucose: g, mealType: type)
        }
    }

    func testNineNewMealsDoNotPrompt() throws {
        XCTAssertFalse(RatioReviewPrompt.shouldReview(adoptedAt: t0, meals: try meals(9), events: []))
    }

    func testTenNewMealsPrompt() throws {
        XCTAssertTrue(RatioReviewPrompt.shouldReview(adoptedAt: t0, meals: try meals(10), events: []))
    }

    func testNeverAdoptedNeverPrompts() throws {
        XCTAssertFalse(RatioReviewPrompt.shouldReview(adoptedAt: nil, meals: try meals(20), events: []))
    }

    func testMealsBeforeAdoptionDoNotCount() throws {
        let old = try meals(10, after: -20)
        XCTAssertFalse(RatioReviewPrompt.shouldReview(adoptedAt: t0, meals: old, events: []))
    }

    func testUnusableMealsDoNotCount() throws {
        let noCarbs = try (0..<10).map { i -> MealRecord in
            try MealRecord(time: t0.addingTimeInterval(Double(i + 1) * 86400), units: 5)
        }
        XCTAssertFalse(RatioReviewPrompt.shouldReview(adoptedAt: t0, meals: noCarbs, events: []))
    }

    func testMealTypeFilter() throws {
        let m = try meals(10, type: .dinner)
        XCTAssertFalse(RatioReviewPrompt.shouldReview(adoptedAt: t0, meals: m, events: [], mealType: .lunch))
        XCTAssertTrue(RatioReviewPrompt.shouldReview(adoptedAt: t0, meals: m, events: [], mealType: .dinner))
    }
}
