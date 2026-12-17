import CryptoKit
import Foundation
import SwiftData

/// Content types recognized by Prancheta.
enum ClipKind: String {
    case text, link, image, file

    var label: String {
        switch self {
        case .text: String(localized: "Text")
        case .link: String(localized: "Link")
        case .image: String(localized: "Image")
        case .file: String(localized: "File")
        }
    }
}

/// A copied item. `@Model` makes SwiftData save this class in the database.
///
/// Content (text, name, image, formatting, preview and OCR) is encrypted in the database with the `HistoryKey` key. Stored fields have
/// the `Store` suffix; the rest of the app uses the usual names (`text`,
/// `imageData`...), which encrypt on write and decrypt on read. Date, type, source
/// app and tags remain unencrypted for sorting and filtering in the database.
@Model
final class ClipItem {
    var uuid: UUID = UUID()
    /// The type is stored as text (`ClipKind.rawValue`) to simplify database searches.
    var kindRaw: String = ClipKind.text.rawValue
    /// Text, URL or file paths (one per line), depending on the type. Encrypted.
    @Attribute(originalName: "text") var textStore: String = ""
    /// Large images live in a file separate from the database (`externalStorage`). Encrypted.
    @Attribute(.externalStorage, originalName: "imageData") var imageStore: Data?
    /// Name assigned by the user through "Rename". Encrypted.
    @Attribute(originalName: "title") var titleStore: String?
    var createdAt: Date = Date.now
    var sourceAppBundleID: String?
    var sourceAppName: String?
    var isFavorite: Bool = false
    /// An item can belong to several pinboards, and a pinboard has several items.
    @Relationship(inverse: \Pinboard.items) var pinboards: [Pinboard] = []

    /// Original text formatting (bold, colors, links...). Encrypted.
    @Attribute(.externalStorage, originalName: "rtfData") var rtfStore: Data?
    @Attribute(.externalStorage, originalName: "htmlData") var htmlStore: Data?

    /// Link preview (page title and image), fetched from the internet. Encrypted.
    @Attribute(originalName: "linkTitle") var linkTitleStore: String?
    @Attribute(.externalStorage, originalName: "linkImageData") var linkImageStore: Data?
    var linkPreviewLoaded: Bool = false

    /// Bytes used by attachments (image, formatting, link preview).
    /// Stored separately to total the space without loading images.
    var byteSize: Int = 0

    /// Detected sensitive data type (password, card, CPF...); `nil` = ordinary.
    var sensitiveKindRaw: String?
    /// When the item deletes itself (sensitive data in "delete later" mode).
    var expiresAt: Date?

    /// Text recognized in the image (OCR), used for search. Encrypted.
    @Attribute(originalName: "ocrText") var ocrTextStore: String?
    var ocrDone: Bool = false

    /// Text fingerprint (HMAC), for finding duplicates without decrypting.
    var contentHash: String = ""
    /// `true` when all content is encrypted (items from earlier
    /// versions start as `false` until migration runs).
    var contentSealed: Bool = false

    init(kind: ClipKind, text: String, imageData: Data? = nil,
         rtfData: Data? = nil, htmlData: Data? = nil,
         sourceAppBundleID: String?, sourceAppName: String?) {
        self.kindRaw = kind.rawValue
        self.text = text
        self.imageData = imageData
        self.rtfData = rtfData
        self.htmlData = htmlData
        self.sourceAppBundleID = sourceAppBundleID
        self.sourceAppName = sourceAppName
        self.contentSealed = true
    }

    // MARK: Content (encrypt on write, decrypt on read)

    private static var key: SymmetricKey { HistoryKey.current }

    private static func open(_ stored: String) -> String { Sealer.open(stored, key: key) ?? "" }
    private static func open(_ stored: String?) -> String? { stored.map { open($0) } }
    private static func seal(_ text: String) -> String { Sealer.seal(text, key: key) }
    private static func open(_ stored: Data?) -> Data? { stored.flatMap { Sealer.open($0, key: key) } }
    private static func seal(_ data: Data?) -> Data? { data.map { Sealer.seal($0, key: key) } }

    /// Decrypted text of items in use (cards read `text` several
    /// times per draw). The system clears it under memory pressure.
    nonisolated(unsafe) private static let textCache: NSCache<NSUUID, NSString> = {
        let cache = NSCache<NSUUID, NSString>()
        cache.countLimit = 2000
        return cache
    }()

    var text: String {
        get {
            let key = uuid as NSUUID
            if let cached = Self.textCache.object(forKey: key) { return cached as String }
            let plain = Self.open(textStore)
            Self.textCache.setObject(plain as NSString, forKey: key)
            return plain
        }
        set {
            Self.textCache.removeObject(forKey: uuid as NSUUID)
            textStore = Self.seal(newValue)
            contentHash = newValue.isEmpty ? "" : Sealer.fingerprint(newValue, key: Self.key)
            refreshSearchIndex()
        }
    }

    var title: String? {
        get { Self.open(titleStore) }
        set { titleStore = newValue.map(Self.seal); refreshSearchIndex() }
    }

    var linkTitle: String? {
        get { Self.open(linkTitleStore) }
        set { linkTitleStore = newValue.map(Self.seal); refreshSearchIndex() }
    }

    var ocrText: String? {
        get { Self.open(ocrTextStore) }
        set { ocrTextStore = newValue.map(Self.seal); refreshSearchIndex() }
    }

    // MARK: Search index (in memory only)

    /// Prebuilt indexes, since search reads them all on every keystroke. They are
    /// not stored in the database: that would duplicate all the text. They are
    /// built gradually after launch (`warmSearchIndexes`).
    /// This app only uses SwiftData on the main thread.
    nonisolated(unsafe) private static var searchIndexCache: [UUID: String] = [:]

    /// Text, name, app, link title and OCR combined, lowercased and accent-free.
    var searchIndex: String {
        if let cached = Self.searchIndexCache[uuid] { return cached }
        let index = SearchQuery.buildIndex([text, title, sourceAppName, linkTitle, ocrText])
        Self.searchIndexCache[uuid] = index
        return index
    }

    /// Call when the source app changes (other fields already call this themselves).
    func refreshSearchIndex() {
        Self.searchIndexCache[uuid] = nil
    }

    /// Forget the indexes of deleted items.
    static func forgetSearchIndexes(except alive: Set<UUID>) {
        searchIndexCache = searchIndexCache.filter { alive.contains($0.key) }
    }

    var imageData: Data? {
        get { Self.open(imageStore) }
        set { imageStore = Self.seal(newValue) }
    }

    var rtfData: Data? {
        get { Self.open(rtfStore) }
        set { rtfStore = Self.seal(newValue) }
    }

    var htmlData: Data? {
        get { Self.open(htmlStore) }
        set { htmlStore = Self.seal(newValue) }
    }

    var linkImageData: Data? {
        get { Self.open(linkImageStore) }
        set { linkImageStore = Self.seal(newValue) }
    }

    /// Encrypt plaintext stored by an earlier version (see `HistoryEncryption`).
    ///
    /// Only runs on items with `contentSealed == false`, whose content is all
    /// plaintext: therefore reads stored fields directly without checking the marker
    /// (old text starting with "enc1:" must not be mistaken for encrypted text).
    func sealLegacyContent() {
        guard !contentSealed else { return }
        text = textStore
        if let stored = titleStore { title = stored }
        if let stored = linkTitleStore { linkTitle = stored }
        if let stored = ocrTextStore { ocrText = stored }
        if let stored = imageStore { imageData = stored }
        if let stored = rtfStore { rtfData = stored }
        if let stored = htmlStore { htmlData = stored }
        if let stored = linkImageStore { linkImageData = stored }
        recomputeByteSize()
        contentSealed = true
    }

    var kind: ClipKind { ClipKind(rawValue: kindRaw) ?? .text }

    var sensitiveKind: SensitiveKind? { sensitiveKindRaw.flatMap(SensitiveKind.init(rawValue:)) }

    /// Count stored (encrypted) bytes without decrypting images.
    func recomputeByteSize() {
        byteSize = (imageStore?.count ?? 0) + (rtfStore?.count ?? 0)
            + (htmlStore?.count ?? 0) + (linkImageStore?.count ?? 0)
    }

    var fileURLs: [URL] {
        text.split(separator: "\n").map { URL(fileURLWithPath: String($0)) }
    }

    var linkURL: URL? {
        URL(string: text.trimmingCharacters(in: .whitespacesAndNewlines))
    }
}
