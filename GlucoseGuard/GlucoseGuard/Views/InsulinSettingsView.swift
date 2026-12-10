import SwiftUI
import GlucoseCore

/// A number field that may be left empty (nil). Shows `placeholder` when empty.
struct OptionalNumberField: View {
    let title: String
    @Binding var value: Double?
    var placeholder: String = ""

    @State private var text = ""
    @State private var loaded = false

    var body: some View {
        HStack {
            Text(title)
            Spacer()
            TextField(placeholder, text: $text)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: 120)
        }
        .onAppear {
            guard !loaded else { return }
            loaded = true
            text = value.map(formatUnits) ?? ""
        }
        .onChange(of: text) { _, newText in
            value = parseNumber(newText)
        }
    }
}

/// Insulin products, pens, dose limits and optional ratios. Everything here can be changed or left empty.
struct InsulinSettingsView: View {
    @Bindable var model: MealModel

    private var rapidProducts: [InsulinProduct] { InsulinCatalog.products.filter { $0.kind == .rapid } }
    private var longProducts: [InsulinProduct] { InsulinCatalog.products.filter { $0.kind == .longActing } }

    var body: some View {
        Form {
            rapidSection
            longSection
            estimateSection
            ratiosSection
            safetySection
            Section {
                Text("內建的筆型與產品數值只是預設，請以說明書與醫療團隊的指示為準。")
                Text(MedicalNote.text)
            }
            .font(.footnote)
            .foregroundStyle(.secondary)
        }
        .navigationTitle("胰島素設定")
        .navigationBarTitleDisplayMode(.inline)
    }

    // MARK: - Sections

    private var rapidSection: some View {
        Section {
            Picker("產品", selection: $model.settings.rapidProductID) {
                Text("未選擇").tag(String?.none)
                ForEach(rapidProducts) { Text($0.name).tag(Optional($0.id)) }
            }
            Picker("筆型", selection: $model.settings.rapidPenID) {
                ForEach(InsulinCatalog.pens) { pen in
                    Text(pen.brand.isEmpty ? pen.name : "\(pen.brand) \(pen.name)").tag(pen.id)
                }
            }
            let pen = model.settings.rapidPen
            Text("這支筆：最小刻度 \(formatUnits(pen.increment)) 單位，單次上限 \(formatUnits(pen.maxSingleDose)) 單位"
                 + (pen.verifiedOn.map { "（\($0) 查證）" } ?? ""))
                .font(.footnote)
                .foregroundStyle(.secondary)
            OptionalNumberField(title: "最小刻度（單位）", value: $model.settings.incrementOverride,
                                placeholder: formatUnits(pen.increment))
            OptionalNumberField(title: "單次上限（單位）", value: $model.settings.maxDoseOverride,
                                placeholder: formatUnits(pen.maxSingleDose))
            let rapidProduct = InsulinCatalog.product(id: model.settings.rapidProductID)
            let defaultDIA = rapidProduct?.defaultDIAHours ?? InsulinCatalog.defaultDIAHours
            OptionalNumberField(title: "作用時間（小時）", value: $model.settings.diaHoursOverride,
                                placeholder: formatUnits(defaultDIA))
            if let note = rapidProduct?.sourceNote {
                Text(note).font(.footnote).foregroundStyle(.secondary)
            }
        } header: {
            Text("短效（餐時）")
        } footer: {
            Text("欄位留空就使用上面的預設值。")
        }
    }

    private var longSection: some View {
        Section {
            Picker("產品", selection: $model.settings.longProductID) {
                Text("未選擇").tag(String?.none)
                ForEach(longProducts) { Text($0.name).tag(Optional($0.id)) }
            }
            if let note = InsulinCatalog.product(id: model.settings.longProductID)?.sourceNote {
                Text(note).font(.footnote).foregroundStyle(.secondary)
            }
            Stepper(value: $model.settings.longActingAdjustLimit, in: 0.5...5, step: 0.5) {
                Text("每日建議最多調整 \(formatUnits(model.settings.longActingAdjustLimit)) 單位")
            }
        } header: {
            Text("長效（每日）")
        } footer: {
            Text("長效的建議預設是維持前一次的量，只在連續幾天都偏離時才小幅調整。")
        }
    }

    private var estimateSection: some View {
        Section {
            OptionalNumberField(title: "每日總劑量（單位）", value: $model.settings.totalDailyDose, placeholder: "選填")
            Toggle("資料不足時使用起始估計", isOn: $model.settings.useStartingEstimate)
            if let tdd = model.settings.totalDailyDose,
               let estimate = StartingEstimate.ratios(totalDailyDose: tdd) {
                Text("起始估計：1 單位約蓋 \(String(format: "%.1f", estimate.icr)) g 碳水、降 \(String(format: "%.0f", estimate.isf)) mg/dL。")
                    .font(.footnote)
            }
        } header: {
            Text("起始估計")
        } footer: {
            Text("由每日總劑量用常見的經驗法則推算（各資料來源的算法略有不同），只是估計值，請與醫師確認。累積足夠的紀錄後會改用你自己的資料。")
        }
    }

    private var ratiosSection: some View {
        Section {
            NavigationLink {
                RatioEstimateView(model: model)
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text("依你的紀錄推算比例")
                    if model.shouldReviewRatios {
                        Text("資料已更新，可重新檢視比例估計").font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            ForEach(MealType.allCases, id: \.self) { type in
                DisclosureGroup(type.displayName + sourceLabel(type)) {
                    OptionalNumberField(title: "ICR（g / 單位）", value: ratioBinding(type, \.icr), placeholder: "選填")
                    OptionalNumberField(title: "ISF（mg/dL / 單位）", value: ratioBinding(type, \.isf), placeholder: "選填")
                    OptionalNumberField(title: "目標血糖（mg/dL）", value: ratioBinding(type, \.target), placeholder: "選填")
                    Toggle("這組數字已由醫師確認", isOn: doctorBinding(type))
                }
            }
        } header: {
            Text("你的比例（可留空）")
        } footer: {
            Text("如果你有固定的 ICR 或 ISF 可以填在這裡，建議會優先使用。沒有的話留空就好。")
        }
    }

    private func sourceLabel(_ type: MealType) -> String {
        let ratios = model.settings.ratios(for: type)
        guard !ratios.isEmpty else { return "" }
        switch ratios.source {
        case .user: return ""
        case .doctor: return "（醫師確認）"
        case .estimated: return "（資料推算）"
        }
    }

    private var safetySection: some View {
        Section {
            Stepper(value: $model.settings.lowGlucoseThreshold, in: 60...90, step: 5) {
                Text("低血糖門檻 \(Int(model.settings.lowGlucoseThreshold)) mg/dL")
            }
        } header: {
            Text("防護")
        } footer: {
            Text("餐前血糖低於這個值時，不會提供餐時劑量建議。")
        }
    }

    // MARK: - Bindings

    private func ratioBinding(_ type: MealType, _ keyPath: WritableKeyPath<RatioSet, Double?>) -> Binding<Double?> {
        Binding(
            get: { model.settings.ratios(for: type)[keyPath: keyPath] },
            set: { newValue in
                var ratios = model.settings.ratios(for: type)
                ratios[keyPath: keyPath] = newValue
                // A value typed by hand is no longer a data estimate.
                if ratios.source == .estimated {
                    ratios.source = .user
                    ratios.estimateConfidence = nil
                }
                model.settings.setRatios(ratios, for: type)
            })
    }

    private func doctorBinding(_ type: MealType) -> Binding<Bool> {
        Binding(
            get: { model.settings.ratios(for: type).source == .doctor },
            set: { isDoctor in
                var ratios = model.settings.ratios(for: type)
                ratios.source = isDoctor ? .doctor : .user
                ratios.estimateConfidence = nil
                model.settings.setRatios(ratios, for: type)
            })
    }
}
