import Foundation

/// Reads how a meal turned out from the glucose readings after it.
public enum MealOutcomeCalculator {
    /// nil until the observation window has fully passed, or when too many readings are missing.
    public static func outcome(mealTime: Date, readings: [GlucoseReading], now: Date,
                               observationHours: Double = 4, minReadings: Int = 40) -> MealOutcome? {
        let windowEnd = mealTime.addingTimeInterval(observationHours * 3600)
        guard now >= windowEnd else { return nil }
        let window = readings.filter { $0.date >= mealTime && $0.date <= windowEnd }
        guard window.count >= minReadings,
              let lo = window.map(\.mgdl).min(), let hi = window.map(\.mgdl).max() else { return nil }
        // Reading closest to exactly four hours after the meal, within 3.5–4.5 hours.
        let target = mealTime.addingTimeInterval(4 * 3600)
        let end = readings
            .filter { abs($0.date.timeIntervalSince(target)) <= 1800 }
            .min { abs($0.date.timeIntervalSince(target)) < abs($1.date.timeIntervalSince(target)) }?.mgdl
        return MealOutcome(minMgdl: lo, peakMgdl: hi, endMgdl: end)
    }
}

public struct FastingWindowParameters: Hashable, Sendable {
    public var fastingStartHour = 4
    public var fastingEndHour = 7
    public var overnightStartHour = 0
    public var overnightEndHour = 6
    public var minReadings = 20
    /// A meal this many hours before the fasting window (or inside it) means it is not fasting.
    public var mealClearanceHours: Double = 4

    public init() {}
}

/// Builds the per-day fasting summaries used for the long-acting suggestion.
public enum FastingDayBuilder {
    public static func days(readings: [GlucoseReading], meals: [MealRecord], now: Date, lastDays: Int = 7,
                            calendar: Calendar = .current,
                            parameters: FastingWindowParameters = FastingWindowParameters()) -> [FastingDay] {
        let today = calendar.startOfDay(for: now)
        var result: [FastingDay] = []
        for offset in stride(from: lastDays - 1, through: 0, by: -1) {
            guard let day = calendar.date(byAdding: .day, value: -offset, to: today),
                  let fastStart = calendar.date(byAdding: .hour, value: parameters.fastingStartHour, to: day),
                  let fastEnd = calendar.date(byAdding: .hour, value: parameters.fastingEndHour, to: day),
                  let nightStart = calendar.date(byAdding: .hour, value: parameters.overnightStartHour, to: day),
                  let nightEnd = calendar.date(byAdding: .hour, value: parameters.overnightEndHour, to: day)
            else { continue }
            // Today's window only counts once it is over.
            guard now >= fastEnd else { continue }

            let fastReadings = readings.filter { $0.date >= fastStart && $0.date < fastEnd }
            let clearance = parameters.mealClearanceHours * 3600
            let hadMeal = meals.contains {
                $0.time >= fastStart.addingTimeInterval(-clearance) && $0.time <= fastEnd
            }
            let mean: Double? = (fastReadings.count >= parameters.minReadings && !hadMeal)
                ? fastReadings.map(\.mgdl).reduce(0, +) / Double(fastReadings.count) : nil
            let night = readings.filter { $0.date >= nightStart && $0.date < nightEnd }.map(\.mgdl).min()
            result.append(FastingDay(day: day, fastingMeanMgdl: mean, overnightLowMgdl: night))
        }
        return result
    }
}
