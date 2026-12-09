import UIKit

/// Stores meal photos as compressed JPEG files inside the app's own storage.
final class PhotoStore {
    private let directory: URL
    private let thumbnails = NSCache<NSString, UIImage>()

    /// Longest side of a stored photo, in pixels.
    private let maxDimension: CGFloat = 1600
    private let quality: CGFloat = 0.7

    init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        directory = base.appendingPathComponent("GlucoseGuard/Photos", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    /// Compresses and saves the image; returns the file name to keep in the meal record.
    func save(_ image: UIImage) throws -> String {
        let scaled = Self.scaled(image, maxDimension: maxDimension)
        guard let data = scaled.jpegData(compressionQuality: quality) else {
            throw CocoaError(.fileWriteUnknown)
        }
        let name = UUID().uuidString + ".jpg"
        try data.write(to: directory.appendingPathComponent(name), options: .atomic)
        return name
    }

    func load(_ name: String) -> UIImage? {
        UIImage(contentsOfFile: directory.appendingPathComponent(name).path)
    }

    func thumbnail(_ name: String, side: CGFloat = 96) -> UIImage? {
        let key = "\(name)-\(Int(side))" as NSString
        if let cached = thumbnails.object(forKey: key) { return cached }
        guard let image = load(name) else { return nil }
        let thumb = Self.scaled(image, maxDimension: side * 2)
        thumbnails.setObject(thumb, forKey: key)
        return thumb
    }

    func delete(_ name: String) {
        try? FileManager.default.removeItem(at: directory.appendingPathComponent(name))
    }

    private static func scaled(_ image: UIImage, maxDimension: CGFloat) -> UIImage {
        let size = image.size
        let longest = max(size.width, size.height)
        guard longest > maxDimension, longest > 0 else { return image }
        let ratio = maxDimension / longest
        let target = CGSize(width: (size.width * ratio).rounded(), height: (size.height * ratio).rounded())
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        return UIGraphicsImageRenderer(size: target, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: target))
        }
    }
}
