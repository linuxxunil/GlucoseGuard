import SwiftUI

@main
struct GlucoseGuardApp: App {
    @State private var model = ProbeModel()

    var body: some Scene {
        WindowGroup {
            TabView {
                ProbeView(model: model)
                    .tabItem { Label("目前", systemImage: "drop.fill") }
                DiagnosticsView(model: model)
                    .tabItem { Label("診斷", systemImage: "waveform.path.ecg") }
                ProbeSettingsView(model: model)
                    .tabItem { Label("設定", systemImage: "gearshape") }
            }
        }
    }
}
