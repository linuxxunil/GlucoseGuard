import Foundation

/// Typical values the user enters the first time: how long a cycle and a period usually last.
/// The most recent period itself is stored as a `PeriodRecord`.
public struct CycleBaseline: Hashable, Codable, Sendable {
    public static let cycleRange = 18...60
    public static let periodRange = 2...10

    public var typicalCycleLength: Int
    public var typicalPeriodLength: Int

    /// Returns nil when either value is outside its allowed range.
    public init?(typicalCycleLength: Int, typicalPeriodLength: Int) {
        guard Self.cycleRange.contains(typicalCycleLength),
              Self.periodRange.contains(typicalPeriodLength) else { return nil }
        self.typicalCycleLength = typicalCycleLength
        self.typicalPeriodLength = typicalPeriodLength
    }
}

public enum CycleRegularity: Hashable, Sendable {
    /// Fewer than three real cycles: not enough to tell.
    case unknown
    case regular
    /// The longest and shortest recent cycles differ by more than the allowed spread.
    case irregular(spreadDays: Int)
}

/// Estimates that start from the user's typical values and move toward the real records as
/// they accumulate. The typical value counts as `baselineWeight` cycles.
public enum CycleProfile {
    public static let baselineWeight = 2
    public static let recentCycles = 6
    public static let maxRegularSpread = 7
    public static let defaultCycleLength = 28
    public static let defaultPeriodLength = 5

    /// (typical × weight + sum of the most recent real values) ÷ (weight + count), rounded.
    /// Without a typical value: plain average of the recent values, or `fallback` when none.
    public static func weightedEstimate(typical: Int?, actual: [Int], fallback: Int) -> Int {
        let recent = Array(actual.suffix(recentCycles))
        let weight = typical == nil ? 0 : baselineWeight
        let total = Double((typical ?? 0) * weight + recent.reduce(0, +))
        let count = weight + recent.count
        guard count > 0 else { return fallback }
        return Int((total / Double(count)).rounded())
    }

    /// Only plausible cycle lengths (18–60 days) are passed in by callers.
    public static func cycleLength(baseline: CycleBaseline?, actualLengths: [Int]) -> Int {
        let plausible = actualLengths.filter { CycleBaseline.cycleRange.contains($0) }
        return weightedEstimate(typical: baseline?.typicalCycleLength, actual: plausible,
                                fallback: defaultCycleLength)
    }

    public static func periodLength(baseline: CycleBaseline?, actualLengths: [Int]) -> Int {
        let plausible = actualLengths.filter { CycleBaseline.periodRange.contains($0) }
        return weightedEstimate(typical: baseline?.typicalPeriodLength, actual: plausible,
                                fallback: defaultPeriodLength)
    }

    public static func regularity(actualLengths: [Int]) -> CycleRegularity {
        let recent = Array(actualLengths.filter { CycleBaseline.cycleRange.contains($0) }.suffix(recentCycles))
        guard recent.count >= 3, let lo = recent.min(), let hi = recent.max() else { return .unknown }
        let spread = hi - lo
        return spread > maxRegularSpread ? .irregular(spreadDays: spread) : .regular
    }
}

/// The two cycle-dosing switches. Both are off until the user turns them on.
public struct CycleDosingSettings: Hashable, Codable, Sendable {
    public var mealFactorEnabled: Bool
    public var longActingPlanEnabled: Bool

    public init(mealFactorEnabled: Bool = false, longActingPlanEnabled: Bool = false) {
        self.mealFactorEnabled = mealFactorEnabled
        self.longActingPlanEnabled = longActingPlanEnabled
    }

    private enum CodingKeys: String, CodingKey { case mealFactorEnabled, longActingPlanEnabled }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        mealFactorEnabled = try c.decodeIfPresent(Bool.self, forKey: .mealFactorEnabled) ?? false
        longActingPlanEnabled = try c.decodeIfPresent(Bool.self, forKey: .longActingPlanEnabled) ?? false
    }
}
