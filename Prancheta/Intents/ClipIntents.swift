import AppIntents
import AppKit

/// Itens mais recentes do histórico.
struct RecentClipsIntent: AppIntent {
    static let title: LocalizedStringResource = "Obter Itens Recentes da Prancheta"
    static let description = IntentDescription("Devolve os últimos itens copiados, do mais novo para o mais antigo.",
                                               categoryName: "Histórico")

    @Parameter(title: "Quantidade", default: 5, inclusiveRange: (1, 50))
    var count: Int

    @Parameter(title: "Só do tipo")
    var kind: ClipKindOption?

    static var parameterSummary: some ParameterSummary {
        Summary("Obter \(\.$count) itens recentes da Prancheta") {
            \.$kind
        }
    }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<[ClipItemEntity]> {
        .result(value: ClipItemStore.recent(limit: count, kind: kind?.clipKind))
    }
}

/// Busca no histórico, com os mesmos filtros da barra.
struct SearchClipsIntent: AppIntent {
    static let title: LocalizedStringResource = "Buscar na Prancheta"
    static let description = IntentDescription(
        "Procura no histórico. Aceita os filtros da barra: app:slack, tipo:imagem, data:hoje, \"frase exata\".",
        categoryName: "Histórico")

    @Parameter(title: "Busca")
    var query: String

    @Parameter(title: "Limite", default: 10, inclusiveRange: (1, 100))
    var limit: Int

    static var parameterSummary: some ParameterSummary {
        Summary("Buscar \(\.$query) na Prancheta") {
            \.$limit
        }
    }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<[ClipItemEntity]> {
        .result(value: ClipItemStore.search(query, limit: limit))
    }
}

/// Põe um item do histórico na área de transferência (sem colar).
struct CopyClipIntent: AppIntent {
    static let title: LocalizedStringResource = "Copiar Item da Prancheta"
    static let description = IntentDescription("Copia um item do histórico para a área de transferência.",
                                               categoryName: "Histórico")

    @Parameter(title: "Item")
    var item: ClipItemEntity

    @Parameter(title: "Sem formatação", default: false)
    var plainText: Bool

    static var parameterSummary: some ParameterSummary {
        Summary("Copiar \(\.$item) da Prancheta") {
            \.$plainText
        }
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        guard let found = ClipItemStore.item(withID: item.id) else { throw ClipIntentError.notFound }
        PasteService.copy(found, plainText: plainText)
        try? Persistence.container.mainContext.save()
        SoundEffects.play()
        return .result()
    }
}

/// Guarda um texto no histórico sem passar pela área de transferência.
struct SaveTextIntent: AppIntent {
    static let title: LocalizedStringResource = "Salvar Texto na Prancheta"
    static let description = IntentDescription(
        "Adiciona um texto ao histórico sem mexer no que está na área de transferência.",
        categoryName: "Histórico")

    @Parameter(title: "Texto")
    var text: String

    static var parameterSummary: some ParameterSummary {
        Summary("Salvar \(\.$text) na Prancheta")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<ClipItemEntity> {
        guard let item = PanelController.shared.createTextItem(text) else { throw ClipIntentError.emptyText }
        return .result(value: ClipItemEntity(item))
    }
}

/// Abre a barra do histórico.
struct OpenShelfIntent: AppIntent {
    static let title: LocalizedStringResource = "Abrir o Histórico da Prancheta"
    static let description = IntentDescription("Abre a barra com o histórico, como o atalho do teclado.",
                                               categoryName: "Histórico")

    @MainActor
    func perform() async throws -> some IntentResult {
        PanelController.shared.show()
        return .result()
    }
}

/// Tipos de item, para filtrar no Atalhos.
enum ClipKindOption: String, AppEnum {
    case text, link, image, file

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Tipo de Item"
    static let caseDisplayRepresentations: [ClipKindOption: DisplayRepresentation] = [
        .text: "Texto", .link: "Link", .image: "Imagem", .file: "Arquivo",
    ]

    var clipKind: ClipKind {
        switch self {
        case .text: .text
        case .link: .link
        case .image: .image
        case .file: .file
        }
    }
}

/// Aparece no app Atalhos, no Spotlight e para a Siri sem precisar configurar.
struct PranchetaShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: OpenShelfIntent(),
                    phrases: ["Abrir o histórico da \(.applicationName)", "Abrir a \(.applicationName)"],
                    shortTitle: "Abrir Histórico", systemImageName: "clipboard")
        AppShortcut(intent: RecentClipsIntent(),
                    phrases: ["Itens recentes da \(.applicationName)"],
                    shortTitle: "Itens Recentes", systemImageName: "clock")
        AppShortcut(intent: SaveTextIntent(),
                    phrases: ["Salvar texto na \(.applicationName)"],
                    shortTitle: "Salvar Texto", systemImageName: "square.and.arrow.down")
    }
}
