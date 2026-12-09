import AppIntents
import Observation

/// Set by the shortcut and read by the root view, so "拍餐" can go straight to the camera
/// even when the app was not running.
@MainActor
@Observable
final class CaptureRouter {
    static let shared = CaptureRouter()
    var pending = false
    private init() {}
}

/// Shortcut / Siri / Back Tap entry: opens the app on the meal capture screen.
struct OpenCaptureIntent: AppIntent {
    static let title: LocalizedStringResource = "拍餐"
    static let description = IntentDescription("開啟糖心並直接進入拍餐畫面。")
    static let openAppWhenRun: Bool = true

    @MainActor
    func perform() async throws -> some IntentResult {
        CaptureRouter.shared.pending = true
        return .result()
    }
}

struct GlucoseGuardShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: OpenCaptureIntent(),
            phrases: ["用 \(.applicationName) 拍餐"],
            shortTitle: "拍餐",
            systemImageName: "camera"
        )
    }
}
