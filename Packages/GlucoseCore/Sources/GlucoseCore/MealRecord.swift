import Foundation

public enum MealType: String, CaseIterable, Codable, Sendable {
    case breakfast, lunch, dinner, other

    public var displayName: String {
        switch self {
        case .breakfast: return "早餐"
        case .lunch: return "午餐"
        case .dinner: return "晚餐"
        case .other: return "其他"
        }
    }
}

/// Things the user marks on a meal that make it unsuitable for back-calculating ratios.
public enum MealFlag: String, CaseIterable, Codable, Sendable {
    case exercise, illness

    public var displayName: String {
        switch self {
        case .exercise: return "運動"
        case .illness: return "生病"
        }
    }
}

public enum GlucoseOrigin: String, Codable, Sendable {
    case health, manual
}

/// Glucose snapshot taken when the meal was logged. The post-meal curve is read from Health on demand.
public struct PreMealGlucose: Hashable, Codable, Sendable {
    public var mgdl: Double
    public var measuredAt: Date
    public var origin: GlucoseOrigin
    public var sourceName: String
    public var trend: GlucoseTrend?
    /// Whether the reading was fresh when the meal was logged.
    public var wasFresh: Bool

    public init(mgdl: Double, measuredAt: Date, origin: GlucoseOrigin, sourceName: String = "",
                trend: GlucoseTrend? = nil, wasFresh: Bool = true) {
        self.mgdl = mgdl
        self.measuredAt = measuredAt
        self.origin = origin
        self.sourceName = sourceName
        self.trend = trend
        self.wasFresh = wasFresh
    }
}

public enum MealRecordError: Error, Equatable, Sendable {
    case missingUnits

    public var message: String {
        switch self {
        case .missingUnits: return "請輸入實際施打的單位數。"
        }
    }
}

/// One meal. The minimum useful record is units + time; everything else is optional.
public struct MealRecord: Identifiable, Hashable, Codable, Sendable {
    public var id: UUID
    public var time: Date
    /// Units actually injected (rapid-acting).
    public var units: Double
    /// What the app suggested at the time, kept next to the actual dose for later learning.
    public var suggestedUnits: Double?
    public var carbs: Double?
    public var preGlucose: PreMealGlucose?
    public var mealType: MealType
    public var note: String
    public var photoFile: String?
    public var flags: Set<MealFlag>
    /// `CyclePhase.rawValue` of the meal's day; nil when unknown.
    public var cyclePhase: String?
    /// True while `cyclePhase` was predicted (no later period start seen yet); nil when no phase.
    public var cyclePhaseIsEstimate: Bool?
    public var temperatureC: Double?

    public init(id: UUID = UUID(), time: Date, units: Double, suggestedUnits: Double? = nil,
                carbs: Double? = nil, preGlucose: PreMealGlucose? = nil, mealType: MealType = .other,
                note: String = "", photoFile: String? = nil, flags: Set<MealFlag> = [],
                cyclePhase: String? = nil, temperatureC: Double? = nil,
                cyclePhaseIsEstimate: Bool? = nil) throws {
        guard units.isFinite, units > 0 else { throw MealRecordError.missingUnits }
        self.id = id
        self.time = time
        self.units = units
        self.suggestedUnits = suggestedUnits
        self.carbs = carbs
        self.preGlucose = preGlucose
        self.mealType = mealType
        self.note = note
        self.photoFile = photoFile
        self.flags = flags
        self.cyclePhase = cyclePhase
        self.cyclePhaseIsEstimate = cyclePhaseIsEstimate
        self.temperatureC = temperatureC
    }

    private enum CodingKeys: String, CodingKey {
        case id, time, units, suggestedUnits, carbs, preGlucose, mealType, note, photoFile, flags, cyclePhase, cyclePhaseIsEstimate, temperatureC
    }

    /// Tolerant decoding: fields added later may be missing in older files.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        time = try c.decode(Date.self, forKey: .time)
        units = try c.decode(Double.self, forKey: .units)
        suggestedUnits = try c.decodeIfPresent(Double.self, forKey: .suggestedUnits)
        carbs = try c.decodeIfPresent(Double.self, forKey: .carbs)
        preGlucose = try c.decodeIfPresent(PreMealGlucose.self, forKey: .preGlucose)
        mealType = try c.decodeIfPresent(MealType.self, forKey: .mealType) ?? .other
        note = try c.decodeIfPresent(String.self, forKey: .note) ?? ""
        photoFile = try c.decodeIfPresent(String.self, forKey: .photoFile)
        flags = try c.decodeIfPresent(Set<MealFlag>.self, forKey: .flags) ?? []
        cyclePhase = try c.decodeIfPresent(String.self, forKey: .cyclePhase)
        cyclePhaseIsEstimate = try c.decodeIfPresent(Bool.self, forKey: .cyclePhaseIsEstimate)
        temperatureC = try c.decodeIfPresent(Double.self, forKey: .temperatureC)
    }

    /// True when carbs are missing (the record is still valid).
    public var isMissingCarbs: Bool { carbs == nil }
}
