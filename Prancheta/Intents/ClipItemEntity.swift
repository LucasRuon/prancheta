import AppIntents
import AppKit
import CoreTransferable
import SwiftData
import UniformTypeIdentifiers

/// Um item do histórico, como o app Atalhos enxerga: dá para escolher um item
/// numa ação, usar o texto dele nas ações seguintes ou arrastar a imagem.
struct ClipItemEntity: AppEntity, Transferable {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Item da Prancheta"
    static let defaultQuery = ClipItemQuery()

    /// `ClipItem.uuid` em texto.
    let id: String

    @Property(title: "Texto")
    var text: String

    @Property(title: "Tipo")
    var kind: String

    @Property(title: "Nome")
    var title: String?

    @Property(title: "App de Origem")
    var sourceApp: String?

    @Property(title: "Copiado em")
    var createdAt: Date

    @Property(title: "Favorito")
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

    // Quando a ação seguinte espera texto ou imagem, o Atalhos converte sozinho.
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
        case .notAnImage: "Este item não é uma imagem."
        case .notFound: "Esse item não está mais na Prancheta."
        case .emptyText: "O texto está vazio."
        }
    }
}

/// Como o Atalhos procura itens: os recentes como sugestão, por texto na busca.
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

/// Lê o histórico para as ações do Atalhos. Tudo roda no processo do app, na
/// thread principal, com o mesmo banco da barra.
///
/// Itens sensíveis (senha, chave, cartão, CPF, CNPJ) nunca saem por aqui:
/// qualquer atalho, inclusive um baixado da internet, poderia lê-los.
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

    /// Mesma busca da barra: aceita `app:`, `tipo:`, `data:` e "frase exata".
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
        // O Atalhos espera PNG; imagens HEIC guardadas são convertidas.
        if data.starts(with: [0x89, 0x50, 0x4E, 0x47]) { return data }
        return NSBitmapImageRep(data: data)?.representation(using: .png, properties: [:])
    }
}
