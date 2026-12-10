import Foundation

/// Cycle phase and temperature for one day.
public struct MealContext: Equatable, Sendable {
    public var phase: CyclePhase?
    /// True when `phase` is a prediction (next period not recorded yet); nil when no phase.
    public var phaseIsEstimate: Bool?
    public var temperatureC: Double?

    public init(phase: CyclePhase? = nil, phaseIsEstimate: Bool? = nil, temperatureC: Double? = nil) {
        self.phase = phase
        self.phaseIsEstimate = phaseIsEstimate
        self.temperatureC = temperatureC
    }
}

public enum ContextResolver {
    /// Context of the day `date` falls on (not the day of the call), so back-filled meals
    /// get their own day's values. Missing data leaves the field nil.
    public static func resolve(date: Date, cycle: CycleAnalyzer?,
                               temperature: (Date) -> Double?,
                               calendar: Calendar = .current) -> MealContext {
        let day = calendar.startOfDay(for: date)
        let info = cycle?.info(for: day)
        return MealContext(phase: info?.phase, phaseIsEstimate: info.map(\.isPredicted),
                           temperatureC: temperature(day))
    }

    /// Fills fields that are still empty and replaces predicted phases once a real one can be
    /// derived. Never overwrites any other existing value. Returns the updated meals and
    /// whether anything changed (so callers write the file only when needed).
    public static func backfill(_ meals: [MealRecord], cycle: CycleAnalyzer?,
                                temperature: (Date) -> Double?,
                                calendar: Calendar = .current) -> (meals: [MealRecord], changed: Bool) {
        var changed = false
        var result = meals
        for i in result.indices {
            let m = result[i]
            let needsPhase = m.cyclePhase == nil || m.cyclePhaseIsEstimate == true
            let needsTemp = m.temperatureC == nil
            guard needsPhase || needsTemp else { continue }

            let ctx = resolve(date: m.time, cycle: cycle, temperature: temperature, calendar: calendar)
            if let phase = ctx.phase {
                if m.cyclePhase == nil {
                    result[i].cyclePhase = phase.rawValue
                    result[i].cyclePhaseIsEstimate = ctx.phaseIsEstimate
                    changed = true
                } else if m.cyclePhaseIsEstimate == true, ctx.phaseIsEstimate == false {
                    result[i].cyclePhase = phase.rawValue
                    result[i].cyclePhaseIsEstimate = false
                    changed = true
                }
            }
            if needsTemp, let t = ctx.temperatureC {
                result[i].temperatureC = t
                changed = true
            }
        }
        return (result, changed)
    }
}
