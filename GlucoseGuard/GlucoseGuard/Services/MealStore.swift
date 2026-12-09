import Foundation
import GlucoseCore

/// Keeps all meal data in one versioned JSON file inside the app's own storage. Nothing is sent anywhere.
@MainActor
final class MealStore {
    private let directory: URL
    private let fileURL: URL

    init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        directory = base.appendingPathComponent("GlucoseGuard", isDirectory: true)
        fileURL = directory.appendingPathComponent("store.json")
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    /// Never fails: a missing file gives an empty store; a damaged file is set aside (not deleted)
    /// and an empty store is returned, so the app can start and the file can still be inspected.
    func load() -> StoreLoadResult {
        guard let data = try? Data(contentsOf: fileURL) else {
            return StoreLoadResult(snapshot: StoreSnapshot(), skippedRecords: 0, wasCorrupted: false, isFromNewerVersion: false)
        }
        let result = StoreCoding.decode(data)
        if result.wasCorrupted {
            let stamp = Int(Date().timeIntervalSince1970)
            let backup = directory.appendingPathComponent("store.damaged-\(stamp).json")
            try? FileManager.default.moveItem(at: fileURL, to: backup)
        }
        return result
    }

    /// Writes to a temporary file and then replaces the old one, so an interrupted save cannot leave half a file.
    func save(_ snapshot: StoreSnapshot) throws {
        let data = try StoreCoding.encode(snapshot)
        try data.write(to: fileURL, options: .atomic)
    }
}
