import SwiftUI
import GlucoseCore

/// Cycle-based dosing: what the app has learned from the user's cycles, and the two switches.
/// Both switches are off by default; with them off nothing here changes any suggestion.
struct CycleDosingView: View {
    let model: MealModel

    var body: some View {
        let cycle = model.cycleAnalyzer
        let factors = model.cycleMealFactors()
        let planStatus = model.cyclePlanStatus()
        List {
            Section {
                Text("研究顯示部分第 1 型糖尿病女性在黃體期（尤其月經前幾天）胰島素需求較高，但個人差異很大，也有人沒有差異。這裡只用你自己的資料估計，資料不足時不會調整。")
                    .font(.footnote)
            }
            cycleSection(cycle)
            mealSection(factors)
            planSection(planStatus)
            Section { Text(MedicalNote.text).font(.footnote).foregroundStyle(.secondary) }
        }
        .navigationTitle("週期劑量")
        .task { await model.reloadHistory() }
    }

    // MARK: Cycle

    private func cycleSection(_ cycle: CycleAnalyzer?) -> some View {
        Section("你的週期") {
            if let cycle {
                row("完整週期數", "\(cycle.completedCycles.count) 個")
                row("推估週期長度", "\(cycle.averageCycleLength) 天")
                row("規律性", regularityText(cycle.regularity))
                if let today = cycle.dosingDay(for: .now) {
                    row("今天", "第 \(today.cycleDay) 天・\(today.phase.displayName)")
                } else {
                    row("今天", "分期未知（可能已超過預計月經日）")
                }
            } else {
                Text("還沒有月經紀錄。請先在「情境資料」完成首次設定。").foregroundStyle(.secondary)
            }
        }
    }

    // MARK: Meal factor

    private func mealSection(_ factors: CycleMealFactors) -> some View {
        Section {
            Toggle("依分期調整餐前建議", isOn: Binding(
                get: { model.cycleDosing.mealFactorEnabled },
                set: { var s = model.cycleDosing; s.mealFactorEnabled = $0; model.cycleDosing = s }))
            if factors.remainingCycles > 0 {
                Text("還需要 \(factors.remainingCycles) 個完整週期的紀錄才會估計係數（目前 \(factors.completedCycles) / \(factors.neededCycles)）。")
                    .foregroundStyle(.secondary)
            }
            row("濾泡期（基準）", factors.baselineMedian.map { String(format: "%.2f 單位 / 10 g", $0) + "（\(factors.baselineCount) 餐）" }
                ?? "資料還不夠（\(factors.baselineCount) / \(factors.minSamples)）")
            ForEach([DosingPhase.ovulatory, .earlyLuteal, .lateLuteal], id: \.self) { phase in
                factorRow(phase, factors.phases[phase], minSamples: factors.minSamples)
            }
        } header: {
            Text("餐前係數")
        } footer: {
            Text("係數＝該分期每 10 g 碳水的施打量中位數 ÷ 濾泡期中位數，只用結果在目標內的可用餐。差距小於 5% 視為 1；範圍限制在 0.9–1.2。月經期與濾泡期不調整。週期不規律時，加量的係數只用一半。係數乘在碳水與校正部分，之後仍會扣除活性胰島素並受單次上限限制。")
        }
    }

    private func factorRow(_ phase: DosingPhase, _ factor: PhaseFactor?, minSamples: Int) -> some View {
        let value: String
        if let factor, let f = factor.factor {
            var text = String(format: "×%.2f", f) + "（\(factor.sampleCount) 餐）"
            if factor.capped { text += "，已達上下限" }
            value = text
        } else {
            value = "資料還不夠（\(factor?.sampleCount ?? 0) / \(minSamples)）"
        }
        return row(phase.displayName, value)
    }

    // MARK: Long-acting plan

    private func planSection(_ status: CyclePlanStatus) -> some View {
        Section {
            Toggle("長效週期計畫", isOn: Binding(
                get: { model.cycleDosing.longActingPlanEnabled },
                set: { var s = model.cycleDosing; s.longActingPlanEnabled = $0; model.cycleDosing = s }))
            Text(statusText(status))
            if let evidence = evidence(of: status) {
                ForEach(Array(evidence.differences.enumerated()), id: \.offset) { item in
                    row("近第 \(evidence.differences.count - item.offset) 個週期",
                        item.element.map { "黃體晚期空腹高 \(model.probe.unit.format($0)) \(model.probe.unit.label)" }
                            ?? "空腹資料不足")
                }
            }
            if model.cycleDosing.longActingPlanEnabled, let plan = model.cyclePlanDay(), !plan.message.isEmpty {
                Text(plan.message).font(.subheadline)
            }
        } header: {
            Text("長效（Tresiba）週期計畫")
        } footer: {
            Text("條件：至少 3 個完整週期，最近 3 個中至少 2 個黃體晚期空腹平均比濾泡期高 20 mg/dL 以上、週期規律、黃體晚期沒有夜間低血糖。符合時，在黃體晚期前 3 天起每天比基準（加量前最後一次劑量）多約 5%（至少 1、最多 2 單位），預計月經前 3 天回到基準。出現夜間低血糖、空腹低於 90、生病或月經提早來時立即回到基準。只在開始加量與回到基準那天各通知一次。")
        }
    }

    private func evidence(of status: CyclePlanStatus) -> CyclePlanEvidence? {
        switch status {
        case .insufficientCycles: return nil
        case .noConsistentDifference(let e), .reminderOnly(let e, _), .available(let e): return e
        }
    }

    private func statusText(_ status: CyclePlanStatus) -> String {
        switch status {
        case .insufficientCycles(let have, let need):
            return "還需要更多完整週期（目前 \(have) / \(need)）。"
        case .noConsistentDifference:
            return "最近的週期沒有一致的空腹差異，不需要週期計畫。"
        case .reminderOnly(_, .irregular):
            return "黃體晚期空腹偏高，但週期不規律，不提供加量數字。建議與醫療團隊討論。"
        case .reminderOnly(_, .overnightLow):
            return "黃體晚期空腹偏高，但曾出現夜間低血糖，不提供加量數字。建議與醫療團隊討論。"
        case .available:
            return "符合條件，開啟後會在長效頁顯示計畫。"
        }
    }

    // MARK: Helpers

    private func row(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(value).foregroundStyle(.secondary).multilineTextAlignment(.trailing)
        }
    }

    private func regularityText(_ regularity: CycleRegularity) -> String {
        switch regularity {
        case .unknown: return "還無法判斷"
        case .regular: return "規律"
        case .irregular(let spread): return "不規律（相差 \(spread) 天）"
        }
    }
}
