import UIKit

/// Opens the CGM app (安耐糖) so it can sync, using either its URL scheme or a Shortcuts shortcut.
///
/// iOS does not list other apps' URL schemes, and `canOpenURL` only works for schemes declared in
/// Info.plist, so availability is tested by actually trying to open the URL.
@MainActor
enum CGMAppLauncher {
    static let defaultShortcutName = "打開安耐糖"

    /// "xxx" or "xxx://" → URL(xxx://). Returns nil for an empty or invalid scheme.
    static func schemeURL(_ scheme: String) -> URL? {
        var s = scheme.trimmingCharacters(in: .whitespacesAndNewlines)
        if let range = s.range(of: "://") { s = String(s[..<range.lowerBound]) }
        guard !s.isEmpty else { return nil }
        return URL(string: "\(s)://")
    }

    static func shortcutURL(_ name: String) -> URL? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let encoded = trimmed.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) else { return nil }
        return URL(string: "shortcuts://run-shortcut?name=\(encoded)")
    }

    /// True if iOS accepted the URL (the other app, or Shortcuts, was opened).
    static func open(_ url: URL?) async -> Bool {
        guard let url else { return false }
        return await UIApplication.shared.open(url)
    }

    /// URL scheme first (if configured), then the shortcut. Returns the method that worked.
    static func openCGMApp(scheme: String, shortcutName: String) async -> Method? {
        if await open(schemeURL(scheme)) { return .urlScheme }
        if await open(shortcutURL(shortcutName)) { return .shortcut }
        return nil
    }

    enum Method: String {
        case urlScheme, shortcut

        var displayName: String {
            switch self {
            case .urlScheme: return "URL Scheme"
            case .shortcut: return "捷徑"
            }
        }
    }
}
