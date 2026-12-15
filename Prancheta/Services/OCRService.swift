import Foundation
import SwiftData
import Vision

/// Lê o texto de uma imagem com o Vision (o mesmo motor do "Texto ao Vivo"
/// do macOS). Roda no próprio Mac; nada é enviado para a internet.
nonisolated enum TextRecognizer {
    static func recognize(cgImage: CGImage) -> String? {
        recognize(handler: VNImageRequestHandler(cgImage: cgImage))
    }

    static func recognize(imageData: Data?, fileURL: URL?) -> String? {
        let handler: VNImageRequestHandler
        if let imageData {
            handler = VNImageRequestHandler(data: imageData)
        } else if let fileURL {
            handler = VNImageRequestHandler(url: fileURL)
        } else {
            return nil
        }
        return recognize(handler: handler)
    }

    private static func recognize(handler: VNImageRequestHandler) -> String? {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        request.recognitionLanguages = ["pt-BR", "en-US"]

        do {
            try handler.perform([request])
        } catch {
            return nil
        }
        let lines = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }
        let text = lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? nil : text
    }
}

/// Fila que reconhece o texto das imagens do histórico, uma por vez, em
/// segundo plano e com prioridade baixa (para não pesar no Mac).
final class OCRService {
    static let shared = OCRService()

    private var queue: [UUID] = []
    private var isRunning = false
    /// Resultados lidos e ainda não aplicados aos itens.
    ///
    /// Alterar um item (mesmo sem salvar) faz a lista da barra recarregar todos
    /// os itens do banco, na thread principal (1,4 s com 16 mil itens). Com 2 mil
    /// imagens na fila, aplicar uma por vez deixava o app travado por horas.
    /// Por isso o resultado espera na memória e vai para os itens em lotes.
    private var results: [(uuid: UUID, text: String?)] = []
    private static let batchSize = 25
    private var context: ModelContext { Persistence.container.mainContext }

    /// Imagens copiadas e arquivos de imagem (cópias do Finder).
    static func canRecognize(_ item: ClipItem) -> Bool {
        switch item.kind {
        case .image: return true
        case .file:
            let urls = item.fileURLs
            return urls.count == 1 && ClipboardMonitor.isImageFile(urls[0])
        case .text, .link: return false
        }
    }

    func enqueue(_ item: ClipItem) {
        guard AppSettings.ocrEnabled, !item.ocrDone, Self.canRecognize(item),
              !queue.contains(item.uuid) else { return }
        queue.append(item.uuid)
        runNext()
    }

    /// Coloca na fila as imagens que ainda não foram lidas (as mais recentes primeiro).
    func enqueuePending() {
        guard AppSettings.ocrEnabled else { return }
        let image = ClipKind.image.rawValue
        let file = ClipKind.file.rawValue
        let descriptor = FetchDescriptor<ClipItem>(predicate: #Predicate {
                                                       !$0.ocrDone && ($0.kindRaw == image || $0.kindRaw == file) },
                                                   sortBy: [SortDescriptor(\.createdAt, order: .reverse)])
        for item in (try? context.fetch(descriptor)) ?? [] {
            enqueue(item)
        }
    }

    private func runNext() {
        guard !isRunning, !queue.isEmpty else { return }
        isRunning = true
        let uuid = queue.removeFirst()

        // Busca pelo uuid: o item pode ter sido apagado enquanto esperava na fila.
        guard let item = fetchItem(uuid), !item.ocrDone else {
            isRunning = false
            runNext()
            return
        }
        let imageData = item.kind == .image ? item.imageData : nil
        let fileURL = item.kind == .file ? item.fileURLs.first : nil

        Task {
            let text = await Task.detached(priority: .utility) {
                TextRecognizer.recognize(imageData: imageData, fileURL: fileURL)
            }.value

            results.append((uuid, text))
            // Aplica a cada lote, e também quando a fila esvazia.
            if results.count >= Self.batchSize || queue.isEmpty { flush() }
            isRunning = false
            runNext()
        }
    }

    /// Aplica os resultados lidos aos itens, com uma gravação só (também
    /// chamado ao encerrar o app).
    func flush() {
        guard !results.isEmpty else { return }
        let batch = results
        results = []
        for (uuid, text) in batch {
            guard let item = fetchItem(uuid) else { continue }
            // Print com senha, chave ou cartão: o texto lido não fica guardado
            // (nem pesquisável). A imagem continua no histórico.
            item.ocrText = text.flatMap { Self.containsSensitive($0) ? nil : $0 }
            item.ocrDone = true
            item.refreshSearchIndex()
        }
        try? context.save()
    }

    private static func containsSensitive(_ text: String) -> Bool {
        guard AppSettings.sensitiveDetection else { return false }
        var categories = AppSettings.sensitiveCategories
        // "Parece senha" daria falso positivo demais em prints de código e telas.
        categories.passwords = false
        if categories.tokens, SensitiveDetector.containsKnownSecret(text) { return true }
        // Linha por linha: um print costuma ter o dado sozinho numa linha.
        return text.split(whereSeparator: \.isNewline).contains {
            SensitiveDetector.detect(String($0), categories: categories) != nil
        }
    }

    private func fetchItem(_ uuid: UUID) -> ClipItem? {
        var descriptor = FetchDescriptor<ClipItem>(predicate: #Predicate { $0.uuid == uuid })
        descriptor.fetchLimit = 1
        return try? context.fetch(descriptor).first
    }
}

