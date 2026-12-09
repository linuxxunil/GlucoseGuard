import SwiftUI
import GlucoseCore

enum MedicalNote {
    static let text = "建議僅供參考，實際施打量由你決定，請與醫療團隊討論。"
}

/// Shows a dose suggestion with its basis and confidence, or why none is given.
struct SuggestionView: View {
    let suggestion: DoseSuggestion
    let onAdopt: (Double) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let units = suggestion.units {
                HStack(alignment: .firstTextBaseline) {
                    Text(format(units)).font(.system(size: 40, weight: .bold, design: .rounded))
                    Text("單位").foregroundStyle(.secondary)
                    Spacer()
                    Button("採用") { onAdopt(units) }
                        .buttonStyle(.borderedProminent)
                }
                if let basis = suggestion.basis {
                    Text(basisText(basis)).font(.subheadline)
                }
                if let confidence = suggestion.confidence {
                    Text("信心：\(confidence.displayName)").font(.footnote).foregroundStyle(.secondary)
                }
            } else if let reason = suggestion.withheld {
                Label(reason.message, systemImage: "exclamationmark.circle")
                    .font(.subheadline)
                    .foregroundStyle(.orange)
            }
            ForEach(suggestion.notes, id: \.self) { note in
                Text(note).font(.footnote).foregroundStyle(.secondary)
            }
            Text(MedicalNote.text).font(.footnote).foregroundStyle(.secondary)
        }
    }

    private func basisText(_ basis: SuggestionBasis) -> String {
        switch basis {
        case .userRatio(let source):
            return source == .doctor ? "依醫師確認的比例計算" : "依你設定的比例計算"
        case .history(let count):
            return "類似的 \(count) 餐你打過的量，結果都落在目標內"
        case .startingEstimate:
            return "估計值（由每日總劑量推算），資料不足，請與醫師確認"
        }
    }

    private func format(_ value: Double) -> String {
        value == value.rounded() ? String(format: "%.0f", value) : String(format: "%g", value)
    }
}
