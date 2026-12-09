import SwiftUI
import GlucoseCore

/// Lets the user type the current glucose and trend as shown in the CGM app.
/// The value stays inside this app; it is never written to Apple Health.
struct ManualGlucoseView: View {
    @Environment(\.dismiss) private var dismiss

    let unit: GlucoseUnit
    var notice: String?
    let onSave: (ManualGlucoseEntry) -> Void

    @State private var text = ""
    @State private var trend: GlucoseTrend = .steady
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            Form {
                if let notice {
                    Section { Text(notice).foregroundStyle(.orange) }
                }
                Section("目前血糖（\(unit.label)）") {
                    TextField("例如 138", text: $text)
                        .keyboardType(.decimalPad)
                }
                Section("趨勢（安耐糖上的箭頭）") {
                    Picker("趨勢", selection: $trend) {
                        ForEach(GlucoseTrend.allCases, id: \.self) { t in
                            Text("\(t.arrow) \(t.displayName)").tag(t)
                        }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                }
                if let errorMessage {
                    Section { Text(errorMessage).foregroundStyle(.red) }
                }
                Section {
                    Text("手動輸入的數值只存在這個 App，不會寫入「健康」。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("手動輸入血糖")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("儲存", action: save) }
            }
        }
    }

    private func save() {
        guard let value = Double(text.replacingOccurrences(of: ",", with: ".")) else {
            errorMessage = "請輸入數字。"
            return
        }
        do {
            let entry = try CurrentGlucoseResolver.manualEntry(value: value, unit: unit, trend: trend, now: .now)
            onSave(entry)
            dismiss()
        } catch let error as ManualEntryError {
            errorMessage = error.message
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
