import Foundation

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

    public init(phase: CyclePhase, cycleDay: Int, cycleLength: Int, isPredicted: Bool) {
        self.phase = phase
        self.cycleDay = cycleDay
        self.cycleLength = cycleLength
        self.isPredicted = isPredicted
    }
}
