import SwiftUI

/// One place for all settings: insulin, glucose source, diagnostics.
struct SettingsHomeView: View {
    let probe: ProbeModel
    let meals: MealModel

    var body: some View {
        NavigationStack {
            List {
                Section {
                    NavigationLink("胰島素設定") { InsulinSettingsView(model: meals) }
                    NavigationLink("情境資料（月經與氣溫）") { ContextSettingsView(model: meals) }
                    NavigationLink("血糖來源與安耐糖") { ProbeSettingsView(model: probe) }
                    NavigationLink("資料診斷") { DiagnosticsView(model: probe) }
                }
                Section {
                    Text(MedicalNote.text)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("設定")
        }
    }
}
