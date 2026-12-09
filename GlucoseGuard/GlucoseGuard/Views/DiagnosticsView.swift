import SwiftUI
import GlucoseCore

/// Data completeness per source and observed Health sync latency.
struct DiagnosticsView: View {
    let model: ProbeModel

    var body: some View {
        NavigationStack {
            List {
                if model.diagnostics.isEmpty {
                    Section { Text("還沒有血糖資料。").foregroundStyle(.secondary) }
                }

                ForEach(model.diagnostics) { source in
                    Section(source.source.isEmpty ? "（未命名來源）" : source.source) {
                        LabeledContent("總筆數", value: "\(source.totalCount)")
                        LabeledContent("間隔中位數", value: minutes(source.medianIntervalMinutes))
                        LabeledContent("缺口（>15 分鐘）", value: "\(source.gapCount) 次")
                        LabeledContent("最長缺口", value: minutes(source.longestGapMinutes, digits: 0))
                        LabeledContent("最新一筆") {
                            if let latest = source.latest { Text(latest, style: .relative) } else { Text("-") }
                        }
                        DisclosureGroup("每日筆數與缺口（\(source.days.count) 天）") {
                            ForEach(source.days.reversed()) { day in
                                HStack {
                                    Text(day.day, format: .dateTime.month().day())
                                    Spacer()
                                    Text("\(day.count) 筆").monospacedDigit()
                                    if day.gapCount > 0 {
                                        Text("缺口 \(day.gapCount)・最長 \(Int(day.longestGapMinutes ?? 0)) 分")
                                            .font(.caption)
                                            .foregroundStyle(.orange)
                                    }
                                }
                                .font(.footnote)
                            }
                        }
                    }
                }

                Section {
                    latencyRow("全部", LatencyStats.summary(of: model.latencyRecords, now: .now))
                    ForEach(AcquisitionMode.allCases.filter { $0 != .initialLoad }, id: \.self) { mode in
                        latencyRow(mode.displayName, LatencyStats.summary(of: model.latencyRecords, now: .now, modes: [mode]))
                    }
                } header: {
                    Text("同步延遲（最近 7 天）")
                } footer: {
                    Text("延遲 = App 第一次讀到 − 量測時間，是真實寫入延遲的上限。「回到前景」包含 App 關閉期間累積的資料，通常比較長；看「前景即時」最接近真實延遲。")
                }

                Section("打開安耐糖後") {
                    LabeledContent("「健康」有更新", value: "\(model.cgmUpdatedCount) 次")
                    LabeledContent("「健康」沒更新", value: "\(model.cgmNotUpdatedCount) 次")
                }
            }
            .navigationTitle("診斷")
            .refreshable { await model.refresh() }
        }
    }

    private func latencyRow(_ title: String, _ s: LatencySummary) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
            if s.hasSamples {
                Text("樣本 \(s.sampleCount)・中位數 \(minutes(s.medianMinutes))・P90 \(minutes(s.p90Minutes))")
                    .font(.footnote).foregroundStyle(.secondary)
            } else {
                Text("尚無樣本").font(.footnote).foregroundStyle(.secondary)
            }
        }
    }

    private func minutes(_ value: Double?, digits: Int = 1) -> String {
        guard let value else { return "-" }
        return String(format: "%.\(digits)f 分鐘", value)
    }
}
