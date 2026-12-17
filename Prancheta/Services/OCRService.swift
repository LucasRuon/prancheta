import Foundation
import SwiftData
import Vision

/// Read text from an image with Vision (the same engine as macOS
/// "Live Text"). Runs on the Mac itself; nothing is sent to the internet.
nonisolated enum TextRecognizer {
    static func recognize(imageData: Data?, fileURL: URL?) -> String? {
        let handler: VNImageRequestHandler
        if let imageData {
            handler = VNImageRequestHandler(data: imageData)
        } else if let fileURL {
            handler = VNImageRequestHandler(url: fileURL)
        } else {
            return nil
        }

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

/// Queue for recognizing text in history images, one at a time, in the
/// background at low priority (to avoid taxing the Mac).
final class OCRService {
    static let shared = OCRService()

    private var queue: [UUID] = []
    private var isRunning = false
    /// Recognized results not yet applied to items.
    ///
    /// Changing an item (even without saving) makes the shelf list reload all
    /// database items on the main thread (1.4 s for 16,000 items). With 2,000
    /// images queued, applying results one by one left the app frozen for hours.
    /// Results therefore wait in memory and are applied to items in batches.
    private var results: [(uuid: UUID, text: String?)] = []
    private static let batchSize = 25
    private var context: ModelContext { Persistence.container.mainContext }

    /// Copied images and image files (copies from Finder).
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

    /// Queue images that have not been read yet (newest first).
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

        // Look up by uuid: the item may have been deleted while waiting in the queue.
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
            // Apply after each batch, and also when the queue empties.
            if results.count >= Self.batchSize || queue.isEmpty { flush() }
            isRunning = false
            runNext()
        }
    }

    /// Apply recognized results to items in a single save (also
    /// called when the app quits).
    func flush() {
        guard !results.isEmpty else { return }
        let batch = results
        results = []
        for (uuid, text) in batch {
            guard let item = fetchItem(uuid) else { continue }
            // Screenshot with a password, key or card: recognized text is not saved
            // (or searchable). The image stays in history.
            item.ocrText = text.flatMap { Self.containsSensitive($0) ? nil : $0 }
            item.ocrDone = true
            item.refreshSearchIndex()
        }
        try? context.save()
    }

    private static func containsSensitive(_ text: String) -> Bool {
        guard AppSettings.sensitiveDetection else { return false }
        var categories = AppSettings.sensitiveCategories
        // "Looks like a password" would cause too many false positives in code and screen captures.
        categories.passwords = false
        if categories.tokens, SensitiveDetector.containsKnownSecret(text) { return true }
        // Line by line: a screenshot often has the data alone on a line.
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

