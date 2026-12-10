import Foundation

/// Decides when to suggest looking at the ratio estimates again after one was adopted.
/// It only prompts; adopted values are never changed automatically.
public enum RatioReviewPrompt {
    public static let newMealsNeeded = 10

    /// True when at least `newMealsNeeded` usable meals were recorded after `adoptedAt`
    /// (restricted to `mealType` when given). Never prompts when nothing was adopted.
    public static func shouldReview(adoptedAt: Date?, meals: [MealRecord], events: [PossibleMealEvent],
                                    mealType: MealType? = nil,
                                    evaluator: RecordQualityEvaluator = RecordQualityEvaluator()) -> Bool {
        guard let adoptedAt else { return false }
        let newUsable = meals.filter { meal in
            meal.time > adoptedAt && (mealType == nil || meal.mealType == mealType)
                && evaluator.evaluate(meal, among: meals, events: events).usable
        }
        return newUsable.count >= newMealsNeeded
    }
}
