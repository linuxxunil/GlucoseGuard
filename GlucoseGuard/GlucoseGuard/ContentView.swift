import SwiftUI
import GlucoseCore

/// Temporary diagnostics screen for verifying the Health connection.
/// Replaced by the real probe screens in tasks 6.x.
struct ContentView: View {
    @State private var model = ProbeModel()
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        NavigationStack {
            List {
                if model.isUnavailable {
                    Section { Text("此裝置不支援 Apple 健康資料。") }
                }
                if let message = model.errorMessage {
                    Section("錯誤") { Text(message).foregroundStyle(.red) }
                }

                Section("最新血糖") {
                    if let latest = model.latest {
                        LabeledContent("數值", value: "\(GlucoseUnit.mgdl.format(latest.mgdl)) mg/dL")
                        LabeledContent("量測時間") { Text(latest.date, style: .relative) }
                        LabeledContent("來源", value: latest.source)
                    } else {
                        Text("沒有讀到血糖。請確認已允許讀取，且安耐糖已開啟同步到「健康」。")
                            .foregroundStyle(.secondary)
                    }
                }

                Section("各來源（最近 \(ProbeModel.windowDays) 天）") {
                    ForEach(model.diagnostics) { d in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(d.source.isEmpty ? "（未命名來源）" : d.source).font(.headline)
                            Text("共 \(d.totalCount) 筆・間隔中位數 \(d.medianIntervalMinutes.map { String(format: "%.1f", $0) } ?? "-") 分鐘")
                            Text("缺口（>15 分鐘）\(d.gapCount) 次・最長 \(d.longestGapMinutes.map { String(format: "%.0f", $0) } ?? "-") 分鐘")
                        }
                        .font(.footnote)
                    }
                }

                Section("同步延遲（App 第一次讀到 − 量測時間）") {
                    let s = model.latencySummary
                    if s.hasSamples {
                        Text("樣本 \(s.sampleCount)・中位數 \(String(format: "%.1f", s.medianMinutes ?? 0)) 分鐘・P90 \(String(format: "%.1f", s.p90Minutes ?? 0)) 分鐘")
                    } else {
                        Text("尚無樣本。保持 App 開著，等安耐糖寫入新讀數。")
                            .foregroundStyle(.secondary)
                    }
                    if let last = model.lastBatchSummary {
                        Text("最近一次：\(last)").font(.footnote).foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle("守護血糖")
        }
        .task { await model.start() }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .active: Task { await model.start() }
            case .background: model.stop()
            default: break
            }
        }
    }
}

#Preview {
    ContentView()
}
