import SwiftUI
import UIKit
import Charts
import GlucoseCore

/// One meal: card, post-meal curve, editing and data quality.
struct MealDetailView: View {
    let model: MealModel
    let mealID: UUID

    @Environment(\.dismiss) private var dismiss
    @State private var loaded = false
    @State private var carbsText = ""
    @State private var unitsText = ""
    @State private var note = ""
    @State private var mealType: MealType = .other
    @State private var flags: Set<MealFlag> = []
    @State private var errorMessage: String?
    @State private var showDelete = false

    var body: some View {
        Group {
            if let meal = model.meal(id: mealID) {
                content(meal)
            } else {
                ContentUnavailableView("找不到這一餐", systemImage: "questionmark.folder")
            }
        }
        .navigationTitle("這一餐")
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder
    private func content(_ meal: MealRecord) -> some View {
        let unit = model.probe.unit
        let quality = model.quality(of: meal)
        let curve = model.curve(for: meal)
        List {
            Section {
                MealCardView(meal: meal, photo: meal.photoFile.flatMap { model.photos.load($0) }, unit: unit)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
            }
            if curve.count > 2 {
                Section("餐前後的血糖") {
                    Chart {
                        ForEach(curve, id: \.date) { reading in
                            LineMark(x: .value("時間", reading.date),
                                     y: .value("血糖", unit.value(fromMgdl: reading.mgdl)))
                        }
                        RuleMark(x: .value("用餐", meal.time))
                            .lineStyle(StrokeStyle(lineWidth: 1, dash: [4]))
                            .annotation(position: .top) { Text("用餐").font(.caption2) }
                    }
                    .frame(height: 180)
                }
            }
            Section("當天情境") {
                LabeledContent("週期階段", value: phaseText(meal))
                LabeledContent("當天平均氣溫", value: meal.temperatureC.map { String(format: "%.1f°C", $0) } ?? "未取得")
                Text("只是背景資料，不影響劑量建議。").font(.footnote).foregroundStyle(.secondary)
            }
            Section("修改") {
                Picker("餐別", selection: $mealType) {
                    ForEach(MealType.allCases, id: \.self) { Text($0.displayName).tag($0) }
                }
                HStack {
                    Text("碳水（g）")
                    Spacer()
                    TextField("未記", text: $carbsText).keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                }
                HStack {
                    Text("施打（單位）")
                    Spacer()
                    TextField("0", text: $unitsText).keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                }
                TextField("備註", text: $note)
                ForEach(MealFlag.allCases, id: \.self) { flag in
                    Toggle("這餐前後有\(flag.displayName)", isOn: Binding(
                        get: { flags.contains(flag) },
                        set: { isOn in
                            if isOn { flags.insert(flag) } else { flags.remove(flag) }
                        }))
                }
                if let errorMessage {
                    Text(errorMessage).foregroundStyle(.red)
                }
                Button("儲存修改") { save(meal) }
            }
            Section("資料狀態") {
                if quality.usable {
                    Text("這一餐可用於累積資料。")
                } else {
                    ForEach(quality.reasons, id: \.self) { Text($0.message) }
                }
                Text("補上缺少的碳水或標記，狀態會跟著更新。").font(.footnote).foregroundStyle(.secondary)
            }
            Section {
                Button("刪除這一餐", role: .destructive) { showDelete = true }
            }
            Section { Text(MedicalNote.text).font(.footnote).foregroundStyle(.secondary) }
        }
        .onAppear { load(meal) }
        .confirmationDialog("刪除這一餐？", isPresented: $showDelete, titleVisibility: .visible) {
            Button("刪除", role: .destructive) {
                model.deleteMeal(id: meal.id)
                dismiss()
            }
        }
    }

    /// "黃體期（預估）" when the phase was predicted; "未知" when there is no cycle data.
    private func phaseText(_ meal: MealRecord) -> String {
        guard let raw = meal.cyclePhase else { return "未知" }
        let name = CyclePhase(rawValue: raw)?.displayName ?? raw
        return meal.cyclePhaseIsEstimate == true ? "\(name)（預估）" : name
    }

    private func load(_ meal: MealRecord) {
        guard !loaded else { return }
        loaded = true
        carbsText = meal.carbs.map(formatUnits) ?? ""
        unitsText = formatUnits(meal.units)
        note = meal.note
        mealType = meal.mealType
        flags = meal.flags
    }

    private func save(_ meal: MealRecord) {
        errorMessage = nil
        guard let units = parseNumber(unitsText) else {
            errorMessage = MealRecordError.missingUnits.message
            return
        }
        if let blocking = DoseValidator(settings: model.settings).issues(for: units).first(where: { $0.isBlocking }) {
            errorMessage = blocking.message
            return
        }
        var updated = meal
        if carbsText.trimmingCharacters(in: .whitespaces).isEmpty {
            updated.carbs = nil
        } else {
            guard let carbs = parseNumber(carbsText), carbs >= 0, carbs <= 500 else {
                errorMessage = "碳水請輸入 0 到 500 之間的數字。"
                return
            }
            updated.carbs = carbs
        }
        updated.units = units
        updated.note = note
        updated.mealType = mealType
        updated.flags = flags
        model.updateMeal(updated)
    }
}
