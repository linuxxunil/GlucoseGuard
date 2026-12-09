import Foundation

public enum DoseIssue: Hashable, Sendable {
    case notPositive
    case offIncrement(Double)
    case aboveMax(Double)

    /// Only a non-positive dose cannot be saved; the others ask the user to double-check.
    public var isBlocking: Bool { self == .notPositive }

    public var message: String {
        switch self {
        case .notPositive:
            return "請輸入大於 0 的單位數。"
        case .offIncrement(let step):
            return "這支筆的最小刻度是 \(DoseValidator.format(step)) 單位，請確認實際施打量。"
        case .aboveMax(let max):
            return "超過單次上限 \(DoseValidator.format(max)) 單位，請確認實際施打量。"
        }
    }
}

public struct DoseValidator: Sendable {
    public var increment: Double
    public var maxDose: Double

    public init(increment: Double, maxDose: Double) {
        self.increment = increment
        self.maxDose = maxDose
    }

    public init(settings: InsulinSettings) {
        self.init(increment: settings.increment, maxDose: settings.maxSingleDose)
    }

    public func issues(for units: Double) -> [DoseIssue] {
        guard units.isFinite, units > 0 else { return [.notPositive] }
        var result: [DoseIssue] = []
        if !isOnIncrement(units) { result.append(.offIncrement(increment)) }
        if units > maxDose { result.append(.aboveMax(maxDose)) }
        return result
    }

    /// Rounds to the nearest step (halves round up), never below 0.
    public func round(_ units: Double) -> Double {
        guard increment > 0, units.isFinite else { return 0 }
        return max(0, (units / increment + 0.5).rounded(.down) * increment)
    }

    func isOnIncrement(_ units: Double) -> Bool {
        guard increment > 0 else { return true }
        let steps = units / increment
        return abs(steps - steps.rounded()) < 1e-9
    }

    static func format(_ v: Double) -> String {
        v == v.rounded() ? String(format: "%.0f", v) : String(format: "%g", v)
    }
}
