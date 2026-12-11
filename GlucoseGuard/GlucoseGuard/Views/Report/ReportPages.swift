import SwiftUI
import Charts
import GlucoseCore

/// A4 portrait in points.
enum ReportPageSize {
    static let width: CGFloat = 595
    static let height: CGFloat = 842
    static let longActingRowsPerPage = 31
}

/// The pages of the report, in order. Built once so every page knows the total page count.
enum ReportPageKind: Hashable {
    case cover
    case cgm
    case meals
    case ratios
    case longActing(rows: Range<Int>)
    case cycle
    case thresholds

    static func pages(for report: DoctorReport) -> [ReportPageKind] {
        var pages: [ReportPageKind] = [.cover, .cgm, .meals, .ratios]
        let count = report.longActing.days.count
        var start = 0
        while start < count {
            let end = min(count, start + ReportPageSize.longActingRowsPerPage)
            pages.append(.longActing(rows: start..<end))
            start = end
        }
        if report.cycle != nil { pages.append(.cycle) }
        pages.append(.thresholds)
        return pages
    }
}

/// Builds every page view for rendering and preview.
struct ReportDocument {
    let report: DoctorReport
    let unit: GlucoseUnit
    let name: String

    var pageViews: [AnyView] {
        let kinds = ReportPageKind.pages(for: report)
        return kinds.enumerated().map { index, kind in
            AnyView(ReportPage(number: index + 1, total: kinds.count) { content(kind) })
        }
    }

    @ViewBuilder
    private func content(_ kind: ReportPageKind) -> some View {
        switch kind {
        case .cover: CoverPage(report: report, unit: unit, name: name)
        case .cgm: CGMPage(report: report, unit: unit)
        case .meals: MealsPage(report: report, unit: unit)
        case .ratios: RatiosPage(report: report, unit: unit)
        case .longActing(let rows): LongActingPage(report: report, unit: unit, rows: rows)
        case .cycle: CyclePage(report: report, unit: unit)
        case .thresholds: ThresholdsPage(report: report)
        }
    }
}

// MARK: - Page frame

struct ReportPage<Content: View>: View {
    let number: Int
    let total: Int
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            content
            Spacer(minLength: 0)
            Divider()
            HStack {
                Text(MedicalNote.text)
                Spacer()
                Text("第 \(number) / \(total) 頁")
            }
            .font(.system(size: 8))
            .foregroundStyle(.secondary)
        }
        .padding(36)
        .frame(width: ReportPageSize.width, height: ReportPageSize.height, alignment: .topLeading)
        .background(Color.white)
        .foregroundStyle(.black)
        .environment(\.colorScheme, .light)
    }
}

// MARK: - Shared pieces

private struct SectionTitle: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).font(.system(size: 15, weight: .bold)).padding(.top, 4)
    }
}

private struct KeyValueRow: View {
    let key: String
    let value: String
    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(key).frame(width: 190, alignment: .leading)
            Text(value)
            Spacer(minLength: 0)
        }
        .font(.system(size: 10))
    }
}

/// A simple fixed-column table: the first column is wider.
private struct ReportTable: View {
    let headers: [String]
    let rows: [[String]]
    var firstWidth: CGFloat = 90

    var body: some View {
        VStack(spacing: 0) {
            row(headers, bold: true)
            Divider()
            ForEach(Array(rows.enumerated()), id: \.offset) { _, cells in
                row(cells, bold: false)
                Divider().opacity(0.4)
            }
        }
    }

    private func row(_ cells: [String], bold: Bool) -> some View {
        HStack(alignment: .top, spacing: 4) {
            ForEach(Array(cells.enumerated()), id: \.offset) { index, cell in
                Text(cell)
                    .font(.system(size: 9, weight: bold ? .semibold : .regular))
                    .frame(width: index == 0 ? firstWidth : nil, alignment: .leading)
                    .frame(maxWidth: index == 0 ? nil : .infinity, alignment: .leading)
            }
        }
        .padding(.vertical, 3)
    }
}

private func percent(_ v: Double?) -> String {
    guard let v else { return "—" }
    return String(format: "%.1f%%", v * 100)
}

private func number(_ v: Double?, digits: Int = 1) -> String {
    guard let v else { return "—" }
    return v == v.rounded() ? String(format: "%.0f", v) : String(format: "%.\(digits)f", v)
}

private func dateText(_ d: Date) -> String { d.formatted(.dateTime.year().month().day()) }

private func sourceText(_ ratios: RatioSet) -> String {
    switch ratios.source {
    case .doctor: return "醫師確認"
    case .user: return "自行設定"
    case .estimated:
        var text = "資料推算（未經醫師確認）"
        if let date = ratios.adoptedAt { text += "，\(dateText(date)) 採用" }
        return text
    }
}

// MARK: - Cover

private struct CoverPage: View {
    let report: DoctorReport
    let unit: GlucoseUnit
    let name: String

    var body: some View {
        let s = report.settings
        VStack(alignment: .leading, spacing: 8) {
            Text("糖心・血糖與胰島素報告").font(.system(size: 22, weight: .bold))
            if !name.trimmingCharacters(in: .whitespaces).isEmpty {
                Text(name).font(.system(size: 14))
            }
            KeyValueRow(key: "期間", value: "\(dateText(report.start)) – \(dateText(report.end.addingTimeInterval(-1)))（\(report.days) 天）")
            KeyValueRow(key: "產生日期", value: report.generatedAt.formatted(date: .abbreviated, time: .shortened))
            KeyValueRow(key: "CGM 資料完整度", value: percent(report.cgm.coverage))
            if !report.cgm.hasEnoughData {
                Text("資料不足，指標僅供參考（建議期間內至少 70% 的時間有讀數）。")
                    .font(.system(size: 10, weight: .semibold))
            }
            Text("本報告的數字由 App 依使用者自己的紀錄計算，未經醫師確認。劑量建議與比例估計請由醫療團隊判斷。")
                .font(.system(size: 10))

            SectionTitle("目前設定")
            KeyValueRow(key: "速效胰島素", value: s.rapidProduct ?? "未設定")
            KeyValueRow(key: "長效胰島素", value: s.longProduct ?? "未設定")
            KeyValueRow(key: "速效筆／刻度／單次上限",
                        value: "\(s.rapidPen)／\(number(s.increment)) 單位／\(number(s.maxSingleDose)) 單位")
            KeyValueRow(key: "低血糖門檻", value: "\(unit.format(s.lowThreshold)) \(unit.label)")
            KeyValueRow(key: "目標範圍", value: "\(unit.format(s.targetLow))–\(unit.format(s.targetHigh)) \(unit.label)")

            SectionTitle("各餐比例")
            ReportTable(headers: ["餐別", "ICR（g/單位）", "ISF（\(unit.label)/單位）", "目標血糖", "來源"],
                        rows: [MealType.breakfast, .lunch, .dinner].map { type in
                            let r = s.ratios[type] ?? RatioSet()
                            return [type.displayName,
                                    r.icr.map { number($0) } ?? "未設定",
                                    r.isf.map { unit.format($0) } ?? "未設定",
                                    r.target.map { unit.format($0) } ?? "未設定",
                                    r.isEmpty ? "—" : sourceText(r)]
                        })
        }
    }
}

// MARK: - CGM

private struct CGMPage: View {
    let report: DoctorReport
    let unit: GlucoseUnit

    var body: some View {
        let m = report.cgm
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle("血糖概況（CGM 指標）")
            if !m.hasEnoughData {
                Text("資料不足，指標僅供參考。").font(.system(size: 10, weight: .semibold))
            }
            KeyValueRow(key: "讀數筆數／資料完整度", value: "\(m.readingCount) 筆／\(percent(m.coverage))")
            KeyValueRow(key: "平均血糖", value: m.meanMgdl.map { "\(unit.format($0)) \(unit.label)" } ?? "—")
            KeyValueRow(key: "GMI", value: m.gmi.map { String(format: "%.1f%%", $0) } ?? "—")
            KeyValueRow(key: "變異係數（CV）", value: percent(m.cv))
            KeyValueRow(key: "範圍內 \(unit.format(70))–\(unit.format(180))", value: percent(m.inRange))
            KeyValueRow(key: "低於 \(unit.format(70))（含低於 \(unit.format(54))）", value: percent(m.below70))
            KeyValueRow(key: "低於 \(unit.format(54))", value: percent(m.below54))
            KeyValueRow(key: "高於 \(unit.format(180))（含高於 \(unit.format(250))）", value: percent(m.above180))
            KeyValueRow(key: "高於 \(unit.format(250))", value: percent(m.above250))
            Text("時間比例以讀數筆數計算（CGM 每 3 分鐘一筆）。GMI ＝ 3.31 ＋ 0.02392 × 平均血糖（mg/dL）。")
                .font(.system(size: 8)).foregroundStyle(.secondary)

            SectionTitle("每日血糖分布（依時段）")
            ProfileChart(profile: report.profile, unit: unit, low: report.settings.targetLow,
                         high: report.settings.targetHigh)
                .frame(height: 300)
            Text("深色線為中位數，深色帶為 25–75 百分位，淺色帶為 5–95 百分位；綠色區為目標範圍。某時段讀數少於 \(DailyProfile.minReadingsPerHour) 筆時留空。")
                .font(.system(size: 8)).foregroundStyle(.secondary)
        }
    }
}

private struct ProfileChart: View {
    let profile: [HourlyPercentiles?]
    let unit: GlucoseUnit
    let low: Double
    let high: Double

    var body: some View {
        let points = profile.compactMap { $0 }
        Chart {
            RectangleMark(xStart: .value("起", 0), xEnd: .value("迄", 24),
                          yStart: .value("低", unit.value(fromMgdl: low)),
                          yEnd: .value("高", unit.value(fromMgdl: high)))
                .foregroundStyle(Color.green.opacity(0.12))
            ForEach(points, id: \.hour) { p in
                RectangleMark(xStart: .value("時", Double(p.hour) + 0.1), xEnd: .value("時", Double(p.hour) + 0.9),
                              yStart: .value("5", unit.value(fromMgdl: p.p5)),
                              yEnd: .value("95", unit.value(fromMgdl: p.p95)))
                    .foregroundStyle(Color.blue.opacity(0.18))
                RectangleMark(xStart: .value("時", Double(p.hour) + 0.1), xEnd: .value("時", Double(p.hour) + 0.9),
                              yStart: .value("25", unit.value(fromMgdl: p.p25)),
                              yEnd: .value("75", unit.value(fromMgdl: p.p75)))
                    .foregroundStyle(Color.blue.opacity(0.45))
                RectangleMark(xStart: .value("時", Double(p.hour) + 0.1), xEnd: .value("時", Double(p.hour) + 0.9),
                              y: .value("中位數", unit.value(fromMgdl: p.p50)), height: .fixed(2))
                    .foregroundStyle(Color.blue)
            }
        }
        .chartXScale(domain: 0...24)
        .chartXAxis {
            AxisMarks(values: [0, 3, 6, 9, 12, 15, 18, 21, 24]) { value in
                AxisGridLine()
                AxisValueLabel { Text("\(value.as(Int.self) ?? 0)") }
            }
        }
        .chartYAxisLabel(unit.label)
    }
}

// MARK: - Meals

private struct MealsPage: View {
    let report: DoctorReport
    let unit: GlucoseUnit

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle("餐前胰島素")
            ReportTable(headers: ["餐別", "餐數", "碳水中位數", "施打中位數", "每 10 g 單位", "照建議／多／少", "偏離中位數", "餐後在目標內", "餐後低血糖"],
                        rows: report.meals.filter { $0.count > 0 }.map(row),
                        firstWidth: 40)
            if report.meals.allSatisfy({ $0.count == 0 }) {
                Text("期間內沒有餐紀錄。").font(.system(size: 10))
            }
            Text("「照建議」為實際與建議相差小於半個刻度。偏離中位數只計算沒有照建議的餐（正數表示多打）。餐後在目標內＝餐後 4 小時內最低與最高都在目標範圍；餐後低血糖＝4 小時內低於 \(unit.format(report.settings.lowThreshold)) \(unit.label)。少於 \(ReportMealRow.minMeals) 餐的餐別只顯示餐數。")
                .font(.system(size: 8)).foregroundStyle(.secondary)
        }
    }

    private func row(_ r: ReportMealRow) -> [String] {
        guard r.hasEnoughData else {
            return [r.mealType.displayName, "\(r.count)", "資料不足", "", "", "", "", "", ""]
        }
        return [r.mealType.displayName, "\(r.count)",
                r.carbsMedian.map { "\(number($0)) g" } ?? "—",
                number(r.unitsMedian),
                number(r.unitsPer10gMedian, digits: 2),
                "\(r.asSuggested)／\(r.aboveSuggested)／\(r.belowSuggested)",
                r.deviationMedian.map { String(format: "%+.1f", $0) } ?? "—",
                r.outcomeCount == 0 ? "—" : "\(percent(r.inTargetShare))（\(r.outcomeCount)）",
                "\(r.lowsAfter)"]
    }
}

// MARK: - Ratios

private struct RatiosPage: View {
    let report: DoctorReport
    let unit: GlucoseUnit

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle("比例估計對照")
            Text("估計值由使用者全部紀錄中結果在目標內的餐回推（中位數），不限於本報告期間。").font(.system(size: 9))
            ReportTable(headers: ["餐別", "目前 ICR", "回推 ICR", "樣本", "信心", "四分位範圍"],
                        rows: report.ratios.map { r in
                            let e = r.estimate
                            return [r.mealType.displayName,
                                    r.current.icr.map { number($0) } ?? "未設定",
                                    estimateText(e) { number($0) },
                                    e.map { "\($0.sampleCount) / \($0.needed)" } ?? "—",
                                    e?.confidence?.displayName ?? "—",
                                    range(e) { number($0) }]
                        })
            let isf = report.isfEstimate
            let currentISF = Set(report.ratios.compactMap(\.current.isf)).sorted().map { unit.format($0) }
            ReportTable(headers: ["", "目前 ISF", "回推 ISF", "樣本", "信心", "四分位範圍"],
                        rows: [["校正（\(unit.label)/單位）",
                                currentISF.isEmpty ? "未設定" : currentISF.joined(separator: "、"),
                                estimateText(isf) { unit.format($0) },
                                "\(isf.sampleCount) / \(isf.needed)",
                                isf.confidence?.displayName ?? "—",
                                range(isf) { unit.format($0) }]],
                        firstWidth: 90)
        }
    }

    private func estimateText(_ e: RatioEstimate?, _ format: (Double) -> String) -> String {
        guard let e else { return "—" }
        guard let v = e.value else { return "資料不足" }
        return format(v)
    }

    private func range(_ e: RatioEstimate?, _ format: (Double) -> String) -> String {
        guard let q1 = e?.q1, let q3 = e?.q3 else { return "—" }
        return "\(format(q1))–\(format(q3))"
    }
}

// MARK: - Long-acting

private struct LongActingPage: View {
    let report: DoctorReport
    let unit: GlucoseUnit
    let rows: Range<Int>

    var body: some View {
        let la = report.longActing
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle(rows.lowerBound == 0 ? "長效胰島素" : "長效胰島素（續）")
            if rows.lowerBound == 0 {
                Text("有建議的日子：照建議 \(la.asSuggested) 天、高於建議 \(la.aboveSuggested) 天、低於建議 \(la.belowSuggested) 天。")
                    .font(.system(size: 10))
            }
            ReportTable(headers: ["日期", "劑量", "App 建議", "空腹平均（\(unit.label)）", "週期計畫"],
                        rows: la.days[rows].map { d in
                            [d.day.formatted(.dateTime.month().day().weekday(.abbreviated)),
                             d.units.map { number($0) } ?? "—",
                             d.suggested.map { number($0) } ?? "—",
                             d.fastingMean.map { unit.format($0) } ?? "—",
                             d.planState.map(planText) ?? ""]
                        },
                        firstWidth: 80)
        }
    }

    private func planText(_ state: CyclePlanState) -> String {
        switch state {
        case .notActive: return ""
        case .needsBaseline: return "缺基準劑量"
        case .increase(let day): return "加量第 \(day) 天"
        case .backToBaseline: return "回到基準"
        case .periodStarted: return "月經開始，回到基準"
        case .cancelled(.overnightLow): return "取消：夜間低血糖"
        case .cancelled(.fastingLow): return "取消：空腹偏低"
        case .cancelled(.illness): return "取消：生病"
        }
    }
}

// MARK: - Cycle

private struct CyclePage: View {
    let report: DoctorReport
    let unit: GlucoseUnit

    var body: some View {
        if let c = report.cycle {
            VStack(alignment: .leading, spacing: 8) {
                SectionTitle("月經週期")
                KeyValueRow(key: "推估週期長度", value: "\(c.averageCycleLength) 天")
                KeyValueRow(key: "完整週期數", value: "\(c.completedCycles) 個")
                KeyValueRow(key: "規律性", value: regularityText(c.regularity))
                KeyValueRow(key: "開關", value: "餐前係數：\(c.mealFactorEnabled ? "開啟" : "關閉")；長效週期計畫：\(c.longActingPlanEnabled ? "開啟" : "關閉")")
                Text("以下比較使用全部紀錄（不限於本報告期間），分期由日期計算。").font(.system(size: 9))

                ForEach(c.meals, id: \.mealType) { m in
                    Text("\(m.mealType.displayName)：每 10 g 碳水施打量中位數").font(.system(size: 10, weight: .semibold))
                    ReportTable(headers: ["分期", "數值", "筆數"],
                                rows: m.byDosingPhase.map { g in
                                    [g.key.displayName, g.value.map { String(format: "%.2f", $0) } ?? "資料不足", "\(g.count)"]
                                })
                }
                if !c.fasting.isEmpty {
                    Text("空腹血糖平均").font(.system(size: 10, weight: .semibold))
                    ReportTable(headers: ["分期", "數值（\(unit.label)）", "天數"],
                                rows: c.fasting.map { g in
                                    [g.key.displayName, g.value.map { unit.format($0) } ?? "資料不足", "\(g.count)"]
                                })
                }

                Text("週期餐前係數（相對濾泡期）").font(.system(size: 10, weight: .semibold))
                if c.factors.remainingCycles > 0 {
                    Text("還需要 \(c.factors.remainingCycles) 個完整週期才會估計。").font(.system(size: 9))
                }
                ReportTable(headers: ["分期", "係數", "樣本"],
                            rows: [DosingPhase.ovulatory, .earlyLuteal, .lateLuteal].map { phase in
                                let f = c.factors.phases[phase]
                                return [phase.displayName, f?.factor.map { String(format: "×%.2f", $0) } ?? "資料不足",
                                        "\(f?.sampleCount ?? 0)"]
                            })

                Text("長效週期計畫：\(planStatusText(c.planStatus))").font(.system(size: 10, weight: .semibold))
                if let evidence = evidence(c.planStatus) {
                    Text("最近週期（舊到新）黃體晚期減濾泡期空腹差："
                         + evidence.differences.map { $0.map { unit.format($0) } ?? "資料不足" }.joined(separator: "、")
                         + " \(unit.label)")
                        .font(.system(size: 9))
                }
            }
        }
    }

    private func regularityText(_ r: CycleRegularity) -> String {
        switch r {
        case .unknown: return "週期少於 3 個，無法判斷"
        case .regular: return "規律"
        case .irregular(let spread): return "不規律（相差 \(spread) 天）"
        }
    }

    private func evidence(_ s: CyclePlanStatus) -> CyclePlanEvidence? {
        switch s {
        case .insufficientCycles: return nil
        case .noConsistentDifference(let e), .reminderOnly(let e, _), .available(let e): return e
        }
    }

    private func planStatusText(_ s: CyclePlanStatus) -> String {
        switch s {
        case .insufficientCycles(let have, let need): return "週期不足（\(have) / \(need)）"
        case .noConsistentDifference: return "沒有一致的空腹差異"
        case .reminderOnly(_, .irregular): return "有差異但週期不規律，只提醒"
        case .reminderOnly(_, .overnightLow): return "有差異但曾有夜間低血糖，只提醒"
        case .available: return "符合條件"
        }
    }
}

// MARK: - Thresholds

private struct ThresholdsPage: View {
    let report: DoctorReport

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle("請醫療團隊確認的門檻")
            Text("以下是 App 目前採用的數值。若醫療團隊建議不同的值，請填在右欄。").font(.system(size: 10))
            VStack(spacing: 0) {
                row("項目", "App 目前的值", "醫師建議", bold: true)
                Divider()
                ForEach(report.thresholds, id: \.name) { t in
                    row(t.name, t.value, "", bold: false)
                    Divider()
                }
            }
        }
    }

    private func row(_ a: String, _ b: String, _ c: String, bold: Bool) -> some View {
        HStack(spacing: 6) {
            Text(a).frame(width: 220, alignment: .leading)
            Text(b).frame(width: 150, alignment: .leading)
            Text(c).frame(maxWidth: .infinity, alignment: .leading)
        }
        .font(.system(size: 10, weight: bold ? .semibold : .regular))
        .padding(.vertical, 7)
    }
}
