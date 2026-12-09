import SwiftUI
import GlucoseCore

/// A gentle, dismissible question shown when glucose rose like after eating but no meal was logged.
struct PossibleMealCardView: View {
    let event: PossibleMealEvent
    let onFill: () -> Void
    let onDismiss: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("約 \(event.time.formatted(date: .omitted, time: .shortened)) 血糖有上升，這裡是不是吃了東西？",
                  systemImage: "questionmark.circle")
                .font(.subheadline)
            HStack {
                Button("補記這一餐", action: onFill)
                    .buttonStyle(.borderedProminent)
                Button("略過", action: onDismiss)
                    .buttonStyle(.bordered)
            }
        }
        .padding(.vertical, 4)
    }
}
