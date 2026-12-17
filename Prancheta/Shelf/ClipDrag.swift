import AppKit
import ImageIO
import UniformTypeIdentifiers

/// What a card carries when dragged to another app.
///
/// Each provider offers multiple formats, richest to simplest,
/// and the destination app chooses the best one it understands:
/// - text: RTF and HTML (if available), then plain text;
/// - link: the actual link (becomes a link in Safari, Mail, Notes…) and text;
/// - image: the file with the correct name (dropping into Finder or Slack creates
///   the file) and the image itself;
/// - file: the file and, for text fields and Terminal, its path.
@MainActor
enum ClipDrag {
    static func provider(for item: ClipItem) -> NSItemProvider {
        switch item.kind {
        case .text: textProvider(for: item)
        case .link: linkProvider(for: item)
        case .image: imageProvider(for: item)
        case .file: fileProvider(for: item)
        }
    }

    /// Several texts and links dragged together: one text block, one per line.
    /// With images or files selected, only the dragged card is included (`nil`).
    static func combinedTextProvider(for items: [ClipItem]) -> NSItemProvider? {
        guard items.count > 1, items.allSatisfy({ $0.kind == .text || $0.kind == .link }) else { return nil }
        let provider = NSItemProvider()
        provider.registerObject(items.map(\.text).joined(separator: "\n") as NSString, visibility: .all)
        return provider
    }

    // MARK: Text and link

    private static func textProvider(for item: ClipItem) -> NSItemProvider {
        let provider = NSItemProvider()
        if !AppSettings.alwaysPlainText {
            register(item.rtfData, as: .rtf, in: provider)
            register(item.htmlData, as: .html, in: provider)
        }
        provider.registerObject(item.text as NSString, visibility: .all)
        return provider
    }

    private static func linkProvider(for item: ClipItem) -> NSItemProvider {
        let provider = NSItemProvider()
        if let url = item.linkURL, url.scheme != nil {
            provider.registerObject(url as NSURL, visibility: .all)
            if let title = item.linkTitle ?? item.title { provider.suggestedName = title }
        }
        provider.registerObject(item.text as NSString, visibility: .all)
        return provider
    }

    private static func register(_ data: Data?, as type: UTType, in provider: NSItemProvider) {
        guard let data else { return }
        provider.registerDataRepresentation(forTypeIdentifier: type.identifier, visibility: .all) { completion in
            completion(data, nil)
            return nil
        }
    }

    // MARK: Image

    private static func imageProvider(for item: ClipItem) -> NSItemProvider {
        guard let data = item.imageData, let image = NSImage(data: data) else { return NSItemProvider() }
        let provider = NSItemProvider()

        // The file, in its stored format (HEIC or PNG).
        let type = imageType(of: data)
        let name = fileName(for: item, fallback: String(localized: "Image"), type: type)
        provider.suggestedName = (name as NSString).deletingPathExtension
        provider.registerFileRepresentation(forTypeIdentifier: type.identifier, fileOptions: [],
                                            visibility: .all) { completion in
            do {
                let folder = FileManager.default.temporaryDirectory
                    .appending(path: "Prancheta-arrastar-\(UUID().uuidString)", directoryHint: .isDirectory)
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                let file = folder.appending(path: name)
                try data.write(to: file)
                completion(file, false, nil)
            } catch {
                completion(nil, false, error)
            }
            return nil
        }
        // The image itself, for targets that do not accept files (editors, Notes…).
        provider.registerObject(image, visibility: .all)
        return provider
    }

    static func imageType(of data: Data) -> UTType {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let id = CGImageSourceGetType(source) as String?,
              let type = UTType(id), type.conforms(to: .image)
        else { return .png }
        return type
    }

    /// "Item name.ext", without slashes or characters Finder rejects.
    static func fileName(for item: ClipItem, fallback: String, type: UTType) -> String {
        let raw = (item.title ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let cleaned = raw.replacingOccurrences(of: "[/:\\\\]", with: "-", options: .regularExpression)
        let base = cleaned.isEmpty ? fallback : String(cleaned.prefix(80))
        let ext = type.preferredFilenameExtension ?? "png"
        return base.lowercased().hasSuffix("." + ext) ? base : "\(base).\(ext)"
    }

    // MARK: Files

    private static func fileProvider(for item: ClipItem) -> NSItemProvider {
        let urls = item.fileURLs
        let existing = urls.filter { FileManager.default.fileExists(atPath: $0.path) }
        // Only one file can be carried per drag; others are included as paths.
        guard let first = existing.first, let provider = NSItemProvider(contentsOf: first) else {
            // Deleted or moved file: carry only the path, to avoid dropping empty content.
            let provider = NSItemProvider()
            provider.registerObject(item.text as NSString, visibility: .all)
            return provider
        }
        provider.registerObject(urls.map(\.path).joined(separator: "\n") as NSString, visibility: .all)
        return provider
    }
}
