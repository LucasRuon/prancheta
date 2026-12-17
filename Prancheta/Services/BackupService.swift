import Foundation
import SwiftData

// MARK: - Formato do arquivo

/// Conteúdo do `manifest.json` dentro do .zip de backup.
nonisolated struct BackupManifest: Codable, Sendable {
    var format = "prancheta-backup"
    var version = 1
    var exportedAt: Date
    var pinboards: [BackupPinboard]
    var items: [BackupItem]
}

nonisolated struct BackupPinboard: Codable, Sendable {
    var id: String
    var name: String
    var colorHex: String
    var createdAt: Date
}

nonisolated struct BackupItem: Codable, Sendable {
    var uuid: UUID
    var kind: String
    var text: String
    var title: String?
    var createdAt: Date
    var sourceAppBundleID: String?
    var sourceAppName: String?
    var isFavorite: Bool
    var pinboardIDs: [String]
    var linkTitle: String?
    var ocrText: String?
    var sensitiveKind: String?
    /// Caminhos relativos dos anexos dentro do .zip ("anexos/<uuid>-imagem").
    var imageFile: String?
    var rtfFile: String?
    var htmlFile: String?
    var linkImageFile: String?
}

/// Datas em ISO 8601 com milissegundos ("2026-12-14T19:58:03.412Z"). O
/// formato padrão do JSON guarda só segundos, e itens copiados no mesmo
/// segundo trocariam de ordem depois de importar.
nonisolated enum BackupDates {
    static func encode(_ date: Date, _ encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(date.formatted(.iso8601.year().month().day()
            .time(includingFractionalSeconds: true).timeZone(separator: .omitted)))
    }

    static func decode(_ decoder: Decoder) throws -> Date {
        let text = try decoder.singleValueContainer().decode(String.self)
        let withFraction = Date.ISO8601FormatStyle(includingFractionalSeconds: true)
        if let date = try? withFraction.parse(text) { return date }
        return try Date.ISO8601FormatStyle().parse(text)
    }
}

enum BackupError: LocalizedError {
    case zipFailed(String)
    case invalidFile

    var errorDescription: String? {
        switch self {
        case .zipFailed(let detail): String(localized: "Couldn't compress or extract the file (\(detail)).")
        case .invalidFile: String(localized: "This file is not a Prancheta backup.")
        }
    }
}

// MARK: - Exportar e importar

/// Exporta o histórico para um .zip e importa de volta.
///
/// O trabalho pesado (gravar arquivos, compactar) roda fora da main thread;
/// a leitura do banco fica na main, item por item, para a janela não travar.
enum BackupService {
    private static var context: ModelContext { Persistence.container.mainContext }

    struct ExportResult {
        let itemCount: Int
        let skippedSensitive: Int
        let bytes: Int64
    }

    struct ImportResult {
        let added: Int
        let alreadyPresent: Int
        let outsideRetention: Int
        /// Sensíveis que ficaram de fora porque a regra é "Não guardar".
        let skippedSensitive: Int
    }

    /// Andamento da importação, para a tela de Ajustes mostrar a barra e a %.
    enum ImportProgress: Equatable {
        /// Descompactando o .zip e lendo o manifest (o `ditto` não informa o andamento).
        case unpacking
        /// `done` de `total` itens do backup já processados.
        case importing(done: Int, total: Int)
    }

    // MARK: Exportar

    static func export(to destination: URL, includeSensitive: Bool) async throws -> ExportResult {
        let workFolder = FileManager.default.temporaryDirectory
            .appending(path: "Prancheta-export-\(UUID().uuidString)", directoryHint: .isDirectory)
        let root = workFolder.appending(path: "Prancheta Backup", directoryHint: .isDirectory)
        let attachments = root.appending(path: "anexos", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: attachments, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: workFolder) }

        let pinboards = (try? context.fetch(FetchDescriptor<Pinboard>(sortBy: [SortDescriptor(\.createdAt)]))) ?? []
        let pinboardIDs = Dictionary(uniqueKeysWithValues: pinboards.enumerated().map { ($1.persistentModelID, "p\($0)") })
        let backupPinboards = pinboards.map {
            BackupPinboard(id: pinboardIDs[$0.persistentModelID] ?? "", name: $0.name,
                           colorHex: $0.colorHex, createdAt: $0.createdAt)
        }

        let items = (try? context.fetch(FetchDescriptor<ClipItem>(sortBy: [SortDescriptor(\.createdAt)]))) ?? []
        var backupItems: [BackupItem] = []
        var skippedSensitive = 0

        for item in items {
            if item.sensitiveKind != nil && !includeSensitive {
                skippedSensitive += 1
                continue
            }
            let id = item.uuid.uuidString
            // Cada anexo é lido do banco aqui e gravado em disco fora da main thread.
            func save(_ data: Data?, _ suffix: String) async throws -> String? {
                guard let data else { return nil }
                let relative = "anexos/\(id)-\(suffix)"
                let url = root.appending(path: relative)
                try await Task.detached(priority: .utility) { try data.write(to: url) }.value
                return relative
            }

            backupItems.append(BackupItem(
                uuid: item.uuid, kind: item.kindRaw, text: item.text, title: item.title,
                createdAt: item.createdAt, sourceAppBundleID: item.sourceAppBundleID,
                sourceAppName: item.sourceAppName, isFavorite: item.isFavorite,
                pinboardIDs: item.pinboards.compactMap { pinboardIDs[$0.persistentModelID] },
                linkTitle: item.linkTitle, ocrText: item.ocrText, sensitiveKind: item.sensitiveKindRaw,
                imageFile: try await save(item.imageData, "imagem"),
                rtfFile: try await save(item.rtfData, "formatacao.rtf"),
                htmlFile: try await save(item.htmlData, "formatacao.html"),
                linkImageFile: try await save(item.linkImageData, "previa-link")
            ))
        }

        let manifest = BackupManifest(exportedAt: .now, pinboards: backupPinboards, items: backupItems)
        let manifestURL = root.appending(path: "manifest.json")
        try await Task.detached(priority: .utility) {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            encoder.dateEncodingStrategy = .custom(BackupDates.encode)
            try encoder.encode(manifest).write(to: manifestURL)
            try? FileManager.default.removeItem(at: destination)
            try runDitto(["-c", "-k", "--sequesterRsrc", "--keepParent", root.path, destination.path])
        }.value

        let size = (try? destination.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
        return ExportResult(itemCount: backupItems.count, skippedSensitive: skippedSensitive, bytes: Int64(size))
    }

    // MARK: Importar

    static func importBackup(from source: URL,
                             progress: ((ImportProgress) -> Void)? = nil) async throws -> ImportResult {
        progress?(.unpacking)
        let workFolder = FileManager.default.temporaryDirectory
            .appending(path: "Prancheta-import-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: workFolder) }

        // Descompacta e lê o manifest fora da main thread.
        let (root, manifest) = try await Task.detached(priority: .utility) { () throws -> (URL, BackupManifest) in
            try FileManager.default.createDirectory(at: workFolder, withIntermediateDirectories: true)
            try runDitto(["-x", "-k", source.path, workFolder.path])
            // Aceita também backups feitos quando o app se chamava Prancheta.
            let root = ["Prancheta Backup", "Prancheta Backup"]
                .map { workFolder.appending(path: $0, directoryHint: .isDirectory) }
                .first { FileManager.default.fileExists(atPath: $0.appending(path: "manifest.json").path) }
            guard let root, let data = try? Data(contentsOf: root.appending(path: "manifest.json")) else {
                throw BackupError.invalidFile
            }
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .custom(BackupDates.decode)
            guard let manifest = try? decoder.decode(BackupManifest.self, from: data),
                  ["prancheta-backup", "meupaste-backup"].contains(manifest.format) else { throw BackupError.invalidFile }
            return (root, manifest)
        }.value

        let total = manifest.items.count
        progress?(.importing(done: 0, total: total))

        // Pinboards: reaproveita os que têm o mesmo nome.
        let existingPinboards = (try? context.fetch(FetchDescriptor<Pinboard>())) ?? []
        var pinboardsByBackupID: [String: Pinboard] = [:]
        for backup in manifest.pinboards {
            if let match = existingPinboards.first(where: { $0.name == backup.name }) {
                pinboardsByBackupID[backup.id] = match
            } else {
                let pinboard = Pinboard(name: backup.name, colorHex: backup.colorHex)
                pinboard.createdAt = backup.createdAt
                context.insert(pinboard)
                pinboardsByBackupID[backup.id] = pinboard
            }
        }

        let existingIDs = Set(((try? context.fetch(FetchDescriptor<ClipItem>())) ?? []).map(\.uuid))
        let cutoff = AppSettings.retention.interval.map { Date.now.addingTimeInterval(-$0) }
        var added = 0, alreadyPresent = 0, outsideRetention = 0, skippedSensitive = 0
        let sensitiveAction = AppSettings.sensitiveAction

        for (index, backup) in manifest.items.enumerated() {
            // Também conta os itens que são pulados; a barra anda de qualquer jeito.
            if index % 20 == 0 { progress?(.importing(done: index, total: total)) }
            if existingIDs.contains(backup.uuid) {
                alreadyPresent += 1
                continue
            }
            // Itens antigos demais seriam apagados logo em seguida pelo
            // "Manter Histórico"; não entram (a não ser favoritos e fixados).
            let isKept = backup.isFavorite || !backup.pinboardIDs.isEmpty
            if let cutoff, backup.createdAt < cutoff, !isKept {
                outsideRetention += 1
                continue
            }

            // Link só se for mesmo um endereço da web: um backup adulterado
            // poderia trazer "file://" ou outro esquema para o "Abrir link".
            var kind = ClipKind(rawValue: backup.kind) ?? .text
            if kind == .link, !LinkSafety.isWebLink(backup.text) { kind = .text }

            // As regras de dados sensíveis valem também para o que é importado.
            var sensitive = backup.sensitiveKind.flatMap(SensitiveKind.init(rawValue:))
            if sensitive == nil, AppSettings.sensitiveDetection, kind == .text || kind == .link {
                sensitive = SensitiveDetector.detect(backup.text, categories: AppSettings.sensitiveCategories)
            }
            if sensitive != nil, sensitiveAction == .skip, !isKept {
                skippedSensitive += 1
                continue
            }

            func load(_ relative: String?) async -> Data? {
                // Só anexos que estão mesmo dentro do backup (ver BackupSafety).
                guard let relative, let url = BackupSafety.attachmentURL(relative, in: root) else { return nil }
                return await Task.detached(priority: .utility) { try? Data(contentsOf: url) }.value
            }

            let item = ClipItem(kind: kind, text: backup.text,
                                imageData: await load(backup.imageFile),
                                rtfData: await load(backup.rtfFile), htmlData: await load(backup.htmlFile),
                                sourceAppBundleID: backup.sourceAppBundleID, sourceAppName: backup.sourceAppName)
            item.uuid = backup.uuid
            item.title = backup.title
            item.createdAt = backup.createdAt
            item.isFavorite = backup.isFavorite
            item.linkTitle = backup.linkTitle
            item.linkImageData = await load(backup.linkImageFile)
            item.linkPreviewLoaded = backup.linkTitle != nil || item.linkImageData != nil
            item.ocrText = backup.ocrText
            item.ocrDone = backup.ocrText != nil
            item.sensitiveKindRaw = sensitive?.rawValue
            if sensitive != nil, sensitiveAction == .expire, !isKept {
                item.expiresAt = Date.now.addingTimeInterval(AppSettings.sensitiveExpiry)
            }
            item.recomputeByteSize()
            item.refreshSearchIndex()
            context.insert(item)
            item.pinboards = backup.pinboardIDs.compactMap { pinboardsByBackupID[$0] }
            added += 1

            if added % 100 == 0 { try? context.save() }
        }
        try? context.save()
        progress?(.importing(done: total, total: total))
        OCRService.shared.enqueuePending()
        return ImportResult(added: added, alreadyPresent: alreadyPresent, outsideRetention: outsideRetention,
                            skippedSensitive: skippedSensitive)
    }

    // MARK: Compactação

    /// `ditto` é a ferramenta do macOS que o Finder usa para criar e abrir .zip.
    nonisolated private static func runDitto(_ arguments: [String]) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        process.arguments = arguments
        let errors = Pipe()
        process.standardError = errors
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            let message = String(data: errors.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
            throw BackupError.zipFailed(message.trimmingCharacters(in: .whitespacesAndNewlines))
        }
    }
}
