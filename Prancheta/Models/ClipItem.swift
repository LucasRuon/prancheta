import Foundation
import SwiftData

/// Tipos de conteúdo que a Prancheta reconhece.
enum ClipKind: String {
    case text, link, image, file

    var label: String {
        switch self {
        case .text: "Texto"
        case .link: "Link"
        case .image: "Imagem"
        case .file: "Arquivo"
        }
    }
}

/// Um item copiado. `@Model` faz o SwiftData salvar essa classe no banco.
@Model
final class ClipItem {
    var uuid: UUID = UUID()
    /// O tipo fica guardado como texto (`ClipKind.rawValue`) para facilitar buscas no banco.
    var kindRaw: String = ClipKind.text.rawValue
    /// Texto, URL ou caminhos de arquivos (um por linha), conforme o tipo.
    var text: String = ""
    /// Imagens grandes ficam num arquivo separado do banco (`externalStorage`).
    @Attribute(.externalStorage) var imageData: Data?
    /// Nome dado pelo usuário em "Renomear". `nil` mostra o tipo ("Texto", "Link"...).
    var title: String?
    var createdAt: Date = Date.now
    var sourceAppBundleID: String?
    var sourceAppName: String?
    var isFavorite: Bool = false
    /// Um item pode estar em vários pinboards, e um pinboard tem vários itens.
    @Relationship(inverse: \Pinboard.items) var pinboards: [Pinboard] = []

    /// Formatação original do texto (negrito, cores, links...). Colar normal
    /// devolve a formatação; "Colar como Texto Sem Formatação" usa só `text`.
    @Attribute(.externalStorage) var rtfData: Data?
    @Attribute(.externalStorage) var htmlData: Data?

    /// Prévia de links (título e imagem da página), buscada na internet.
    var linkTitle: String?
    @Attribute(.externalStorage) var linkImageData: Data?
    var linkPreviewLoaded: Bool = false

    /// Bytes ocupados pelos anexos (imagem, formatação, prévia do link).
    /// Guardado à parte para somar o espaço sem carregar as imagens.
    var byteSize: Int = 0

    /// Tipo de dado sensível detectado (senha, cartão, CPF...); `nil` = comum.
    var sensitiveKindRaw: String?
    /// Quando o item se apaga sozinho (dados sensíveis no modo "apagar depois").
    var expiresAt: Date?

    /// Texto reconhecido na imagem (OCR), usado na busca.
    var ocrText: String?
    var ocrDone: Bool = false

    /// Índice de busca: texto, nome, app, título do link e OCR juntos, em
    /// minúsculas e sem acento. Atualize com `refreshSearchIndex()` sempre que
    /// um desses campos mudar.
    var searchIndex: String = ""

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
    }

    var kind: ClipKind { ClipKind(rawValue: kindRaw) ?? .text }

    var sensitiveKind: SensitiveKind? { sensitiveKindRaw.flatMap(SensitiveKind.init(rawValue:)) }

    func refreshSearchIndex() {
        searchIndex = SearchQuery.buildIndex([text, title, sourceAppName, linkTitle, ocrText])
    }

    func recomputeByteSize() {
        byteSize = (imageData?.count ?? 0) + (rtfData?.count ?? 0)
            + (htmlData?.count ?? 0) + (linkImageData?.count ?? 0)
    }

    var fileURLs: [URL] {
        text.split(separator: "\n").map { URL(fileURLWithPath: String($0)) }
    }

    var linkURL: URL? {
        URL(string: text.trimmingCharacters(in: .whitespacesAndNewlines))
    }
}
