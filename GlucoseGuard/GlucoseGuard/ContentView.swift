import SwiftUI
import GlucoseCore

/// Temporary screen that proves the app builds and links GlucoseCore.
/// Replaced by the probe screens in later tasks.
struct ContentView: View {
    private let sample = GlucoseReading(date: .now, mgdl: 108, source: "示範")

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "drop.fill")
                .font(.largeTitle)
                .foregroundStyle(.red)
            Text("守護血糖")
                .font(.title.bold())
            Text("GlucoseCore 連結成功：\(GlucoseUnit.mgdl.format(sample.mgdl)) mg/dL = \(GlucoseUnit.mmol.format(sample.mgdl)) mmol/L")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .padding()
    }
}

#Preview {
    ContentView()
}
