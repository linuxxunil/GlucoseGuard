import Foundation

/// A meal the user saved to reuse: name, carbs and optionally a photo.
public struct MyMeal: Identifiable, Hashable, Codable, Sendable {
    public var id: UUID
    public var name: String
    public var carbs: Double
    public var photoFile: String?

    public init(id: UUID = UUID(), name: String, carbs: Double, photoFile: String? = nil) {
        self.id = id
        self.name = name
        self.carbs = carbs
        self.photoFile = photoFile
    }
}

/// One daily long-acting injection.
public struct LongActingEntry: Identifiable, Hashable, Codable, Sendable {
    public var id: UUID
    public var time: Date
    public var units: Double
    public var suggestedUnits: Double?

    public init(id: UUID = UUID(), time: Date, units: Double, suggestedUnits: Double? = nil) {
        self.id = id
        self.time = time
        self.units = units
        self.suggestedUnits = suggestedUnits
    }
}

/// Settings for the context features (temperature lookup).
public struct ContextSettings: Equatable, Codable, Sendable {
    public static let taipeiLatitude = 25.03
    public static let taipeiLongitude = 121.56

    public var weatherEnabled: Bool
    public var latitude: Double
    public var longitude: Double

    public init(weatherEnabled: Bool = true, latitude: Double = ContextSettings.taipeiLatitude,
                longitude: Double = ContextSettings.taipeiLongitude) {
        self.weatherEnabled = weatherEnabled
        self.latitude = latitude
        self.longitude = longitude
    }

    private enum CodingKeys: String, CodingKey { case weatherEnabled, latitude, longitude }

    /// Tolerant decoding: a missing field falls back to its default.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        weatherEnabled = try c.decodeIfPresent(Bool.self, forKey: .weatherEnabled) ?? true
        latitude = try c.decodeIfPresent(Double.self, forKey: .latitude) ?? Self.taipeiLatitude
        longitude = try c.decodeIfPresent(Double.self, forKey: .longitude) ?? Self.taipeiLongitude
    }
}

/// Everything the app stores on the phone, as one versioned JSON document.
public struct StoreSnapshot: Equatable, Codable, Sendable {
    public static let currentVersion = 2

    public var schemaVersion: Int
    public var meals: [MealRecord]
    public var myMeals: [MyMeal]
    public var longActing: [LongActingEntry]
    public var settings: InsulinSettings
    /// Start times of possible-meal events the user dismissed.
    public var dismissedEvents: [Date]
    /// Periods logged by the user (start and, once known, end). Replaces the version-1
    /// `manualPeriodStarts`, which are converted on load.
    public var periods: [PeriodRecord]
    public var contextSettings: ContextSettings
    /// Typical cycle values entered at first use; nil until the user sets them.
    public var cycleBaseline: CycleBaseline?
    public var cycleDosing: CycleDosingSettings

    public init(schemaVersion: Int = StoreSnapshot.currentVersion, meals: [MealRecord] = [],
                myMeals: [MyMeal] = [], longActing: [LongActingEntry] = [],
                settings: InsulinSettings = InsulinSettings(), dismissedEvents: [Date] = [],
                periods: [PeriodRecord] = [], contextSettings: ContextSettings = ContextSettings(),
                cycleBaseline: CycleBaseline? = nil, cycleDosing: CycleDosingSettings = CycleDosingSettings()) {
        self.schemaVersion = schemaVersion
        self.meals = meals
        self.myMeals = myMeals
        self.longActing = longActing
        self.settings = settings
        self.dismissedEvents = dismissedEvents
        self.periods = periods
        self.contextSettings = contextSettings
        self.cycleBaseline = cycleBaseline
        self.cycleDosing = cycleDosing
    }

    public static func == (a: StoreSnapshot, b: StoreSnapshot) -> Bool {
        a.schemaVersion == b.schemaVersion && a.meals == b.meals && a.myMeals == b.myMeals
            && a.longActing == b.longActing && a.settings == b.settings && a.dismissedEvents == b.dismissedEvents
            && a.periods == b.periods && a.contextSettings == b.contextSettings
            && a.cycleBaseline == b.cycleBaseline && a.cycleDosing == b.cycleDosing
    }
}

public struct StoreLoadResult: Sendable {
    public var snapshot: StoreSnapshot
    /// Records that could not be read and were left out.
    public var skippedRecords: Int
    /// The file as a whole could not be parsed; `snapshot` is empty.
    public var wasCorrupted: Bool
    /// The file was written by a newer version of the app.
    public var isFromNewerVersion: Bool

    public init(snapshot: StoreSnapshot, skippedRecords: Int, wasCorrupted: Bool, isFromNewerVersion: Bool) {
        self.snapshot = snapshot
        self.skippedRecords = skippedRecords
        self.wasCorrupted = wasCorrupted
        self.isFromNewerVersion = isFromNewerVersion
    }
}

public enum StoreCoding {
    public static func encoder() -> JSONEncoder {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        return e
    }

    public static func decoder() -> JSONDecoder {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }

    public static func encode(_ snapshot: StoreSnapshot) throws -> Data {
        try encoder().encode(snapshot)
    }

    /// Never throws: a damaged file yields an empty snapshot flagged as corrupted, and a damaged
    /// record is skipped without losing the others. Unknown fields are ignored.
    public static func decode(_ data: Data) -> StoreLoadResult {
        guard let any = try? JSONSerialization.jsonObject(with: data), let root = any as? [String: Any] else {
            return StoreLoadResult(snapshot: StoreSnapshot(), skippedRecords: 0, wasCorrupted: true,
                                   isFromNewerVersion: false)
        }
        var skipped = 0
        func records<T: Decodable>(_ key: String, as: T.Type) -> [T] {
            guard let items = root[key] as? [Any] else { return [] }
            return items.compactMap { item in
                guard let d = try? JSONSerialization.data(withJSONObject: item),
                      let value = try? decoder().decode(T.self, from: d) else {
                    skipped += 1
                    return nil
                }
                return value
            }
        }
        func single<T: Decodable>(_ key: String, as: T.Type) -> T? {
            guard let item = root[key], JSONSerialization.isValidJSONObject(item),
                  let d = try? JSONSerialization.data(withJSONObject: item) else { return nil }
            return try? decoder().decode(T.self, from: d)
        }

        let version = (root["schemaVersion"] as? Int) ?? 1
        let dismissed: [Date] = (root["dismissedEvents"] as? [String])?.compactMap {
            ISO8601DateFormatter().date(from: $0)
        } ?? []
        // Version 1 stored only start dates; each becomes a period without an end date.
        var periods = records("periods", as: PeriodRecord.self)
        if root["periods"] == nil {
            let legacy: [Date] = (root["manualPeriodStarts"] as? [String])?.compactMap {
                ISO8601DateFormatter().date(from: $0)
            } ?? []
            periods = legacy.map { PeriodRecord(start: $0) }
        }
        let snapshot = StoreSnapshot(
            schemaVersion: version,
            meals: records("meals", as: MealRecord.self),
            myMeals: records("myMeals", as: MyMeal.self),
            longActing: records("longActing", as: LongActingEntry.self),
            settings: single("settings", as: InsulinSettings.self) ?? InsulinSettings(),
            dismissedEvents: dismissed,
            periods: periods,
            contextSettings: single("contextSettings", as: ContextSettings.self) ?? ContextSettings(),
            cycleBaseline: single("cycleBaseline", as: CycleBaseline.self),
            cycleDosing: single("cycleDosing", as: CycleDosingSettings.self) ?? CycleDosingSettings())
        return StoreLoadResult(snapshot: snapshot, skippedRecords: skipped, wasCorrupted: false,
                               isFromNewerVersion: version > StoreSnapshot.currentVersion)
    }
}
