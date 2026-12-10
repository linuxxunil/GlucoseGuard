import SwiftUI
import GlucoseCore

/// Shows ratios back-calculated from the user's own records. Nothing changes unless the user
/// adopts a value item by item. Neutral styling: no warning colors for any difference.
struct RatioEstimateView: View {
    let model: MealModel

    private enum Adoption: Identifiable {
        case icr(MealType, value: Double, confidence: Confidence)
        case isf(value: Double, confidence: Confidence)

        var id: String {
            switch self {
            case .icr(let type, _, _): return "icr-\(type.rawValue)"
            case .isf: return "isf"
            }
        }
    }

    @State private var pending: Adoption?
    private let mealTypes: [MealType] = [.breakfast, .lunch, .dinner]

    var body: some View {
        let estimates = model.ratioEstimates()
        List {
            Section {
                Text("這是依你過去的紀錄回推的「實際有效的量」，不是醫囑。請與醫療團隊討論後再決定是否採用。")
                    .font(.footnote)
                Text("只計入結果落在目標範圍內、可用於累積資料的餐。如果過去習慣性多打或少打但仍在範圍內，估計也會沿襲這個習慣。")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            Section("ICR（每單位涵蓋的碳水 g）") {
                ForEach(mealTypes, id: \.self) { type in
                    if let estimate = estimates.icr[type] {
                        estimateRow(title: type.displayName, estimate: estimate, unit: "g / 單位",
                                    current: currentText(type, \.icr), digits: 1) { value, confidence in
                            pending = .icr(type, value: value, confidence: confidence)
                        }
                    }
                }
            }
            Section("ISF（每單位降低的血糖）") {
                estimateRow(title: "所有餐別", estimate: estimates.isf, unit: "mg/dL / 單位",
                            current: currentText(.lunch, \.isf), digits: 0) { value, confidence in
                    pending = .isf(value: value, confidence: confidence)
                }
                Text("只用沒有碳水的單純修正劑量回推，這類紀錄通常不多。")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            Section { Text(MedicalNote.text).font(.footnote).foregroundStyle(.secondary) }
        }
        .navigationTitle("比例估計")
        .confirmationDialog(dialogTitle, isPresented: Binding(
            get: { pending != nil }, set: { if !$0 { pending = nil } }), titleVisibility: .visible) {
            Button("採用") { adopt() }
            Button("取消", role: .cancel) { pending = nil }
        } message: {
            Text(dialogMessage)
        }
    }

    // MARK: Rows

    @ViewBuilder
    private func estimateRow(title: String, estimate: RatioEstimate, unit: String, current: String, digits: Int,
                             onAdopt: @escaping (Double, Confidence) -> Void) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title).font(.headline)
                Spacer()
                Text("目前：\(current)").font(.subheadline).foregroundStyle(.secondary)
            }
            if let value = estimate.value, let confidence = estimate.confidence {
                Text("估計 \(String(format: "%.\(digits)f", value)) \(unit)").font(.title3)
                Text(detail(estimate, digits: digits, confidence: confidence))
                    .font(.footnote).foregroundStyle(.secondary)
                Button("採用這個值") { onAdopt(value, confidence) }
                    .buttonStyle(.bordered)
            } else if case .implausible(let raw)? = estimate.problem {
                Text("回推的數值（\(String(format: "%.1f", raw)) \(unit)）不在合理範圍，可能有紀錄填錯。請檢查紀錄，或與醫療團隊討論。")
                    .font(.footnote).foregroundStyle(.secondary)
            } else {
                Text("資料還不夠（\(estimate.sampleCount) / \(estimate.needed)）").foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
    }

    private func detail(_ estimate: RatioEstimate, digits: Int, confidence: Confidence) -> String {
        var parts = ["樣本 \(estimate.sampleCount) 筆"]
        if let q1 = estimate.q1, let q3 = estimate.q3 {
            parts.append("中間一半的範圍 \(String(format: "%.\(digits)f", q1))–\(String(format: "%.\(digits)f", q3))")
        }
        parts.append("信心：\(confidence.displayName)")
        if confidence == .low { parts.append("每次施打的比例差異很大") }
        return parts.joined(separator: "，")
    }

    private func currentText(_ type: MealType, _ keyPath: KeyPath<RatioSet, Double?>) -> String {
        let ratios = model.settings.ratios(for: type)
        guard let value = ratios[keyPath: keyPath] else { return "未設定" }
        let source: String
        switch ratios.source {
        case .user: source = "手填"
        case .doctor: source = "醫師確認"
        case .estimated: source = "資料推算"
        }
        return "\(formatUnits(value))（\(source)）"
    }

    // MARK: Adoption

    private var dialogTitle: String {
        switch pending {
        case .icr(let type, _, _)?: return "採用\(type.displayName)的 ICR？"
        case .isf?: return "採用 ISF？"
        case nil: return ""
        }
    }

    private var dialogMessage: String {
        switch pending {
        case .icr(let type, let value, _)?:
            let old = model.settings.ratios(for: type).icr.map(formatUnits) ?? "未設定"
            return "\(type.displayName)的 ICR 會從 \(old) 改為 \(formatUnits(rounded(value)))，來源標示為資料推算（未經醫師確認）。之後可以在比例設定改回手填。\(MedicalNote.text)"
        case .isf(let value, _)?:
            let current = MealType.allCases.compactMap { model.settings.ratios(for: $0).isf }
            let old = current.isEmpty ? "未設定" : current.map(formatUnits).joined(separator: "、")
            return "ISF 會套用到所有餐別（目前：\(old)），改為 \(formatUnits(rounded(value)))，這些餐別的比例來源會標示為資料推算（未經醫師確認）。\(MedicalNote.text)"
        case nil:
            return ""
        }
    }

    private func adopt() {
        switch pending {
        case .icr(let type, let value, let confidence)?:
            model.adoptICR(rounded(value), confidence: confidence, for: type)
        case .isf(let value, let confidence)?:
            model.adoptISF(rounded(value), confidence: confidence)
        case nil:
            break
        }
        pending = nil
    }

    /// Ratios are shown and stored to one decimal.
    private func rounded(_ value: Double) -> Double { (value * 10).rounded() / 10 }
}
