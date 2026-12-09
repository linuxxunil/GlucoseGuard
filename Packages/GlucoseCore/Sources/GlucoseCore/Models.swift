import Foundation

// MARK: - Raw inputs (platform-independent; the app maps HealthKit samples into these)

/// One blood glucose reading, always stored in mg/dL.
public struct GlucoseReading: Hashable, Sendable {
    public let date: Date
    public let mgdl: Double
    public init(date: Date, mgdl: Double) {
        self.date = date
        self.mgdl = mgdl
    }
}

public enum InsulinKind: String, CaseIterable, Codable, Sendable {
    case basal
    case bolus
    case unknown

    public var displayName: String {
        switch self {
        case .basal: return "基礎（長效）"
        case .bolus: return "餐前／校正（速效）"
        case .unknown: return "未分類"
        }
    }
}

public struct InsulinDose: Hashable, Sendable {
    public let date: Date
    public let units: Double
    public let kind: InsulinKind
    public init(date: Date, units: Double, kind: InsulinKind) {
        self.date = date
        self.units = units
        self.kind = kind
    }
}

public struct CarbEntry: Hashable, Sendable {
    public let date: Date
    public let grams: Double
    public init(date: Date, grams: Double) {
        self.date = date
        self.grams = grams
    }
}

/// A day with recorded menstrual bleeding.
public struct FlowRecord: Hashable, Sendable {
    public let date: Date
    /// True when the source explicitly marked this as the first day of a cycle
    /// (HealthKit `HKMetadataKeyMenstrualCycleStart`).
    public let isCycleStart: Bool
    public init(date: Date, isCycleStart: Bool = false) {
        self.date = date
        self.isCycleStart = isCycleStart
    }
}

/// Daily outdoor temperature in °C.
public struct DailyWeather: Hashable, Codable, Sendable {
    public let day: Date
    public let meanC: Double
    public let maxC: Double?
    public let minC: Double?
    public init(day: Date, meanC: Double, maxC: Double? = nil, minC: Double? = nil) {
        self.day = day
        self.meanC = meanC
        self.maxC = maxC
        self.minC = minC
    }
}

// MARK: - Settings

public struct GlucoseTargets: Hashable, Codable, Sendable {
    public var low: Double
    public var high: Double
    public init(low: Double = 70, high: Double = 180) {
        self.low = low
        self.high = high
    }
    public static let standard = GlucoseTargets()
}

public enum GlucoseUnit: String, CaseIterable, Codable, Sendable {
    case mgdl
    case mmol

    public static let mgdlPerMmol = 18.016

    public var label: String { self == .mgdl ? "mg/dL" : "mmol/L" }

    public func value(fromMgdl v: Double) -> Double {
        self == .mgdl ? v : v / Self.mgdlPerMmol
    }

    public func format(_ mgdl: Double) -> String {
        switch self {
        case .mgdl: return String(format: "%.0f", mgdl)
        case .mmol: return String(format: "%.1f", mgdl / Self.mgdlPerMmol)
        }
    }

    /// Formats a difference (e.g. +12 mg/dL) with an explicit sign.
    public func formatDelta(_ mgdl: Double) -> String {
        switch self {
        case .mgdl: return String(format: "%+.0f", mgdl)
        case .mmol: return String(format: "%+.1f", mgdl / Self.mgdlPerMmol)
        }
    }
}

// MARK: - Context categories

public enum CyclePhase: String, CaseIterable, Codable, Sendable, Comparable {
    case menstrual
    case follicular
    case ovulatory
    case luteal

    public var displayName: String {
        switch self {
        case .menstrual: return "月經期"
        case .follicular: return "濾泡期"
        case .ovulatory: return "排卵期"
        case .luteal: return "黃體期"
        }
    }

    private var order: Int {
        switch self {
        case .menstrual: return 0
        case .follicular: return 1
        case .ovulatory: return 2
        case .luteal: return 3
        }
    }

    public static func < (lhs: CyclePhase, rhs: CyclePhase) -> Bool { lhs.order < rhs.order }
}

public enum TemperatureBand: String, CaseIterable, Codable, Sendable, Comparable {
    case cold
    case cool
    case warm
    case hot

    public static func of(_ celsius: Double) -> TemperatureBand {
        switch celsius {
        case ..<15: return .cold
        case ..<22: return .cool
        case ..<28: return .warm
        default: return .hot
        }
    }

    public var displayName: String {
        switch self {
        case .cold: return "寒冷 <15°C"
        case .cool: return "涼爽 15–22°C"
        case .warm: return "溫暖 22–28°C"
        case .hot: return "炎熱 ≥28°C"
        }
    }

    public var shortName: String {
        switch self {
        case .cold: return "寒冷"
        case .cool: return "涼爽"
        case .warm: return "溫暖"
        case .hot: return "炎熱"
        }
    }

    private var order: Int {
        switch self {
        case .cold: return 0
        case .cool: return 1
        case .warm: return 2
        case .hot: return 3
        }
    }

    public static func < (lhs: TemperatureBand, rhs: TemperatureBand) -> Bool { lhs.order < rhs.order }
}

public struct CycleInfo: Hashable, Sendable {
    public let phase: CyclePhase
    /// 1-based day within the cycle.
    public let cycleDay: Int
    public let cycleLength: Int
    /// True when the cycle length is a prediction (the next period has not been recorded yet).
    public let isPredicted: Bool
}

// MARK: - Derived per-day summary

public struct DailySummary: Hashable, Sendable, Identifiable {
    public var id: Date { day }
    public let day: Date
    public let readingCount: Int
    public let meanGlucose: Double?
    public let sdGlucose: Double?
    public let minGlucose: Double?
    public let maxGlucose: Double?
    /// Percentages 0–100, by reading count.
    public let timeInRange: Double?
    public let timeBelow: Double?
    public let timeAbove: Double?
    public let basalUnits: Double
    public let bolusUnits: Double
    public let unknownUnits: Double
    public let hasInsulinData: Bool
    public let carbsGrams: Double?
    public let cycle: CycleInfo?
    public let temperatureC: Double?

    public var totalInsulin: Double? { hasInsulinData ? basalUnits + bolusUnits + unknownUnits : nil }
    public var phase: CyclePhase? { cycle?.phase }
    public var temperatureBand: TemperatureBand? { temperatureC.map(TemperatureBand.of) }

    /// Coefficient of variation (%) — glycaemic variability.
    public var cv: Double? {
        guard let m = meanGlucose, let sd = sdGlucose, m > 0 else { return nil }
        return sd / m * 100
    }

    /// Higher is better: rewards time in range, penalises hypoglycaemia twice as hard.
    public var controlScore: Double? {
        guard let tir = timeInRange, let below = timeBelow else { return nil }
        return tir - 2 * below
    }
}
