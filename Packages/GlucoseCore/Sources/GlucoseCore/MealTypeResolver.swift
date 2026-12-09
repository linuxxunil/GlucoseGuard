import Foundation

/// Hour windows [start, end) for each meal type. Anything outside is `.other`.
public struct MealTimeWindows: Hashable, Codable, Sendable {
    public var breakfast: Range<Int>
    public var lunch: Range<Int>
    public var dinner: Range<Int>

    public init(breakfast: Range<Int> = 5..<10, lunch: Range<Int> = 10..<15, dinner: Range<Int> = 16..<21) {
        self.breakfast = breakfast
        self.lunch = lunch
        self.dinner = dinner
    }

    public static let standard = MealTimeWindows()
}

public struct MealTypeResolver: Sendable {
    public var windows: MealTimeWindows

    public init(windows: MealTimeWindows = .standard) {
        self.windows = windows
    }

    public func resolve(_ date: Date, calendar: Calendar = .current) -> MealType {
        let hour = calendar.component(.hour, from: date)
        if windows.breakfast.contains(hour) { return .breakfast }
        if windows.lunch.contains(hour) { return .lunch }
        if windows.dinner.contains(hour) { return .dinner }
        return .other
    }
}
