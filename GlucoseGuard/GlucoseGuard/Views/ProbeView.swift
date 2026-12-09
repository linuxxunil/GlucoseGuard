import SwiftUI
import Charts
import GlucoseCore

/// Main screen: current glucose, what to do when it is stale, and the last 24 hours.
struct ProbeView: View {
    let model: ProbeModel

    @Environment(\.scenePhase) private var scenePhase
    @State private var showStalePrompt = false
    @State private var showManual = false
    @State private var manualNotice: String?

    var body: some View {
        NavigationStack {
            List {
                if model.isUnavailable {
                    Section { Text("此裝置不支援 Apple 健康資料，無法讀取血糖。") }
                }
                if let message = model.errorMessage {
                    Section("錯誤") { Text(message).foregroundStyle(.red) }
                }

                currentSection

                Section("最近 24 小時") {
                    if model.readings.isEmpty {
                        EmptyView()
                    } else {
                        GlucoseChart(readings: model.readings, unit: model.unit, targets: model.targets)
                            .frame(height: 220)
                            .listRowInsets(EdgeInsets(top: 12, leading: 12, bottom: 12, trailing: 12))
                    }
                }

                if model.readings.isEmpty && !model.isUnavailable && model.errorMessage == nil {
                    noDataSection
                }
            }
            .navigationTitle("守護血糖")
            .refreshable { await model.refresh() }
        }
        .task { await handleForeground() }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .active: Task { await handleForeground() }
            case .background: model.stop()
            default: break
            }
        }
        .confirmationDialog(staleTitle, isPresented: $showStalePrompt, titleVisibility: .visible) {
            Button("打開安耐糖更新") { Task { _ = await model.openCGMApp() } }
            Button("手動輸入") { manualNotice = nil; showManual = true }
            Button("稍後", role: .cancel) {
                if let c = model.current(now: .now) { model.postponePrompt(for: c) }
            }
        }
        .sheet(isPresented: $showManual) {
            ManualGlucoseView(unit: model.unit, notice: manualNotice) { model.saveManual($0) }
        }
    }

    // MARK: Sections

    private var currentSection: some View {
        Section("目前血糖") {
            TimelineView(.periodic(from: .now, by: 20)) { context in
                if let c = model.current(now: context.date) {
                    CurrentGlucoseCard(current: c, unit: model.unit, targets: model.targets)
                } else {
                    Text("還沒有血糖資料").foregroundStyle(.secondary)
                }
            }
            if let message = model.refreshMessage {
                Text(message).font(.footnote).foregroundStyle(.orange)
            }
            Button { Task { _ = await model.openCGMApp() } } label: {
                Label("打開安耐糖更新", systemImage: "arrow.triangle.2.circlepath")
            }
            Button { manualNotice = nil; showManual = true } label: {
                Label("手動輸入目前血糖", systemImage: "square.and.pencil")
            }
        }
    }

    private var noDataSection: some View {
        Section("沒有讀到血糖資料") {
            VStack(alignment: .leading, spacing: 8) {
                Text("可能的原因：")
                Text("1. 還沒允許讀取：到「設定 → 健康 → 資料取用權限與裝置 → 守護血糖」，開啟「血糖」。iOS 不會告訴 App 讀取是否被拒絕，所以只會看起來像沒有資料。")
                Text("2. 安耐糖沒有同步到「健康」：打開安耐糖 App，確認已開啟同步到 Apple 健康，再回到這裡下拉重新整理。")
                Text("3. 「健康」App → 瀏覽 → 血糖 → 顯示所有資料，確認裡面真的有最近的讀數。")
            }
            .font(.footnote)
            .foregroundStyle(.secondary)
        }
    }

    private var staleTitle: String {
        guard let c = model.current(now: .now) else { return "血糖資料過舊" }
        return "最新血糖是 \(Int(c.minutesAgo)) 分鐘前的數值"
    }

    private func handleForeground() async {
        switch await model.onForeground() {
        case .none: break
        case .promptStale: showStalePrompt = true
        case .promptManualAfterRefresh:
            manualNotice = model.refreshMessage
            showManual = true
        }
    }
}

// MARK: - Current glucose card

struct CurrentGlucoseCard: View {
    let current: CurrentGlucose
    let unit: GlucoseUnit
    let targets: GlucoseTargets

    private var color: Color {
        guard current.isFresh else { return .orange }
        switch targets.status(of: current.mgdl) {
        case .low: return .red
        case .inRange: return .green
        case .high: return .orange
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(unit.format(current.mgdl))
                    .font(.system(size: 52, weight: .bold, design: .rounded))
                    .foregroundStyle(color)
                Text(unit.label).font(.subheadline).foregroundStyle(.secondary)
                if let arrow = current.trend?.arrow {
                    Text(arrow).font(.title).foregroundStyle(color)
                }
            }
            Text(detail).font(.footnote).foregroundStyle(current.isFresh ? Color.secondary : Color.orange)
            if current.isFresh {
                Text(targets.status(of: current.mgdl).displayName).font(.footnote).foregroundStyle(color)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var detail: String {
        let minutes = Int(current.minutesAgo)
        let when = minutes < 1 ? "剛剛" : "\(minutes) 分鐘前"
        let source = current.source.displayName
        return current.isFresh ? "\(when)・\(source)" : "\(when)・\(source)・資料過舊"
    }
}

// MARK: - 24 hour chart

struct GlucoseChart: View {
    private struct Point: Hashable {
        let date: Date
        let value: Double
        let segment: Int
    }

    let readings: [GlucoseReading]
    let unit: GlucoseUnit
    let targets: GlucoseTargets

    /// Last 24 h, split into segments wherever there is a gap longer than 15 minutes
    /// so the line is not drawn across missing data.
    private var points: [Point] {
        let from = Date().addingTimeInterval(-24 * 3600)
        var out: [Point] = []
        var segment = 0
        var previous: Date?
        for r in readings where r.date >= from {
            if let p = previous, r.date.timeIntervalSince(p) > ReadingDiagnostics.defaultGapThresholdMinutes * 60 {
                segment += 1
            }
            out.append(Point(date: r.date, value: unit.value(fromMgdl: r.mgdl), segment: segment))
            previous = r.date
        }
        return out
    }

    var body: some View {
        let data = points
        let from = Date().addingTimeInterval(-24 * 3600)
        let low = unit.value(fromMgdl: targets.low)
        let high = unit.value(fromMgdl: targets.high)
        let minY = min(unit.value(fromMgdl: 40), data.map(\.value).min() ?? 0)
        let maxY = max(unit.value(fromMgdl: 250), data.map(\.value).max() ?? 0)

        if data.isEmpty {
            Text("最近 24 小時沒有讀數").foregroundStyle(.secondary)
        } else {
            Chart {
                RectangleMark(xStart: .value("起", from), xEnd: .value("迄", Date()),
                              yStart: .value("下限", low), yEnd: .value("上限", high))
                    .foregroundStyle(.green.opacity(0.12))
                ForEach(data, id: \.self) { p in
                    LineMark(x: .value("時間", p.date), y: .value("血糖", p.value), series: .value("區段", p.segment))
                        .foregroundStyle(.blue)
                        .interpolationMethod(.linear)
                }
            }
            .chartYScale(domain: minY...maxY)
            .chartXAxis {
                AxisMarks(values: .stride(by: .hour, count: 6)) { _ in
                    AxisGridLine()
                    AxisValueLabel(format: .dateTime.hour())
                }
            }
        }
    }
}
