import Foundation

public enum InsulinKind: String, Codable, Sendable {
    case rapid, longActing
}

/// Built-in pen specification. Values are defaults only; the user can override every one of them.
public struct PenSpec: Hashable, Codable, Sendable, Identifiable {
    public var id: String
    public var brand: String
    public var name: String
    /// Smallest dose step in units.
    public var increment: Double
    /// Largest single dose in units.
    public var maxSingleDose: Double
    public var sourceNote: String
    /// Date the values were checked against a source (yyyy-MM-dd); nil means not verified.
    public var verifiedOn: String?

    public init(id: String, brand: String, name: String, increment: Double, maxSingleDose: Double,
                sourceNote: String, verifiedOn: String? = nil) {
        self.id = id
        self.brand = brand
        self.name = name
        self.increment = increment
        self.maxSingleDose = maxSingleDose
        self.sourceNote = sourceNote
        self.verifiedOn = verifiedOn
    }
}

public struct InsulinProduct: Hashable, Codable, Sendable, Identifiable {
    public var id: String
    public var brand: String
    public var name: String
    public var kind: InsulinKind
    /// Default duration of insulin action in hours (rapid-acting only).
    public var defaultDIAHours: Double?
    public var sourceNote: String
    public var verifiedOn: String?

    public init(id: String, brand: String, name: String, kind: InsulinKind, defaultDIAHours: Double? = nil,
                sourceNote: String, verifiedOn: String? = nil) {
        self.id = id
        self.brand = brand
        self.name = name
        self.kind = kind
        self.defaultDIAHours = defaultDIAHours
        self.sourceNote = sourceNote
        self.verifiedOn = verifiedOn
    }
}

public enum InsulinCatalog {
    public static let unknownPenID = "unknown"
    public static let defaultDIAHours: Double = 4
    public static let unknownPen = PenSpec(
        id: unknownPenID, brand: "", name: "不確定",
        increment: 1, maxSingleDose: 30,
        sourceNote: "未選擇筆型時的保守預設：整數單位、單次上限 30 單位")

    private static let novoSource = "Novo Nordisk 產品資料與說明書"

    public static let pens: [PenSpec] = [
        PenSpec(id: "novopen-4", brand: "Novo Nordisk", name: "NovoPen 4", increment: 1, maxSingleDose: 60,
                sourceNote: novoSource, verifiedOn: "2026-12-09"),
        PenSpec(id: "novopen-5", brand: "Novo Nordisk", name: "NovoPen 5", increment: 1, maxSingleDose: 60,
                sourceNote: novoSource, verifiedOn: "2026-12-09"),
        PenSpec(id: "novopen-6", brand: "Novo Nordisk", name: "NovoPen 6", increment: 1, maxSingleDose: 60,
                sourceNote: novoSource, verifiedOn: "2026-12-09"),
        PenSpec(id: "novopen-echo", brand: "Novo Nordisk", name: "NovoPen Echo", increment: 0.5, maxSingleDose: 30,
                sourceNote: novoSource, verifiedOn: "2026-12-09"),
        PenSpec(id: "novopen-echo-plus", brand: "Novo Nordisk", name: "NovoPen Echo Plus", increment: 0.5, maxSingleDose: 30,
                sourceNote: novoSource, verifiedOn: "2026-12-09"),
        unknownPen,
    ]

    public static let products: [InsulinProduct] = [
        InsulinProduct(id: "novorapid-penfill", brand: "Novo Nordisk", name: "NovoRapid Penfill 3 mL",
                       kind: .rapid, defaultDIAHours: defaultDIAHours,
                       sourceNote: "作用時間各資料來源不一（約 3–5 小時），預設 4 小時，請與醫師確認"),
        InsulinProduct(id: "tresiba-flextouch-u100", brand: "Novo Nordisk", name: "Tresiba（德谷）FlexTouch U100",
                       kind: .longActing,
                       sourceNote: "單次上限的資料來源不一致（60 或 80 單位），請以實際產品說明書為準"),
        InsulinProduct(id: "tresiba-penfill", brand: "Novo Nordisk", name: "Tresiba（德谷）Penfill 3 mL",
                       kind: .longActing,
                       sourceNote: "與重複使用的筆搭配，刻度與上限以筆型為準"),
    ]

    public static func pen(id: String) -> PenSpec {
        pens.first { $0.id == id } ?? unknownPen
    }

    public static func product(id: String?) -> InsulinProduct? {
        guard let id else { return nil }
        return products.first { $0.id == id }
    }
}

public enum RatioSource: String, Codable, Sendable {
    case user, doctor
    /// Back-calculated from the user's own records and adopted by the user; not confirmed by a doctor.
    case estimated
}

/// User-entered ratios for one meal type. Any field may be left empty.
public struct RatioSet: Hashable, Codable, Sendable {
    /// Grams of carbohydrate covered by 1 unit.
    public var icr: Double?
    /// mg/dL lowered by 1 unit.
    public var isf: Double?
    /// Target glucose in mg/dL.
    public var target: Double?
    public var source: RatioSource
    /// Confidence of the estimate that was adopted; only meaningful when `source == .estimated`.
    public var estimateConfidence: Confidence?
    /// When an estimate was last adopted into this set.
    public var adoptedAt: Date?

    public init(icr: Double? = nil, isf: Double? = nil, target: Double? = nil, source: RatioSource = .user,
                estimateConfidence: Confidence? = nil, adoptedAt: Date? = nil) {
        self.icr = icr
        self.isf = isf
        self.target = target
        self.source = source
        self.estimateConfidence = estimateConfidence
        self.adoptedAt = adoptedAt
    }

    /// Copy with the ICR replaced by an estimate. Other fields are untouched; the set is labelled
    /// as estimated, and keeps the lower confidence if an estimated ISF is already present.
    public func adopting(icr value: Double, confidence: Confidence, at date: Date) -> RatioSet {
        var copy = self
        copy.icr = value
        copy.markEstimated(confidence: confidence, at: date)
        return copy
    }

    public func adopting(isf value: Double, confidence: Confidence, at date: Date) -> RatioSet {
        var copy = self
        copy.isf = value
        copy.markEstimated(confidence: confidence, at: date)
        return copy
    }

    private mutating func markEstimated(confidence: Confidence, at date: Date) {
        let previous = (source == .estimated) ? estimateConfidence : nil
        source = .estimated
        estimateConfidence = previous.map { min($0, confidence) } ?? confidence
        adoptedAt = date
    }

    public var isEmpty: Bool { icr == nil && isf == nil && target == nil }
}

public struct InsulinSettings: Hashable, Codable, Sendable {
    public var rapidProductID: String?
    public var longProductID: String?
    public var rapidPenID: String
    public var longPenID: String

    // User overrides: when set they win over the built-in values.
    public var incrementOverride: Double?
    public var maxDoseOverride: Double?
    public var diaHoursOverride: Double?

    /// Total daily dose, used only for the starting estimate.
    public var totalDailyDose: Double?
    public var useStartingEstimate: Bool

    /// Keyed by `MealType.rawValue` so the JSON stays a plain object.
    public var ratiosByMealType: [String: RatioSet]

    public var lowGlucoseThreshold: Double
    /// Largest single change the long-acting suggestion may propose.
    public var longActingAdjustLimit: Double

    public init(rapidProductID: String? = "novorapid-penfill", longProductID: String? = "tresiba-flextouch-u100",
                rapidPenID: String = InsulinCatalog.unknownPenID, longPenID: String = InsulinCatalog.unknownPenID,
                incrementOverride: Double? = nil, maxDoseOverride: Double? = nil, diaHoursOverride: Double? = nil,
                totalDailyDose: Double? = nil, useStartingEstimate: Bool = true,
                ratiosByMealType: [String: RatioSet] = [:], lowGlucoseThreshold: Double = 70,
                longActingAdjustLimit: Double = 2) {
        self.rapidProductID = rapidProductID
        self.longProductID = longProductID
        self.rapidPenID = rapidPenID
        self.longPenID = longPenID
        self.incrementOverride = incrementOverride
        self.maxDoseOverride = maxDoseOverride
        self.diaHoursOverride = diaHoursOverride
        self.totalDailyDose = totalDailyDose
        self.useStartingEstimate = useStartingEstimate
        self.ratiosByMealType = ratiosByMealType
        self.lowGlucoseThreshold = lowGlucoseThreshold
        self.longActingAdjustLimit = longActingAdjustLimit
    }

    public var rapidPen: PenSpec { InsulinCatalog.pen(id: rapidPenID) }

    /// Smallest rapid-acting dose step actually used.
    public var increment: Double { incrementOverride ?? rapidPen.increment }
    /// Largest single rapid-acting dose actually used.
    public var maxSingleDose: Double { maxDoseOverride ?? rapidPen.maxSingleDose }

    public var diaHours: Double {
        diaHoursOverride
            ?? InsulinCatalog.product(id: rapidProductID)?.defaultDIAHours
            ?? InsulinCatalog.defaultDIAHours
    }

    public func ratios(for mealType: MealType) -> RatioSet {
        ratiosByMealType[mealType.rawValue] ?? RatioSet()
    }

    public mutating func setRatios(_ ratios: RatioSet, for mealType: MealType) {
        if ratios.isEmpty {
            ratiosByMealType.removeValue(forKey: mealType.rawValue)
        } else {
            ratiosByMealType[mealType.rawValue] = ratios
        }
    }
}
