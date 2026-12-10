import SwiftUI
import GlucoseCore

/// Context settings: where cycle data comes from, manual period starts, temperature and location.
struct ContextSettingsView: View {
    let model: MealModel

    @State private var latitudeText = ""
    @State private var longitudeText = ""
    @State private var locationError: String?
    @State private var newPeriodStart = Date.now
    @State private var loaded = false

    private var context: ContextModel { model.context }

    var body: some View {
        List {
            cycleSection
            manualSection
            weatherSection
            Section {
                Text("週期階段與氣溫只是每一餐的背景資料，用來事後比較。它們不會改變任何劑量建議。")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("情境資料")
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
            Text("只讀取月經出血紀錄，且與血糖的授權分開。拒絕也不影響其他功能，之後可在「健康」App 的資料存取與裝置中開啟。若沒有紀錄，可以在下方手動輸入月經開始日。")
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

    private var manualSection: some View {
        Section {
            DatePicker("月經開始日", selection: $newPeriodStart, in: ...Date.now, displayedComponents: .date)
            Button("新增這一天") { model.addPeriodStart(newPeriodStart) }
            ForEach(model.manualPeriodStarts, id: \.self) { date in
                Text(date.formatted(date: .complete, time: .omitted))
            }
            .onDelete { offsets in
                let dates = model.manualPeriodStarts
                for index in offsets { model.removePeriodStart(dates[index]) }
            }
        } header: {
            Text("手動月經開始日")
        } footer: {
            Text("手動輸入的日期視為一次月經的第一天，和「健康」的紀錄合併計算。左滑可刪除。")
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
