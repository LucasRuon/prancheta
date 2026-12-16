import AppKit
import LinkPresentation
import SwiftData
import UniformTypeIdentifiers

/// Busca o título e a imagem de uma página (o mesmo recurso que o Mensagens
/// usa para mostrar prévias de links) e guarda no item.
final class LinkPreviewService {
    static let shared = LinkPreviewService()

    /// Itens com busca em andamento, para não buscar o mesmo link duas vezes.
    private var inFlight: [UUID: (url: URL, id: UUID)] = [:]
    private let fetch: (URL) async -> (String?, Data?)

    init(fetch: @escaping (URL) async -> (String?, Data?) = LinkPreviewService.metadata) {
        self.fetch = fetch
    }

    func invalidate(_ item: ClipItem) {
        inFlight[item.uuid] = nil
    }

    static func canApply(_ url: URL, to item: ClipItem) -> Bool {
        AppSettings.linkPreviews && item.kind == .link && item.sensitiveKind == nil && item.linkURL == url
    }

    @discardableResult
    func fetchIfNeeded(_ item: ClipItem) -> Task<Void, Never>? {
        guard item.kind == .link, !item.linkPreviewLoaded, let url = item.linkURL, Self.canApply(url, to: item),
              inFlight[item.uuid]?.url != url,
              LinkSafety.shouldFetchPreview(url)
        else { return nil }

        let uuid = item.uuid
        let request = UUID()
        inFlight[uuid] = (url, request)

        return Task {
            defer { if inFlight[uuid]?.id == request { inFlight[uuid] = nil } }
            guard inFlight[uuid]?.id == request, AppSettings.linkPreviews else { return }
            let (title, image) = await fetch(url)
            // Uma edição A → B → A reutiliza tanto a URL quanto o UUID do item.
            guard inFlight[uuid]?.id == request else { return }

            // Procura pelo uuid, e não por `persistentModelID`: o ID de um item ainda
            // não salvo é temporário (caso da importação de backup, que salva em
            // lotes) e `model(for:)` devolveria um objeto sem dados, derrubando o app
            // ao gravar. O item também pode ter sido apagado durante a espera.
            let context = Persistence.container.mainContext
            var descriptor = FetchDescriptor<ClipItem>(predicate: #Predicate { $0.uuid == uuid })
            descriptor.fetchLimit = 1
            guard let item = try? context.fetch(descriptor).first, Self.canApply(url, to: item) else { return }
            item.linkTitle = title
            item.linkImageData = image
            item.linkPreviewLoaded = true
            item.recomputeByteSize()
            item.refreshSearchIndex()
            try? context.save()
        }
    }

    private static func metadata(_ url: URL) async -> (String?, Data?) {
        let provider = LPMetadataProvider()
        provider.timeout = 10
        let metadata = try? await provider.startFetchingMetadata(for: url)
        let rawImage = await loadImageData(from: metadata?.imageProvider ?? metadata?.iconProvider)
        return (metadata?.title, rawImage.flatMap { ImageCompressor.thumbnailHEIC($0, maxPixels: 640) })
    }

    private static func loadImageData(from provider: NSItemProvider?) async -> Data? {
        guard let provider else { return nil }
        return await withCheckedContinuation { continuation in
            provider.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { data, _ in
                continuation.resume(returning: data)
            }
        }
    }
}
