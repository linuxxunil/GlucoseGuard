import Foundation

// MARK: - Output types

public struct GroupStats: Hashable, Sendable, Identifiable {
    public var id: String { key }
    public let key: String
    public let label: String
    public let dayCount: Int
    public let meanGlucose: Double?
    public let timeInRange: Double?
    public let timeBelow: Double?
    public let cv: Double?
    public let insulinDayCount: Int
    public let totalInsulin: Double?
    public let basal: Double?
    public let bolus: Double?
    public let carbs: Double?
    /// Bolus units per 10 g carbohydrate (only for days that logged both).
    public let bolusPer10gCarbs: Double?
}

public struct Correlation: Hashable, Sendable {
    public let r: Double
    /// Least-squares slope (y units per x unit).
    public let slope: Double
    public let n: Int

    public var strength: String {
        switch abs(r) {
        case ..<0.2: return "幾乎無關"
        case ..<0.4: return "弱"
        case ..<0.6: return "中等"
        default: return "強"
        }
    }
}

public enum InsightKind: String, Sendable {
    case needsMore      // glucose higher without more insulin → need likely higher
    case needsLess      // more lows / lower glucose → need likely lower
    case alreadyAdjusted
    case similar
    case insufficientData
}

public struct Insight: Hashable, Sendable, Identifiable {
    public var id: String { groupKey }
    public let groupKey: String
    public let groupLabel: String
    public let kind: InsightKind
    public let message: String
    public let glucoseDelta: Double?
    public let insulinDeltaPercent: Double?
    public let dayCount: Int
}

public struct SimilarDaysReference: Hashable, Sendable {
    public enum Match: String, Sendable {
        case phaseAndTemperature, phaseOnly, temperatureOnly
    }
    public let match: Match
    public let phase: CyclePhase?
    public let band: TemperatureBand?
    public let matchingDays: Int
    /// Days with the best control (top third by TIR, penalising lows).
    public let bestDays: Int
    public let bestDaysTotalInsulin: Double?
    public let bestDaysBasal: Double?
    public let bestDaysBolus: Double?
    public let bestDaysBolusPer10g: Double?
    public let bestDaysTIR: Double?
    public let allDaysTotalInsulin: Double?
    public let allDaysMeanGlucose: Double?
    public let allDaysTIR: Double?
    public let overallTotalInsulin: Double?

    public var matchDescription: String {
        switch match {
        case .phaseAndTemperature:
            return "\(phase?.displayName ?? "") ＋ \(band?.shortName ?? "")"
        case .phaseOnly:
            return "\(phase?.displayName ?? "")（氣溫資料不足，僅比對週期）"
        case .temperatureOnly:
            return "\(band?.shortName ?? "")（週期資料不足，僅比對氣溫）"
        }
    }
}

public struct AnalysisReport: Sendable {
    public let days: [DailySummary]
    public let overall: GroupStats
    public let byPhase: [CyclePhase: GroupStats]
    public let byTemperature: [TemperatureBand: GroupStats]
    public let byCombination: [GroupStats]
    public let phaseInsights: [Insight]
    public let temperatureInsights: [Insight]
    public let temperatureVsGlucose: Correlation?
    public let temperatureVsInsulin: Correlation?
    public let gmi: Double?
}

// MARK: - Analyzer

public struct GlucoseAnalyzer: Sendable {
    public var targets: GlucoseTargets
    public var calendar: Calendar
    /// Groups with fewer days than this get no interpretation.
    public var minimumDaysForInsight = 5

    public init(targets: GlucoseTargets = .standard, calendar: Calendar = .current) {
        self.targets = targets
        self.calendar = calendar
    }

    // MARK: Daily summaries

    public func dailySummaries(
        readings: [GlucoseReading],
        doses: [InsulinDose],
        carbs: [CarbEntry],
        flow: [FlowRecord],
        weather: [DailyWeather]
    ) -> [DailySummary] {
        let cycles = CycleAnalyzer(flow: flow, calendar: calendar)
        let readingsByDay = Dictionary(grouping: readings, by: { calendar.startOfDay(for: $0.date) })
        let dosesByDay = Dictionary(grouping: doses, by: { calendar.startOfDay(for: $0.date) })
        let carbsByDay = Dictionary(grouping: carbs, by: { calendar.startOfDay(for: $0.date) })
        var weatherByDay: [Date: DailyWeather] = [:]
        for w in weather { weatherByDay[calendar.startOfDay(for: w.day)] = w }

        let allDays = Set(readingsByDay.keys).union(dosesByDay.keys)
        return allDays.sorted().map { day in
            let values = (readingsByDay[day] ?? []).map(\.mgdl)
            let dayDoses = dosesByDay[day] ?? []
            let sum: (InsulinKind) -> Double = { kind in
                dayDoses.filter { $0.kind == kind }.reduce(0) { $0 + $1.units }
            }
            let carbTotal = carbsByDay[day].map { $0.reduce(0) { $0 + $1.grams } }

            var mean: Double?, sd: Double?, tir: Double?, below: Double?, above: Double?
            if !values.isEmpty {
                let n = Double(values.count)
                let m = values.reduce(0, +) / n
                mean = m
                sd = values.count > 1
                    ? sqrt(values.reduce(0) { $0 + ($1 - m) * ($1 - m) } / (n - 1))
                    : nil
                below = Double(values.filter { $0 < targets.low }.count) / n * 100
                above = Double(values.filter { $0 > targets.high }.count) / n * 100
                tir = 100 - (below ?? 0) - (above ?? 0)
            }

            return DailySummary(
                day: day,
                readingCount: values.count,
                meanGlucose: mean,
                sdGlucose: sd,
                minGlucose: values.min(),
                maxGlucose: values.max(),
                timeInRange: tir,
                timeBelow: below,
                timeAbove: above,
                basalUnits: sum(.basal),
                bolusUnits: sum(.bolus),
                unknownUnits: sum(.unknown),
                hasInsulinData: !dayDoses.isEmpty,
                carbsGrams: carbTotal,
                cycle: cycles.info(for: day),
                temperatureC: weatherByDay[day]?.meanC
            )
        }
    }

    // MARK: Full report

    public func analyze(
        readings: [GlucoseReading],
        doses: [InsulinDose],
        carbs: [CarbEntry],
        flow: [FlowRecord],
        weather: [DailyWeather]
    ) -> AnalysisReport {
        analyze(days: dailySummaries(readings: readings, doses: doses, carbs: carbs, flow: flow, weather: weather),
                allReadings: readings)
    }

    public func analyze(days: [DailySummary], allReadings: [GlucoseReading]? = nil) -> AnalysisReport {
        let overall = stats(key: "all", label: "全部", days: days)

        var byPhase: [CyclePhase: GroupStats] = [:]
        for phase in CyclePhase.allCases {
            let d = days.filter { $0.phase == phase }
            if !d.isEmpty { byPhase[phase] = stats(key: phase.rawValue, label: phase.displayName, days: d) }
        }

        var byTemp: [TemperatureBand: GroupStats] = [:]
        for band in TemperatureBand.allCases {
            let d = days.filter { $0.temperatureBand == band }
            if !d.isEmpty { byTemp[band] = stats(key: band.rawValue, label: band.displayName, days: d) }
        }

        var combos: [GroupStats] = []
        for phase in CyclePhase.allCases {
            for band in TemperatureBand.allCases {
                let d = days.filter { $0.phase == phase && $0.temperatureBand == band }
                if !d.isEmpty {
                    combos.append(stats(key: "\(phase.rawValue)-\(band.rawValue)",
                                        label: "\(phase.displayName)・\(band.shortName)", days: d))
                }
            }
        }

        let phaseInsights = CyclePhase.allCases.compactMap { byPhase[$0] }.map { insight(for: $0, baseline: overall) }
        let tempInsights = TemperatureBand.allCases.compactMap { byTemp[$0] }.map { insight(for: $0, baseline: overall) }

        let tg = days.compactMap { d -> (Double, Double)? in
            guard let t = d.temperatureC, let g = d.meanGlucose else { return nil }
            return (t, g)
        }
        let ti = days.compactMap { d -> (Double, Double)? in
            guard let t = d.temperatureC, let i = d.totalInsulin else { return nil }
            return (t, i)
        }

        // GMI uses the mean of all readings (or of daily means when readings aren't passed).
        let meanForGMI: Double? = {
            if let r = allReadings, !r.isEmpty { return r.map(\.mgdl).reduce(0, +) / Double(r.count) }
            return overall.meanGlucose
        }()

        return AnalysisReport(
            days: days,
            overall: overall,
            byPhase: byPhase,
            byTemperature: byTemp,
            byCombination: combos,
            phaseInsights: phaseInsights,
            temperatureInsights: tempInsights,
            temperatureVsGlucose: Self.correlation(tg),
            temperatureVsInsulin: Self.correlation(ti),
            gmi: meanForGMI.map { 3.31 + 0.02392 * $0 }
        )
    }

    // MARK: Similar-day reference

    /// Looks back at days that resemble today's context and reports how much insulin
    /// was used on the days that went best. Descriptive only — not a dosing recommendation.
    public func similarDays(
        in days: [DailySummary],
        phase: CyclePhase?,
        band: TemperatureBand?,
        minimumDays: Int = 4
    ) -> SimilarDaysReference? {
        let usable = days.filter { $0.meanGlucose != nil && $0.hasInsulinData && $0.readingCount >= 1 }

        var candidates: [(SimilarDaysReference.Match, [DailySummary])] = []
        if let phase, let band {
            candidates.append((.phaseAndTemperature, usable.filter { $0.phase == phase && $0.temperatureBand == band }))
        }
        if let phase { candidates.append((.phaseOnly, usable.filter { $0.phase == phase })) }
        if let band { candidates.append((.temperatureOnly, usable.filter { $0.temperatureBand == band })) }

        guard let (match, matched) = candidates.first(where: { $0.1.count >= minimumDays }) else { return nil }

        let ranked = matched.sorted { ($0.controlScore ?? -.infinity) > ($1.controlScore ?? -.infinity) }
        let topCount = max(2, Int((Double(ranked.count) / 3).rounded(.up)))
        let best = Array(ranked.prefix(topCount))
        let bestStats = stats(key: "best", label: "best", days: best)
        let allStats = stats(key: "match", label: "match", days: matched)
        let overall = stats(key: "all", label: "all", days: usable)

        return SimilarDaysReference(
            match: match,
            phase: match == .temperatureOnly ? nil : phase,
            band: match == .phaseOnly ? nil : band,
            matchingDays: matched.count,
            bestDays: best.count,
            bestDaysTotalInsulin: bestStats.totalInsulin,
            bestDaysBasal: bestStats.basal,
            bestDaysBolus: bestStats.bolus,
            bestDaysBolusPer10g: bestStats.bolusPer10gCarbs,
            bestDaysTIR: bestStats.timeInRange,
            allDaysTotalInsulin: allStats.totalInsulin,
            allDaysMeanGlucose: allStats.meanGlucose,
            allDaysTIR: allStats.timeInRange,
            overallTotalInsulin: overall.totalInsulin
        )
    }

    // MARK: Helpers

    func stats(key: String, label: String, days: [DailySummary]) -> GroupStats {
        let glucoseDays = days.filter { $0.meanGlucose != nil }
        let insulinDays = days.filter(\.hasInsulinData)
        let carbDays = days.compactMap(\.carbsGrams)
        let ratioDays = days.filter { $0.hasInsulinData && ($0.carbsGrams ?? 0) >= 20 && $0.bolusUnits > 0 }

        return GroupStats(
            key: key,
            label: label,
            dayCount: days.count,
            meanGlucose: Self.mean(glucoseDays.compactMap(\.meanGlucose)),
            timeInRange: Self.mean(glucoseDays.compactMap(\.timeInRange)),
            timeBelow: Self.mean(glucoseDays.compactMap(\.timeBelow)),
            cv: Self.mean(glucoseDays.compactMap(\.cv)),
            insulinDayCount: insulinDays.count,
            totalInsulin: Self.mean(insulinDays.compactMap(\.totalInsulin)),
            basal: Self.mean(insulinDays.map(\.basalUnits)),
            bolus: Self.mean(insulinDays.map(\.bolusUnits)),
            carbs: Self.mean(carbDays),
            bolusPer10gCarbs: Self.mean(ratioDays.map { $0.bolusUnits / ($0.carbsGrams ?? 1) * 10 })
        )
    }

    func insight(for group: GroupStats, baseline: GroupStats) -> Insight {
        let gDelta: Double? = {
            guard let g = group.meanGlucose, let b = baseline.meanGlucose else { return nil }
            return g - b
        }()
        let iDelta: Double? = {
            guard let g = group.totalInsulin, let b = baseline.totalInsulin, b > 0,
                  group.insulinDayCount >= 3 else { return nil }
            return (g - b) / b * 100
        }()
        let lowDelta: Double? = {
            guard let g = group.timeBelow, let b = baseline.timeBelow else { return nil }
            return g - b
        }()

        func make(_ kind: InsightKind, _ msg: String) -> Insight {
            Insight(groupKey: group.key, groupLabel: group.label, kind: kind, message: msg,
                    glucoseDelta: gDelta, insulinDeltaPercent: iDelta, dayCount: group.dayCount)
        }

        guard group.dayCount >= minimumDaysForInsight, let gd = gDelta else {
            return make(.insufficientData, "資料天數不足（\(group.dayCount) 天），再累積一些資料後會更準確。")
        }
        let id = iDelta ?? 0
        let ld = lowDelta ?? 0
        let insulinText = iDelta.map { String(format: "胰島素總量 %+.0f%%", $0) } ?? "無胰島素紀錄可比較"

        if ld >= 2 || (gd <= -15 && id >= -5) {
            return make(.needsLess, String(format: "低血糖比例較平時高 %.1f 個百分點、平均血糖 %+.0f mg/dL（%@）。此情境下胰島素需求可能較低（敏感度上升），可與醫療團隊討論是否需要減量。", ld, gd, insulinText))
        }
        if gd >= 15 && id < 10 {
            return make(.needsMore, String(format: "平均血糖比平時高 %.0f mg/dL，但用量沒有相應增加（%@）。此情境下胰島素需求可能較高（阻抗上升），可與醫療團隊討論是否需要調整。", gd, insulinText))
        }
        if id >= 10 && gd < 15 {
            return make(.alreadyAdjusted, String(format: "你在此情境用了較多胰島素（%+.0f%%），血糖控制與平時相近（%+.0f mg/dL），代表這段期間的需求確實較高。", id, gd))
        }
        if id <= -10 && gd > -15 && gd < 15 && ld < 2 {
            return make(.alreadyAdjusted, String(format: "你在此情境用了較少胰島素（%+.0f%%），血糖控制仍與平時相近（%+.0f mg/dL），代表這段期間的需求較低。", id, gd))
        }
        return make(.similar, String(format: "血糖（%+.0f mg/dL）與用量（%@）都和平時相近。", gd, insulinText))
    }

    static func mean(_ xs: [Double]) -> Double? {
        xs.isEmpty ? nil : xs.reduce(0, +) / Double(xs.count)
    }

    static func correlation(_ pairs: [(Double, Double)]) -> Correlation? {
        guard pairs.count >= 5 else { return nil }
        let n = Double(pairs.count)
        let mx = pairs.map(\.0).reduce(0, +) / n
        let my = pairs.map(\.1).reduce(0, +) / n
        var sxy = 0.0, sxx = 0.0, syy = 0.0
        for (x, y) in pairs {
            sxy += (x - mx) * (y - my)
            sxx += (x - mx) * (x - mx)
            syy += (y - my) * (y - my)
        }
        guard sxx > 0, syy > 0 else { return nil }
        return Correlation(r: sxy / sqrt(sxx * syy), slope: sxy / sxx, n: pairs.count)
    }
}
