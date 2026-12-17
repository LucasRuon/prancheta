import CryptoKit
import Foundation
import SwiftData

/// Tipos de conteúdo que a Prancheta reconhece.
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

/// Um item copiado. `@Model` faz o SwiftData salvar essa classe no banco.
///
/// O conteúdo (texto, nome, imagem, formatação, prévia e OCR) fica cifrado no banco com a chave de `HistoryKey`. Os campos guardados têm
/// o sufixo `Store`; o resto do app usa os nomes de sempre (`text`,
/// `imageData`...), que cifram ao gravar e decifram ao ler. Data, tipo, app de
/// origem e marcações ficam abertos para ordenar e filtrar no banco.
@Model
final class ClipItem {
    var uuid: UUID = UUID()
    /// O tipo fica guardado como texto (`ClipKind.rawValue`) para facilitar buscas no banco.
    var kindRaw: String = ClipKind.text.rawValue
    /// Texto, URL ou caminhos de arquivos (um por linha), conforme o tipo. Cifrado.
    @Attribute(originalName: "text") var textStore: String = ""
    /// Imagens grandes ficam num arquivo separado do banco (`externalStorage`). Cifrado.
    @Attribute(.externalStorage, originalName: "imageData") var imageStore: Data?
    /// Nome dado pelo usuário em "Renomear". Cifrado.
    @Attribute(originalName: "title") var titleStore: String?
    var createdAt: Date = Date.now
    var sourceAppBundleID: String?
    var sourceAppName: String?
    var isFavorite: Bool = false
    /// Um item pode estar em vários pinboards, e um pinboard tem vários itens.
    @Relationship(inverse: \Pinboard.items) var pinboards: [Pinboard] = []

    /// Formatação original do texto (negrito, cores, links...). Cifrada.
    @Attribute(.externalStorage, originalName: "rtfData") var rtfStore: Data?
    @Attribute(.externalStorage, originalName: "htmlData") var htmlStore: Data?

    /// Prévia de links (título e imagem da página), buscada na internet. Cifrada.
    @Attribute(originalName: "linkTitle") var linkTitleStore: String?
    @Attribute(.externalStorage, originalName: "linkImageData") var linkImageStore: Data?
    var linkPreviewLoaded: Bool = false

    /// Bytes ocupados pelos anexos (imagem, formatação, prévia do link).
    /// Guardado à parte para somar o espaço sem carregar as imagens.
    var byteSize: Int = 0

    /// Tipo de dado sensível detectado (senha, cartão, CPF...); `nil` = comum.
    var sensitiveKindRaw: String?
    /// Quando o item se apaga sozinho (dados sensíveis no modo "apagar depois").
    var expiresAt: Date?

    /// Texto reconhecido na imagem (OCR), usado na busca. Cifrado.
    @Attribute(originalName: "ocrText") var ocrTextStore: String?
    var ocrDone: Bool = false

    /// Impressão digital do texto (HMAC), para achar repetidos sem decifrar.
    var contentHash: String = ""
    /// `true` quando todo o conteúdo já está cifrado (itens de versões
    /// anteriores começam em `false` até a migração passar).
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

    // MARK: Conteúdo (cifra ao gravar, decifra ao ler)

    private static var key: SymmetricKey { HistoryKey.current }

    private static func open(_ stored: String) -> String { Sealer.open(stored, key: key) ?? "" }
    private static func open(_ stored: String?) -> String? { stored.map { open($0) } }
    private static func seal(_ text: String) -> String { Sealer.seal(text, key: key) }
    private static func open(_ stored: Data?) -> Data? { stored.flatMap { Sealer.open($0, key: key) } }
    private static func seal(_ data: Data?) -> Data? { data.map { Sealer.seal($0, key: key) } }

    /// Textos já decifrados dos itens em uso (os cards leem `text` várias
    /// vezes a cada desenho). O sistema esvazia sob pressão de memória.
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

    // MARK: Índice de busca (só em memória)

    /// Índices montados, porque a busca lê todos a cada letra digitada. Não
    /// vão para o banco: seriam uma segunda cópia de todo o texto. São
    /// montados aos poucos depois da abertura (`warmSearchIndexes`).
    /// O SwiftData só é usado na thread principal neste app.
    nonisolated(unsafe) private static var searchIndexCache: [UUID: String] = [:]

    /// Texto, nome, app, título do link e OCR juntos, em minúsculas e sem acento.
    var searchIndex: String {
        if let cached = Self.searchIndexCache[uuid] { return cached }
        let index = SearchQuery.buildIndex([text, title, sourceAppName, linkTitle, ocrText])
        Self.searchIndexCache[uuid] = index
        return index
    }

    /// Chame quando o app de origem mudar (os outros campos já chamam sozinhos).
    func refreshSearchIndex() {
        Self.searchIndexCache[uuid] = nil
    }

    /// Esquece o índice dos itens apagados.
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

    /// Cifra o que uma versão anterior gravou em texto puro (ver `HistoryEncryption`).
    ///
    /// Só roda em itens com `contentSealed == false`, cujo conteúdo é todo
    /// texto puro: por isso lê os campos guardados direto, sem olhar a marca
    /// (um texto antigo que comece com "enc1:" não pode ser tomado por cifrado).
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

    /// Conta pelo que está guardado (cifrado), sem decifrar as imagens.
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
