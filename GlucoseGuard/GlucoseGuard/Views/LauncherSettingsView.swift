import SwiftUI

/// Settings for opening the CGM app. Temporary: folded into the full settings screen in task 6.3.
struct LauncherSettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var model: ProbeModel
    @State private var testResult: String?

    var body: some View {
        NavigationStack {
            Form {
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
                    Text("先在「捷徑」App 建立只含一個動作「打開 App → 安耐糖」的捷徑，名稱要與這裡一致。")
                }

                if let testResult {
                    Section("測試結果") { Text(testResult) }
                }

                Section("打開安耐糖後的結果") {
                    LabeledContent("Health 有更新", value: "\(model.cgmUpdatedCount) 次")
                    LabeledContent("Health 沒更新", value: "\(model.cgmNotUpdatedCount) 次")
                }
            }
            .navigationTitle("打開安耐糖")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } } }
        }
    }
}
