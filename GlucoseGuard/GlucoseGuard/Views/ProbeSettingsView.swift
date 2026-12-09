import SwiftUI
import GlucoseCore

struct ProbeSettingsView: View {
    @Bindable var model: ProbeModel
    @State private var testResult: String?

    var body: some View {
        NavigationStack {
            Form {
                Section("顯示") {
                    Picker("血糖單位", selection: $model.unit) {
                        ForEach(GlucoseUnit.allCases, id: \.self) { Text($0.label).tag($0) }
                    }
                    Stepper(value: $model.freshnessMinutes, in: 5...60, step: 5) {
                        Text("新鮮度門檻：\(Int(model.freshnessMinutes)) 分鐘")
                    }
                }

                Section {
                    TextField("例如 xxxx 或 xxxx://", text: $model.cgmScheme)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Button("測試 URL Scheme") {
                        Task { testResult = await model.testLaunch(.urlScheme) ? "URL Scheme：已打開" : "URL Scheme：無法打開" }
                    }
                } header: {
                    Text("安耐糖的 URL Scheme（選填）")
                } footer: {
                    Text("不知道就留空，改用下面的捷徑。")
                }

                Section {
                    TextField("捷徑名稱", text: $model.shortcutName)
                    Button("測試捷徑") {
                        Task { testResult = await model.testLaunch(.shortcut) ? "捷徑：已送出" : "捷徑：無法打開" }
                    }
                } header: {
                    Text("捷徑名稱")
                } footer: {
                    Text("在「捷徑」App 建立只含一個動作「打開 App → 安耐糖」的捷徑，名稱要與這裡一致。")
                }

                if let testResult {
                    Section("測試結果") { Text(testResult) }
                }

                Section {
                    ShareLink(item: model.diagnosticsText()) {
                        Label("匯出診斷摘要", systemImage: "square.and.arrow.up")
                    }
                } footer: {
                    Text("摘要只有筆數、間隔與延遲統計，不含任何血糖數值，可以貼給開發者。")
                }

                Section("關於") {
                    Text("這是探測版：只確認安耐糖的血糖能否即時進入 Apple 健康。這裡的數字僅供參考，不提供胰島素劑量建議；調整劑量前請與醫師或衛教師討論。")
                        .font(.footnote)
                }

                #if DEBUG
                Section("開發用") {
                    Button("使用示範資料") { model.useDemoData() }
                }
                #endif
            }
            .navigationTitle("設定")
        }
    }
}
