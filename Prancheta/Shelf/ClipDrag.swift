import AppKit
import ImageIO
import UniformTypeIdentifiers

/// O que um card leva consigo quando é arrastado para outro app.
///
/// Cada provedor oferece mais de um formato, do mais rico para o mais simples,
/// e o app de destino escolhe o melhor que entende:
/// - texto: RTF e HTML (se houver) e depois o texto simples;
/// - link: o link de verdade (vira link no Safari, Mail, Notas…) e o texto;
/// - imagem: o arquivo com o nome certo (soltar no Finder ou no Slack cria o
///   arquivo) e a imagem em si;
/// - arquivo: o arquivo e, para campos de texto e Terminal, o caminho.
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

    /// Vários textos e links arrastados juntos: um texto só, um por linha.
    /// Com imagens ou arquivos na seleção, só o card arrastado vai (`nil`).
    static func combinedTextProvider(for items: [ClipItem]) -> NSItemProvider? {
        guard items.count > 1, items.allSatisfy({ $0.kind == .text || $0.kind == .link }) else { return nil }
        let provider = NSItemProvider()
        provider.registerObject(items.map(\.text).joined(separator: "\n") as NSString, visibility: .all)
        return provider
    }

    // MARK: Texto e link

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

    // MARK: Imagem

    private static func imageProvider(for item: ClipItem) -> NSItemProvider {
        guard let data = item.imageData, let image = NSImage(data: data) else { return NSItemProvider() }
        let provider = NSItemProvider()

        // O arquivo, com o formato em que está guardado (HEIC ou PNG).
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
        // A imagem em si, para quem não aceita arquivo (editores, Notas…).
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

    /// "Nome do item.ext", sem barras nem caracteres que o Finder recusa.
    static func fileName(for item: ClipItem, fallback: String, type: UTType) -> String {
        let raw = (item.title ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let cleaned = raw.replacingOccurrences(of: "[/:\\\\]", with: "-", options: .regularExpression)
        let base = cleaned.isEmpty ? fallback : String(cleaned.prefix(80))
        let ext = type.preferredFilenameExtension ?? "png"
        return base.lowercased().hasSuffix("." + ext) ? base : "\(base).\(ext)"
    }

    // MARK: Arquivos

    private static func fileProvider(for item: ClipItem) -> NSItemProvider {
        let urls = item.fileURLs
        let existing = urls.filter { FileManager.default.fileExists(atPath: $0.path) }
        // Só dá para levar um arquivo por arraste; os outros seguem pelo caminho.
        guard let first = existing.first, let provider = NSItemProvider(contentsOf: first) else {
            // Arquivo apagado ou movido: leva só o caminho, para não soltar nada vazio.
            let provider = NSItemProvider()
            provider.registerObject(item.text as NSString, visibility: .all)
            return provider
        }
        provider.registerObject(urls.map(\.path).joined(separator: "\n") as NSString, visibility: .all)
        return provider
    }
}
