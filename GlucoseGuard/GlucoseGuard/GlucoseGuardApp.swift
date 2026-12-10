import SwiftUI

@main
struct GlucoseGuardApp: App {
    @State private var probe: ProbeModel
    @State private var meals: MealModel

    init() {
        let probeModel = ProbeModel()
        _probe = State(initialValue: probeModel)
        _meals = State(initialValue: MealModel(probe: probeModel))
    }

    var body: some Scene {
        WindowGroup {
            RootView(probe: probe, meals: meals)
        }
    }
}

/// Asks the capture sheet to open, optionally for a past time (filling in a missed meal).
struct CaptureRequest: Identifiable {
    let id = UUID()
    var startWithCamera: Bool
    var time: Date?
}

struct RootView: View {
    let probe: ProbeModel
    let meals: MealModel

    @Environment(\.scenePhase) private var scenePhase
    @State private var selection = 0
    @State private var capture: CaptureRequest?
    private let router = CaptureRouter.shared

    var body: some View {
        TabView(selection: $selection) {
            ProbeView(model: probe)
                .tabItem { Label("目前", systemImage: "drop.fill") }
                .tag(0)
            MealListView(model: meals) { capture = $0 }
                .tabItem { Label("餐點", systemImage: "fork.knife") }
                .tag(1)
            LongActingLogView(model: meals)
                .tabItem { Label("長效", systemImage: "moon.stars") }
                .tag(2)
            SettingsHomeView(probe: probe, meals: meals)
                .tabItem { Label("設定", systemImage: "gearshape") }
                .tag(3)
        }
        .sheet(item: $capture) { request in
            MealCaptureView(model: meals, startWithCamera: request.startWithCamera, initialTime: request.time)
        }
        .task {
            consumeShortcutRequest()
            await meals.refreshContext()
        }
        .onChange(of: router.pending) { _, _ in consumeShortcutRequest() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                consumeShortcutRequest()
                Task { await meals.refreshContext() }
            }
        }
    }

    /// The "拍餐" shortcut sets a flag; open the capture screen once and clear it.
    private func consumeShortcutRequest() {
        guard router.pending else { return }
        router.pending = false
        selection = 1
        capture = CaptureRequest(startWithCamera: true, time: nil)
    }
}
