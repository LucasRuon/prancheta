import Foundation

/// Rules for reading a backup without trusting its contents.
///
/// Foundation only, with nothing from the app: testable in isolation.
nonisolated enum BackupSafety {
    /// Largest accepted attachment: an image (up to 25 MB at capture) with some headroom.
    static let maxAttachmentBytes = 32 * 1024 * 1024

    /// An attachment file, only if it really is inside the backup folder.
    ///
    /// `manifest.json` says where each attachment is. A tampered backup could
    /// point outside ("../../.ssh/id_rsa") or include a symbolic link to
    /// a file on the Mac, causing that file's contents to enter history.
    /// Only accept "anexos/<name>", a regular file (not a link) of reasonable size.
    static func attachmentURL(_ relative: String, in root: URL) -> URL? {
        let parts = relative.split(separator: "/", omittingEmptySubsequences: false)
        guard parts.count == 2, parts[0] == "anexos",
              let name = parts.last, !name.isEmpty, name != ".", name != "..",
              !name.contains("\\"), !name.contains("\0")
        else { return nil }

        let folder = root.appending(path: "anexos", directoryHint: .isDirectory)
        let url = folder.appending(path: String(name), directoryHint: .notDirectory)

        // lstat: inspect the file itself without following symbolic links.
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: url.path),
              attributes[.type] as? FileAttributeType == .typeRegular,
              let size = attributes[.size] as? Int, size <= maxAttachmentBytes
        else { return nil }

        // The "anexos" folder must not be a link elsewhere either.
        let realRoot = root.resolvingSymlinksInPath().standardizedFileURL.path
        let realFile = url.resolvingSymlinksInPath().standardizedFileURL.path
        guard realFile.hasPrefix(realRoot.hasSuffix("/") ? realRoot : realRoot + "/") else { return nil }
        return url
    }
}
