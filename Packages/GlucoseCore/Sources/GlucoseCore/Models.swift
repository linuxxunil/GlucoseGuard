import Foundation

/// One blood glucose reading, always stored in mg/dL.
public struct GlucoseReading: Hashable, Codable, Sendable {
    /// When the reading was measured (HealthKit sample end date).
    public let date: Date
    public let mgdl: Double
    /// Name of the app or device that wrote the sample (e.g. 安耐糖).
    public let source: String

    public init(date: Date, mgdl: Double, source: String = "") {
        self.date = date
        self.mgdl = mgdl
        self.source = source
    }
}

/// Target range used for colouring and the chart band.
public struct GlucoseTargets: Hashable, Codable, Sendable {
    public var low: Double
    public var high: Double

    public init(low: Double = 70, high: Double = 180) {
        self.low = low
        self.high = high
    }

    public static let standard = GlucoseTargets()

    public func status(of mgdl: Double) -> GlucoseStatus {
        if mgdl < low { return .low }
        if mgdl > high { return .high }
        return .inRange
    }
}

public enum GlucoseStatus: String, Sendable {
    case low, inRange, high

    public var displayName: String {
        switch self {
        case .low: return "低於目標"
        case .inRange: return "目標範圍內"
        case .high: return "高於目標"
        }
    }
}

public enum GlucoseUnit: String, CaseIterable, Codable, Sendable {
    case mgdl
    case mmol

    public static let mgdlPerMmol = 18.016

    public var label: String { self == .mgdl ? "mg/dL" : "mmol/L" }

    public static func mgdl(fromMmol mmol: Double) -> Double { mmol * mgdlPerMmol }

    /// Converts a value entered in this unit to mg/dL.
    public func toMgdl(_ value: Double) -> Double {
        self == .mgdl ? value : Self.mgdl(fromMmol: value)
    }

    /// Converts mg/dL to this unit.
    public func value(fromMgdl v: Double) -> Double {
        self == .mgdl ? v : v / Self.mgdlPerMmol
    }

    /// mg/dL: whole number; mmol/L: one decimal.
    public func format(_ mgdl: Double) -> String {
        switch self {
        case .mgdl: return String(format: "%.0f", mgdl)
        case .mmol: return String(format: "%.1f", mgdl / Self.mgdlPerMmol)
        }
    }
}
