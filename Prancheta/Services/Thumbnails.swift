import AppKit
import ImageIO

/// Image thumbnails. Decoding the entire image on every card redraw
/// would slow down the panel, so cache a small version.
enum Thumbnails {
    private static let cache = NSCache<NSString, NSImage>()
    private static var sizes: [UUID: String] = [:]

    /// Thumbnail of the copied image.
    /// Check the cache before reading the image: reading `imageData` decrypts the entire image.
    static func image(for item: ClipItem) -> NSImage? {
        let key = item.uuid.uuidString
        if let cached = cache.object(forKey: key as NSString) { return cached }
        return thumbnail(of: item.imageData, key: key)
    }

    /// Thumbnail of a link preview.
    static func linkImage(for item: ClipItem) -> NSImage? {
        let key = item.uuid.uuidString + "-link"
        if let cached = cache.object(forKey: key as NSString) { return cached }
        return thumbnail(of: item.linkImageData, key: key)
    }

    /// Thumbnail of an image file on disk (copies from Finder).
    static func fileImage(at url: URL) -> NSImage? {
        guard ClipboardMonitor.isImageFile(url) else { return nil }
        if let cached = cache.object(forKey: url.path as NSString) { return cached }
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return thumbnail(from: source, key: url.path)
    }

    private static func thumbnail(of data: Data?, key: String) -> NSImage? {
        if let cached = cache.object(forKey: key as NSString) { return cached }
        guard let data, let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        return thumbnail(from: source, key: key)
    }

    private static func thumbnail(from source: CGImageSource, key: String) -> NSImage? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: 480,
            kCGImageSourceCreateThumbnailWithTransform: true,
        ]
        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        else { return nil }

        let image = NSImage(cgImage: cgImage, size: NSSize(width: cgImage.width, height: cgImage.height))
        cache.setObject(image, forKey: key as NSString)
        return image
    }

    /// "1920 × 1080", read from metadata without decoding the image.
    static func pixelSize(for item: ClipItem) -> String? {
        if let cached = sizes[item.uuid] { return cached }
        guard let data = item.imageData,
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int
        else { return nil }
        let text = "\(width) × \(height)"
        sizes[item.uuid] = text
        return text
    }

    /// Temporary PNG file of the image, used for sharing.
    static func temporaryFile(for item: ClipItem) -> URL? {
        guard let data = item.imageData else { return nil }
        let folder = FileManager.default.temporaryDirectory.appending(path: "Prancheta", directoryHint: .isDirectory)
        let url = folder.appending(path: String(localized: "Image \(String(item.uuid.uuidString.prefix(8)))") + ".png")
        if !FileManager.default.fileExists(atPath: url.path) {
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            guard (try? data.write(to: url)) != nil else { return nil }
        }
        return url
    }
}
