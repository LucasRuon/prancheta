import AppKit
import LinkPresentation
import SwiftData
import UniformTypeIdentifiers

/// Busca o título e a imagem de uma página (o mesmo recurso que o Mensagens
/// usa para mostrar prévias de links) e guarda no item.
final class LinkPreviewService {
    static let shared = LinkPreviewService()

    /// Itens com busca em andamento, para não buscar o mesmo link duas vezes.
    private var inFlight: Set<UUID> = []

    func fetchIfNeeded(_ item: ClipItem) {
        guard AppSettings.linkPreviews, item.kind == .link, !item.linkPreviewLoaded,
              !inFlight.contains(item.uuid), let url = item.linkURL,
              LinkSafety.shouldFetchPreview(url)
        else { return }

        let uuid = item.uuid
        let id = item.persistentModelID
        inFlight.insert(uuid)

        Task {
            defer { inFlight.remove(uuid) }

            let provider = LPMetadataProvider()
            provider.timeout = 10
            let metadata = try? await provider.startFetchingMetadata(for: url)
            // Prefere a imagem de destaque da página; se não houver, o ícone do site.
            let rawImage = await Self.loadImageData(from: metadata?.imageProvider ?? metadata?.iconProvider)
            let image = rawImage.flatMap { ImageCompressor.thumbnailHEIC($0, maxPixels: 640) }

            let context = Persistence.container.mainContext
            guard let item = context.model(for: id) as? ClipItem else { return }
            item.linkTitle = metadata?.title
            item.linkImageData = image
            item.linkPreviewLoaded = true
            item.recomputeByteSize()
            item.refreshSearchIndex()
            try? context.save()
        }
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
