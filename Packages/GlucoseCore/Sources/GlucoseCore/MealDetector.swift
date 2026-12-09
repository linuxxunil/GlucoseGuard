import Foundation

/// A rise in glucose that looks like eating but has no meal record nearby.
public struct PossibleMealEvent: Hashable, Identifiable, Sendable {
    /// When the rise started.
    public let time: Date
    public var id: Date { time }

    public init(time: Date) {
        self.time = time
    }
}

public struct MealDetectorParameters: Hashable, Sendable {
    /// Minimum rise in mg/dL.
    public var riseMgdl: Double = 40
    /// The rise has to happen within this many minutes.
    public var windowMinutes: Double = 30
    /// No meal record within this many hours of the event.
    public var mealExclusionHours: Double = 2
    /// Dismissed events match a new one within this many minutes.
    public var dismissToleranceMinutes: Double = 30

    public init() {}
}

/// Rule-based detector. It only looks at Health readings and meal records; nothing leaves the phone.
public struct MealDetector: Sendable {
    public var parameters: MealDetectorParameters

    public init(parameters: MealDetectorParameters = MealDetectorParameters()) {
        self.parameters = parameters
    }

    /// All possible meals in `readings` that have no meal record within the exclusion window.
    public func detect(readings: [GlucoseReading], meals: [MealRecord]) -> [PossibleMealEvent] {
        let sorted = readings.sorted { $0.date < $1.date }
        let window = parameters.windowMinutes * 60
        let exclusion = parameters.mealExclusionHours * 3600
        var events: [PossibleMealEvent] = []
        var lowIndex = 0

        for i in sorted.indices {
            while sorted[i].date.timeIntervalSince(sorted[lowIndex].date) > window { lowIndex += 1 }
            // Lowest reading within the window ending at i (the latest one on ties, i.e. where the rise starts).
            var minReading = sorted[lowIndex]
            for j in lowIndex...i where sorted[j].mgdl <= minReading.mgdl { minReading = sorted[j] }
            guard sorted[i].mgdl - minReading.mgdl >= parameters.riseMgdl else { continue }

            let start = minReading.date
            if let last = events.last, start.timeIntervalSince(last.time) < exclusion { continue }
            if meals.contains(where: { abs($0.time.timeIntervalSince(start)) <= exclusion }) { continue }
            events.append(PossibleMealEvent(time: start))
        }
        return events
    }

    /// Events the user has not dismissed yet.
    public func pending(events: [PossibleMealEvent], dismissed: [Date]) -> [PossibleMealEvent] {
        let tolerance = parameters.dismissToleranceMinutes * 60
        return events.filter { e in
            !dismissed.contains { abs($0.timeIntervalSince(e.time)) <= tolerance }
        }
    }
}
