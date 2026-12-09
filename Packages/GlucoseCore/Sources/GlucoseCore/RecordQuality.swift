import Foundation

public enum UnusableReason: Hashable, Sendable {
    case missingCarbs
    case missingPreGlucose
    case stalePreGlucose
    case tooCloseToPreviousMeal
    case tooCloseToNextMeal
    case possibleUnloggedEating
    case userFlag(MealFlag)

    /// Neutral wording; never blames the user.
    public var message: String {
        switch self {
        case .missingCarbs: return "缺碳水"
        case .missingPreGlucose: return "缺餐前血糖"
        case .stalePreGlucose: return "餐前血糖資料過舊"
        case .tooCloseToPreviousMeal: return "與上一餐間隔過近"
        case .tooCloseToNextMeal: return "與下一餐間隔過近"
        case .possibleUnloggedEating: return "餐後可能有未記錄的進食"
        case .userFlag(let f): return "你標記了\(f.displayName)"
        }
    }
}

public struct MealQuality: Hashable, Sendable {
    public let usable: Bool
    public let reasons: [UnusableReason]
}

public struct MealProgress: Hashable, Sendable {
    public let mealType: MealType
    public let usableCount: Int
    public let needed: Int

    public var remaining: Int { max(0, needed - usableCount) }
    public var isUnlocked: Bool { usableCount >= needed }
}

public struct RecordQualityEvaluator: Sendable {
    /// Minimum gap to neighbouring meals, in hours.
    public var minSpacingHours: Double = 3
    /// How long after a meal an unlogged rise counts against it, in hours.
    public var observationHours: Double = 4
    /// Usable meals per meal type needed to unlock the next stage.
    public var neededPerMealType: Int = 10

    public init() {}

    public func evaluate(_ meal: MealRecord, among meals: [MealRecord], events: [PossibleMealEvent]) -> MealQuality {
        var reasons: [UnusableReason] = []
        if meal.carbs == nil { reasons.append(.missingCarbs) }
        if let pre = meal.preGlucose {
            if !pre.wasFresh { reasons.append(.stalePreGlucose) }
        } else {
            reasons.append(.missingPreGlucose)
        }

        let spacing = minSpacingHours * 3600
        let others = meals.filter { $0.id != meal.id }
        if others.contains(where: { 0 < meal.time.timeIntervalSince($0.time) && meal.time.timeIntervalSince($0.time) < spacing }) {
            reasons.append(.tooCloseToPreviousMeal)
        }
        if others.contains(where: { 0 < $0.time.timeIntervalSince(meal.time) && $0.time.timeIntervalSince(meal.time) < spacing }) {
            reasons.append(.tooCloseToNextMeal)
        }

        let observation = observationHours * 3600
        if events.contains(where: { 0 < $0.time.timeIntervalSince(meal.time) && $0.time.timeIntervalSince(meal.time) <= observation }) {
            reasons.append(.possibleUnloggedEating)
        }

        for flag in MealFlag.allCases where meal.flags.contains(flag) {
            reasons.append(.userFlag(flag))
        }
        return MealQuality(usable: reasons.isEmpty, reasons: reasons)
    }

    /// Usable-meal counts for each meal type. Missed days never reduce a count.
    public func progress(meals: [MealRecord], events: [PossibleMealEvent]) -> [MealProgress] {
        let usable = meals.filter { evaluate($0, among: meals, events: events).usable }
        return MealType.allCases.map { type in
            MealProgress(mealType: type, usableCount: usable.filter { $0.mealType == type }.count,
                         needed: neededPerMealType)
        }
    }
}
