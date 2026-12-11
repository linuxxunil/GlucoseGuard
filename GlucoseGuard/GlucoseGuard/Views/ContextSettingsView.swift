import SwiftUI
import GlucoseCore

/// Context settings: where cycle data comes from, the period log, temperature and location.
struct ContextSettingsView: View {
    let model: MealModel

    @State private var latitudeText = ""
    @State private var longitudeText = ""
    @State private var locationError: String?
    @State private var editing: PeriodRecord?
    @State private var loaded = false

    private var context: ContextModel { model.context }

    var body: some View {
        List {
            if model.needsCycleSetup {
                CycleSetupSection(model: model)
            } else {
                periodSection
                baselineSection
            }
            cycleSection
            Section {
                NavigationLink("週期劑量") { CycleDosingView(model: model) }
            } footer: {
                Text("依你的週期分期調整餐前建議與長效計畫。預設關閉。")
            }
            weatherSection
            Section {
                Text("氣溫只是每一餐的背景資料，用來事後比較，不會改變劑量建議。週期分期只有在「週期劑量」開啟開關後才會影響建議。")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("情境資料")
        .sheet(item: $editing) { record in
            NavigationStack { PeriodEditView(model: model, record: record) }
        }
        .onAppear {
            guard !loaded else { return }
            loaded = true
            fillLocationFields()
            Task { await context.reloadFlow() }
        }
    }

    // MARK: Cycle

    private var cycleSection: some View {
        Section {
            Text(statusText)
            if context.cycleStatus != .unavailable {
                Button("允許讀取健康中的月經紀錄") {
                    Task {
                        await context.requestCycleAuthorization()
                        await model.refreshContext()
                    }
                }
            }
        } header: {
            Text("月經資料來源（Apple 健康）")
        } footer: {
            Text("只讀取月經出血紀錄，且與血糖的授權分開。拒絕也不影響其他功能，之後可在「健康」App 的資料存取與裝置中開啟。App 內的月經紀錄會和「健康」的出血紀錄合併計算。")
        }
    }

    private var statusText: String {
        switch context.cycleStatus {
        case .notChecked: return "尚未檢查。"
        case .unavailable: return "此裝置不支援 Apple 健康資料。"
        case .noRecords: return "沒有讀到月經紀錄（可能尚未授權，或「健康」中沒有資料）。"
        case .loaded(let days): return "已讀到 \(days) 天的出血紀錄。"
        case .failed(let message): return "讀取失敗：\(message)"
        }
    }

    private var periodSection: some View {
        Section {
            Button("新增月經紀錄") { editing = PeriodRecord(start: Calendar.current.startOfDay(for: .now)) }
            if let open = model.openPeriod {
                Button("月經結束了？補上結束日") { editing = open }
            }
            ForEach(model.periods) { record in
                Button { editing = record } label: {
                    VStack(alignment: .leading) {
                        Text(record.start.formatted(date: .abbreviated, time: .omitted)
                             + " – " + (record.end?.formatted(date: .abbreviated, time: .omitted) ?? "未填結束日"))
                        if let end = record.end {
                            let days = (Calendar.current.dateComponents([.day], from: record.start, to: end).day ?? 0) + 1
                            Text("\(days) 天").font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                }
                .tint(.primary)
            }
            .onDelete { offsets in
                let records = model.periods
                for index in offsets { model.deletePeriod(id: records[index].id) }
            }
        } header: {
            Text("月經紀錄")
        } footer: {
            Text("點一筆可以編輯，左滑可刪除。未填結束日時，以推估的月經天數計算。")
        }
    }

    private var baselineSection: some View {
        let cycle = model.cycleAnalyzer
        return Section {
            if let baseline = model.cycleBaseline {
                Stepper("典型週期：\(baseline.typicalCycleLength) 天", value: Binding(
                    get: { baseline.typicalCycleLength },
                    set: { try? model.updateCycleBaseline(cycleLength: $0, periodLength: baseline.typicalPeriodLength) }),
                        in: CycleBaseline.cycleRange)
                Stepper("典型月經：\(baseline.typicalPeriodLength) 天", value: Binding(
                    get: { baseline.typicalPeriodLength },
                    set: { try? model.updateCycleBaseline(cycleLength: baseline.typicalCycleLength, periodLength: $0) }),
                        in: CycleBaseline.periodRange)
            }
            if let cycle {
                Text("目前推估：週期 \(cycle.averageCycleLength) 天，月經 \(cycle.assumedPeriodDays) 天")
                Text("規律性：\(regularityText(cycle.regularity))").foregroundStyle(.secondary)
            }
        } header: {
            Text("週期推估")
        } footer: {
            Text("一開始用你輸入的典型值，之後依實際紀錄逐步修正（典型值視為 2 個週期，加上最近 6 個實際週期）。")
        }
    }

    private func regularityText(_ regularity: CycleRegularity) -> String {
        switch regularity {
        case .unknown: return "週期少於 3 個，還無法判斷"
        case .regular: return "規律"
        case .irregular(let spread): return "不規律（最近週期相差 \(spread) 天）"
        }
    }

    // MARK: Weather

    private var weatherSection: some View {
        Section {
            Toggle("記錄當天氣溫", isOn: Binding(
                get: { model.contextSettings.weatherEnabled },
                set: { isOn in
                    var settings = model.contextSettings
                    settings.weatherEnabled = isOn
                    model.contextSettings = settings
                    if isOn { Task { await model.refreshContext() } }
                }))
            if model.contextSettings.weatherEnabled {
                HStack {
                    Text("緯度")
                    Spacer()
                    TextField("25.03", text: $latitudeText)
                        .keyboardType(.numbersAndPunctuation).multilineTextAlignment(.trailing)
                }
                HStack {
                    Text("經度")
                    Spacer()
                    TextField("121.56", text: $longitudeText)
                        .keyboardType(.numbersAndPunctuation).multilineTextAlignment(.trailing)
                }
                Button("套用經緯度") { applyTypedLocation() }
                Button(context.isLocating ? "定位中…" : "使用目前位置") { useCurrentLocation() }
                    .disabled(context.isLocating)
                if let message = locationError ?? context.locationMessage {
                    Text(message).font(.footnote).foregroundStyle(.secondary)
                }
            }
        } header: {
            Text("氣溫")
        } footer: {
            Text("向 Open-Meteo 查詢每日平均氣溫。送出的內容只有四捨五入到小數兩位的經緯度、日期範圍與氣溫欄位，不含任何健康資料、餐點或可識別你的資訊。關閉後不會發出任何氣溫請求。已存在的餐點氣溫不會因為更改位置而被改寫。")
        }
    }

    private func fillLocationFields() {
        let settings = model.contextSettings
        latitudeText = String(format: "%.2f", settings.latitude)
        longitudeText = String(format: "%.2f", settings.longitude)
    }

    private func applyTypedLocation() {
        locationError = nil
        guard let lat = parseNumber(latitudeText), (-90...90).contains(lat),
              let lon = parseNumber(longitudeText), (-180...180).contains(lon) else {
            locationError = "緯度請輸入 -90 到 90，經度請輸入 -180 到 180。"
            return
        }
        setLocation(latitude: lat, longitude: lon)
    }

    private func useCurrentLocation() {
        locationError = nil
        Task {
            guard let result = await context.currentLocation() else { return }
            setLocation(latitude: result.latitude, longitude: result.longitude)
        }
    }

    private func setLocation(latitude: Double, longitude: Double) {
        var settings = model.contextSettings
        settings.latitude = OpenMeteo.rounded(latitude)
        settings.longitude = OpenMeteo.rounded(longitude)
        model.contextSettings = settings
        fillLocationFields()
        Task { await model.refreshContext() }
    }
}
