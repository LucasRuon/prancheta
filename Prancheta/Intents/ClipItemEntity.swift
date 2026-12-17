import AppIntents
import AppKit
import CoreTransferable
import SwiftData
import UniformTypeIdentifiers

/// A history item as seen by Shortcuts: select an item
/// in an action, use its text in subsequent actions or drag its image.
struct ClipItemEntity: AppEntity, Transferable {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Prancheta Item"
    static let defaultQuery = ClipItemQuery()

    /// `ClipItem.uuid` as text.
    let id: String

    @Property(title: "Text")
    var text: String

    @Property(title: "Type")
    var kind: String

    @Property(title: "Name")
    var title: String?

    @Property(title: "Source App")
    var sourceApp: String?

    @Property(title: "Copied On")
    var createdAt: Date

    @Property(title: "In Favorites")
    var isFavorite: Bool

    var displayRepresentation: DisplayRepresentation {
        let name = title ?? Self.preview(of: text, kind: kind)
        return DisplayRepresentation(title: "\(name)", subtitle: "\(kind)")
    }

    @MainActor
    init(_ item: ClipItem) {
        id = item.uuid.uuidString
        text = item.text
        kind = item.kind.label
        title = item.title
        sourceApp = item.sourceAppName
        createdAt = item.createdAt
        isFavorite = item.isFavorite
    }

    static func preview(of text: String, kind: String) -> String {
        let line = text.split(whereSeparator: \.isNewline).first.map(String.init) ?? ""
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty { return kind }
        return trimmed.count > 60 ? String(trimmed.prefix(60)) + "…" : trimmed
    }

    // When the next action expects text or an image, Shortcuts converts automatically.
    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .png) { entity in
            guard let data = await ClipItemStore.imageData(forID: entity.id) else {
                throw ClipIntentError.notAnImage
            }
            return data
        }
        ProxyRepresentation(exporting: \.text)
    }
}

enum ClipIntentError: Error, CustomLocalizedStringResourceConvertible {
    case notAnImage, notFound, emptyText

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .notAnImage: "This item is not an image."
        case .notFound: "That item is no longer in Prancheta."
        case .emptyText: "The text is empty."
        }
    }
}

/// How Shortcuts finds items: recent ones as suggestions, or by text when searching.
struct ClipItemQuery: EntityStringQuery {
    func entities(for identifiers: [String]) async throws -> [ClipItemEntity] {
        await ClipItemStore.entities(withIDs: identifiers)
    }

    func suggestedEntities() async throws -> [ClipItemEntity] {
        await ClipItemStore.recent(limit: 20)
    }

    func entities(matching string: String) async throws -> [ClipItemEntity] {
        await ClipItemStore.search(string, limit: 20)
    }
}

/// Reads history for Shortcuts actions. Everything runs in the app process, on
/// the main thread, using the same database as the shelf.
///
/// Sensitive items (password, key, card, CPF, CNPJ) never leave through here:
/// any shortcut, including one downloaded from the internet, could read them.
@MainActor
enum ClipItemStore {
    private static var context: ModelContext { Persistence.container.mainContext }

    static func recent(limit: Int, kind: ClipKind? = nil) -> [ClipItemEntity] {
        var descriptor = FetchDescriptor<ClipItem>(predicate: #Predicate { $0.sensitiveKindRaw == nil },
                                                   sortBy: [SortDescriptor(\.createdAt, order: .reverse)])
        if let kind {
            let raw = kind.rawValue
            descriptor.predicate = #Predicate { $0.kindRaw == raw && $0.sensitiveKindRaw == nil }
        }
        descriptor.fetchLimit = limit
        return ((try? context.fetch(descriptor)) ?? []).map(ClipItemEntity.init)
    }

    /// Same search as the shelf: accepts `app:`, `tipo:`, `data:` and "exact phrases".
    static func search(_ text: String, limit: Int) -> [ClipItemEntity] {
        let query = SearchQuery.parse(text)
        let descriptor = FetchDescriptor<ClipItem>(predicate: #Predicate { $0.sensitiveKindRaw == nil },
                                                   sortBy: [SortDescriptor(\.createdAt, order: .reverse)])
        let all = (try? context.fetch(descriptor)) ?? []
        return all.lazy.filter(query.matches).prefix(limit).map(ClipItemEntity.init)
    }

    static func entities(withIDs ids: [String]) -> [ClipItemEntity] {
        ids.compactMap { item(withID: $0) }.map(ClipItemEntity.init)
    }

    static func item(withID id: String) -> ClipItem? {
        guard let uuid = UUID(uuidString: id) else { return nil }
        let descriptor = FetchDescriptor<ClipItem>(predicate: #Predicate { $0.uuid == uuid && $0.sensitiveKindRaw == nil })
        return try? context.fetch(descriptor).first
    }

    static func imageData(forID id: String) -> Data? {
        guard let item = item(withID: id), item.kind == .image, let data = item.imageData else { return nil }
        // Shortcuts expects PNG; stored HEIC images are converted.
        if data.starts(with: [0x89, 0x50, 0x4E, 0x47]) { return data }
        return NSBitmapImageRep(data: data)?.representation(using: .png, properties: [:])
    }
}
