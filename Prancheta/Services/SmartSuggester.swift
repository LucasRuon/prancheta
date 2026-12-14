import AppKit
import CoreGraphics
import Foundation
import ScreenCaptureKit
import SwiftData

/// Sugestões do que colar: lê o texto da janela do app onde a pessoa vai colar
/// (captura da tela + Vision, tudo no Mac) e procura no histórico itens que
/// tenham a ver com ele. A captura vira texto e é descartada; nada é guardado.
final class SmartSuggester {
    static let shared = SmartSuggester()

    private var context: ModelContext { Persistence.container.mainContext }

    static var hasAccess: Bool { CGPreflightScreenCaptureAccess() }

    /// Pede o acesso à gravação de tela (o sistema mostra o aviso uma vez).
    static func requestAccess() {
        if !CGRequestScreenCaptureAccess() {
            // Já negado antes: só dá para liberar em Ajustes do Sistema.
            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
                NSWorkspace.shared.open(url)
            }
        }
    }

    /// Itens do histórico mais ligados ao que está na janela do app `pid`.
    func suggest(forProcess pid: pid_t, bundleID: String?) async -> [PersistentIdentifier] {
        guard let windowText = await Self.windowText(of: pid) else { return [] }
        return rank(windowText: windowText, targetBundleID: bundleID)
    }

    // MARK: - Ler a janela

    private nonisolated static func windowText(of pid: pid_t) async -> String? {
        guard let content = try? await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true) else {
            return nil
        }
        let candidates = content.windows.filter {
            $0.owningApplication?.processID == pid && $0.windowLayer == 0
                && $0.frame.width > 200 && $0.frame.height > 150
        }
        // A janela ativa; sem isso, a maior.
        guard let window = candidates.first(where: \.isActive)
                ?? candidates.max(by: { $0.frame.width * $0.frame.height < $1.frame.width * $1.frame.height })
        else { return nil }

        let configuration = SCStreamConfiguration()
        let scale: CGFloat = 2
        configuration.width = Int(min(window.frame.width * scale, 3200))
        configuration.height = Int(min(window.frame.height * scale, 2400))
        configuration.showsCursor = false

        let filter = SCContentFilter(desktopIndependentWindow: window)
        guard let image = try? await SCScreenshotManager.captureImage(contentFilter: filter, configuration: configuration)
        else { return nil }
        return TextRecognizer.recognize(cgImage: image)
    }

    // MARK: - Ordenar o histórico

    private func rank(windowText: String, targetBundleID: String?) -> [PersistentIdentifier] {
        let windowWords = Self.words(in: windowText)
        guard windowWords.count >= 3 else { return [] }
        let windowFolded = SearchQuery.fold(windowText)

        var descriptor = FetchDescriptor<ClipItem>(
            predicate: #Predicate { $0.sensitiveKindRaw == nil },
            sortBy: [SortDescriptor(\.createdAt, order: .reverse)])
        descriptor.fetchLimit = 1500
        guard let items = try? context.fetch(descriptor) else { return [] }

        let now = Date.now
        var scored: [(id: PersistentIdentifier, score: Double)] = []
        for item in items {
            let text = item.kind == .image ? (item.ocrText ?? "") : item.text
            let source = [item.title, String(text.prefix(1500)), item.linkTitle].compactMap { $0 }.joined(separator: " ")
            let itemWords = Self.words(in: source)
            guard !itemWords.isEmpty else { continue }

            var score = Double(itemWords.intersection(windowWords).count) / Double(itemWords.count).squareRoot()
            // Item curto que aparece inteiro na janela (um nome, um e-mail, um código).
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            if (3...60).contains(trimmed.count), windowFolded.contains(SearchQuery.fold(trimmed)) { score += 2 }
            guard score > 0 else { continue }

            if let targetBundleID, item.sourceAppBundleID == targetBundleID { score += 0.3 }
            let days = now.timeIntervalSince(item.createdAt) / 86_400
            score += 0.25 * exp(-days / 3)
            scored.append((item.persistentModelID, score))
        }
        return scored.sorted { $0.score > $1.score }.prefix(12).map(\.id)
    }

    /// Palavras de 4 letras ou mais, em minúsculas e sem acento.
    private nonisolated static func words(in text: String) -> Set<String> {
        Set(SearchQuery.fold(text)
            .split(whereSeparator: { !$0.isLetter && !$0.isNumber })
            .filter { $0.count >= 4 }
            .map(String.init))
    }
}
