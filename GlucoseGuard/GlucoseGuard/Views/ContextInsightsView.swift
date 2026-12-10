import SwiftUI
import GlucoseCore

/// Describes how the dose per 10 g of carbs and the fasting glucose differ by cycle phase and
/// temperature. Purely descriptive: every group looks the same, no colors or wording of judgment,
/// and nothing here affects any dose suggestion.
struct ContextInsightsView: View {
    let model: MealModel

    private let minSamples = ContextInsights.defaultMinSamples

    var body: some View {
        let result = model.contextInsights()
        List {
            Section {
                Text("這只是你的資料的描述，不代表因果。數字的差異可能有很多原因，請和醫療團隊一起討論。")
                    .font(.footnote)
                Text("只計入可用於累積資料的餐。每組至少要有 \(minSamples) 筆才會顯示數值。")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            if result.meals.isEmpty {
                Section {
                    Text("還沒有帶有週期階段或氣溫的可用餐點。記錄幾餐後這裡就會出現比較。")
                        .foregroundStyle(.secondary)
                }
            }
            ForEach(result.meals, id: \.mealType) { insights in
                Section("\(insights.mealType.displayName)：每 10 g 碳水的施打單位（中位數）") {
                    if !insights.byPhase.isEmpty {
                        Text("依週期階段").font(.subheadline).foregroundStyle(.secondary)
                        ForEach(insights.byPhase, id: \.key) { group in
                            row(group.key.displayName, group, unit: "單位 / 10 g", digits: 2)
                        }
                    }
                    if !insights.byTemperature.isEmpty {
                        Text("依當天平均氣溫").font(.subheadline).foregroundStyle(.secondary)
                        ForEach(insights.byTemperature, id: \.key) { group in
                            row(group.key.displayName, group, unit: "單位 / 10 g", digits: 2)
                        }
                    }
                }
            }
            if !result.fastingByPhase.isEmpty {
                Section("空腹血糖平均（依週期階段）") {
                    ForEach(result.fastingByPhase, id: \.key) { group in
                        fastingRow(group)
                    }
                }
            }
            Section { Text(MedicalNote.text).font(.footnote).foregroundStyle(.secondary) }
        }
        .navigationTitle("情境比較")
    }

    private func row<K: Hashable & Sendable>(_ title: String, _ group: InsightGroup<K>, unit: String, digits: Int) -> some View {
        HStack {
            Text(title)
            Spacer()
            if let value = group.value {
                Text("\(String(format: "%.\(digits)f", value)) \(unit)（\(group.count) 餐）")
                    .foregroundStyle(.secondary)
            } else {
                Text("資料還不夠（\(group.count) / \(minSamples)）").foregroundStyle(.secondary)
            }
        }
    }

    private func fastingRow(_ group: InsightGroup<CyclePhase>) -> some View {
        let unit = model.probe.unit
        return HStack {
            Text(group.key.displayName)
            Spacer()
            if let value = group.value {
                Text("\(unit.format(value)) \(unit.label)（\(group.count) 天）").foregroundStyle(.secondary)
            } else {
                Text("資料還不夠（\(group.count) / \(minSamples)）").foregroundStyle(.secondary)
            }
        }
    }
}
