import AppKit
import CryptoKit
import Security
import SQLite3
import SwiftData

/// The history encryption key, stored in the macOS Keychain.
///
/// Only Prancheta can access the key without asking: another program trying
/// to read it makes macOS ask you. macOS recognizes the app by its
/// signature: with the stable "Prancheta Code Signing" certificate
/// (scripts/create-certificate.sh), new versions have direct access; with
/// ad-hoc signing, each version counts as another program and
/// macOS asks once (choose "Always Allow").
///
/// Never create a new key over an already encrypted history: the file
/// `.chave-id`, beside the database, stores the identifier of the key in use.
@MainActor
enum HistoryKey {
    /// Written once, on the main thread, at app launch.
    nonisolated(unsafe) private static var cached: SymmetricKey?

    /// The active key. On first use, read from Keychain (or create for a new
    /// history); this happens at launch, in `AppDelegate`, on the main thread.
    nonisolated static var current: SymmetricKey {
        if let cached { return cached }
        guard Thread.isMainThread else { preconditionFailure("History key read off the main thread before it was loaded") }
        return MainActor.assumeIsolated {
            let key = loadOrCreate()
            cached = key
            return key
        }
    }

    private static let service = "com.lucasruon.Prancheta.historico"

    /// A test database (PRANCHETA_STORE_DIR) uses a different key, so it never
    /// touches the real history's key.
    private static var account: String {
        guard let custom = ProcessInfo.processInfo.environment["PRANCHETA_STORE_DIR"], !custom.isEmpty else {
            return "chave"
        }
        let digest = SHA256.hash(data: Data(Persistence.folder.standardizedFileURL.path.utf8))
        return "chave-teste-" + digest.prefix(8).map { String(format: "%02x", $0) }.joined()
    }

    private static var idFile: URL { Persistence.folder.appending(path: ".chave-id") }

    private static var savedID: String? {
        (try? String(contentsOf: idFile, encoding: .utf8))?.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func saveID(of key: SymmetricKey) {
        try? FileManager.default.createDirectory(at: Persistence.folder, withIntermediateDirectories: true)
        try? Data(Sealer.keyID(key).utf8).write(to: idFile, options: .atomic)
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: idFile.path)
    }

    // MARK: Load

    private enum ReadResult {
        case found(SymmetricKey)
        case notFound
        case failed(OSStatus)
    }

    private static func loadOrCreate() -> SymmetricKey {
        while true {
            switch read() {
            case .found(let key):
                if let saved = savedID, saved != Sealer.keyID(key) {
                    // The Keychain key is not the one that encrypted this history.
                    askToStartOver(message: String(localized: "The Prancheta key in Keychain is not the one that protected this history."))
                    saveID(of: key)
                    return key
                }
                if savedID == nil { saveID(of: key) }
                return key

            case .notFound:
                // The .chave-id file may be missing (copied without hidden files); the
                // database also indicates whether encrypted content exists.
                if savedID != nil || storeHasSealedContent() {
                    askToStartOver(message: String(localized: "The key that protects the history was not found in Keychain."))
                }
                let key = SymmetricKey(size: .bits256)
                let status = store(key)
                guard status == errSecSuccess else {
                    askToRetry(status: status, creating: true)
                    continue
                }
                saveID(of: key)
                return key

            case .failed(let status):
                askToRetry(status: status, creating: false)
            }
        }
    }

    /// Read SQLite directly (SwiftData has not opened the database yet).
    private static func storeHasSealedContent() -> Bool {
        let path = Persistence.folder.appending(path: "Prancheta.store").path
        guard FileManager.default.fileExists(atPath: path) else { return false }
        var db: OpaquePointer?
        guard sqlite3_open_v2(path, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK else {
            sqlite3_close(db)
            return false
        }
        defer { sqlite3_close(db) }
        var statement: OpaquePointer?
        // The column only exists starting with this version; without it, nothing was encrypted.
        guard sqlite3_prepare_v2(db, "SELECT 1 FROM ZCLIPITEM WHERE ZCONTENTSEALED = 1 LIMIT 1", -1, &statement, nil) == SQLITE_OK
        else { return false }
        defer { sqlite3_finalize(statement) }
        return sqlite3_step(statement) == SQLITE_ROW
    }

    private static func read() -> ReadResult {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        switch status {
        case errSecSuccess:
            guard let data = result as? Data, data.count == 32 else { return .failed(errSecDecode) }
            return .found(SymmetricKey(data: data))
        case errSecItemNotFound:
            return .notFound
        default:
            return .failed(status)
        }
    }

    private static func store(_ key: SymmetricKey) -> OSStatus {
        let data = key.withUnsafeBytes { Data($0) }
        let attributes: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecAttrLabel as String: "Prancheta: chave do histórico",
            kSecAttrDescription as String: String(localized: "Encrypts the Prancheta history. Deleting this key makes the history unreadable."),
            kSecValueData as String: data,
        ]
        return SecItemAdd(attributes as CFDictionary, nil)
    }

    // MARK: Alerts

    private static func askToRetry(status: OSStatus, creating: Bool) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = creating
            ? String(localized: "Couldn't save the history key in Keychain")
            : String(localized: "Prancheta needs to access the history key")
        let detail = SecCopyErrorMessageString(status, nil) as String? ?? String(localized: "error \(status)")
        alert.informativeText = creating
            ? String(localized: "Without the key, the history can't be protected. (\(detail))")
            : String(localized: "The history is encrypted with a key kept in the macOS Keychain. When macOS asks, type your Mac password and choose “Always Allow”. (\(detail))")
        alert.addButton(withTitle: String(localized: "Try Again"))
        alert.addButton(withTitle: String(localized: "Quit"))
        NSApp.activate()
        if alert.runModal() != .alertFirstButtonReturn { exit(0) }
    }

    /// Encrypted history without the right key: the only option is to start a new one
    /// (the old one goes to the Trash, in case the key reappears).
    private static func askToStartOver(message: String) {
        let alert = NSAlert()
        alert.alertStyle = .critical
        alert.messageText = message
        alert.informativeText = String(localized: "Without it, the current history can't be read. You can quit and restore the key (for example, from a Keychain backup) or start a new history; the current one goes to the Trash.")
        alert.addButton(withTitle: String(localized: "Quit"))
        alert.addButton(withTitle: String(localized: "Start New History"))
        NSApp.activate()
        guard alert.runModal() == .alertSecondButtonReturn else { exit(0) }
        let manager = FileManager.default
        let names = ["Prancheta.store", "Prancheta.store-wal", "Prancheta.store-shm", ".Prancheta_SUPPORT",
                     ".chave-id", ".compactar-pendente"]
        for name in names {
            let url = Persistence.folder.appending(path: name)
            guard manager.fileExists(atPath: url.path) else { continue }
            do {
                try manager.trashItem(at: url, resultingItemURL: nil)
            } catch {
                // Continuing with the old database in place would record the new key as
                // its own, silently leaving the old items empty.
                let failure = NSAlert()
                failure.alertStyle = .critical
                failure.messageText = String(localized: "Couldn't move the old history to the Trash")
                failure.informativeText = String(localized: "Move the folder \(Persistence.folder.path) somewhere else and open Prancheta again. (\(error.localizedDescription))")
                failure.addButton(withTitle: String(localized: "Quit"))
                failure.runModal()
                exit(1)
            }
        }
    }
}

/// Encrypt content stored as plaintext by earlier versions.
///
/// Run at launch, before the app starts capturing, in batches and in a
/// separate context (image memory is released after each batch). Then,
/// compact the database so old text does not remain in SQLite's free pages.
@MainActor
enum HistoryEncryption {
    /// Marker in the database folder indicating compaction is needed after encryption.
    /// Stored beside the database (rather than in preferences) so a test database
    /// never marks anything in the real history.
    private static var vacuumMarker: URL { Persistence.folder.appending(path: ".compactar-pendente") }

    /// Count remaining plaintext items at each launch (takes milliseconds)
    /// and encrypt any that exist.
    static func migrateIfNeeded() async {
        let pendingDescriptor = FetchDescriptor<ClipItem>(predicate: #Predicate { !$0.contentSealed })
        let total = (try? Persistence.container.mainContext.fetchCount(pendingDescriptor)) ?? 0
        let progress = total > 300 ? MigrationProgressWindow(total: total) : nil
        defer { progress?.close() }

        if total > 0 {
            // Write the marker first: if the app quits midway, compaction still happens later.
            FileManager.default.createFile(atPath: vacuumMarker.path, contents: nil)
            await migrate(pendingDescriptor, total: total, progress: progress)
        }
        if FileManager.default.fileExists(atPath: vacuumMarker.path) {
            progress?.showCompacting()
            await Task.yield()
            if compactStore() { try? FileManager.default.removeItem(at: vacuumMarker) }
        }
    }

    private static func migrate(_ pendingDescriptor: FetchDescriptor<ClipItem>, total: Int,
                                progress: MigrationProgressWindow?) async {

        var done = 0
        while true {
            let context = ModelContext(Persistence.container)
            context.autosaveEnabled = false
            var descriptor = pendingDescriptor
            descriptor.fetchLimit = 50 // old PNG images can be 25 MB each
            guard let batch = try? context.fetch(descriptor), !batch.isEmpty else { break }
            for item in batch { item.sealLegacyContent() }
            do { try context.save() } catch {
                NSLog("Prancheta: failed to encrypt a batch of the history: \(error)")
                return // any remaining work waits for the next launch
            }
            done += batch.count
            progress?.update(done)
            await Task.yield()
        }
    }

    /// VACUUM rewrites the database with only current (encrypted) rows, and
    /// checkpoint clears the -wal. Returns `false` on failure (retries later).
    private static func compactStore() -> Bool {
        var db: OpaquePointer?
        let path = Persistence.folder.appending(path: "Prancheta.store").path
        guard sqlite3_open_v2(path, &db, SQLITE_OPEN_READWRITE, nil) == SQLITE_OK else {
            sqlite3_close(db)
            return false
        }
        defer { sqlite3_close(db) }
        sqlite3_busy_timeout(db, 5000)
        guard sqlite3_exec(db, "VACUUM", nil, nil, nil) == SQLITE_OK else { return false }
        // Checkpoint returns "busy" in the first column if it could not flush all of the -wal.
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, "PRAGMA wal_checkpoint(TRUNCATE)", -1, &statement, nil) == SQLITE_OK else { return false }
        defer { sqlite3_finalize(statement) }
        return sqlite3_step(statement) == SQLITE_ROW && sqlite3_column_int(statement, 0) == 0
    }
}

/// Small progress window for the first launch with a large history.
@MainActor
private final class MigrationProgressWindow {
    private let panel: NSPanel
    private let bar = NSProgressIndicator()
    private let label = NSTextField(labelWithString: String(localized: "Protecting the history with encryption…"))
    private let total: Int

    init(total: Int) {
        self.total = total
        panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 360, height: 96),
                        styleMask: [.titled], backing: .buffered, defer: false)
        panel.title = "Prancheta"
        bar.isIndeterminate = false
        bar.minValue = 0
        bar.maxValue = Double(total)
        let stack = NSStackView(views: [label, bar])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.edgeInsets = NSEdgeInsets(top: 20, left: 20, bottom: 20, right: 20)
        bar.widthAnchor.constraint(equalToConstant: 320).isActive = true
        panel.contentView = stack
        panel.center()
        panel.level = .floating
        NSApp.activate()
        panel.makeKeyAndOrderFront(nil)
    }

    func update(_ done: Int) {
        bar.doubleValue = Double(min(done, total))
        bar.displayIfNeeded()
    }

    func showCompacting() {
        label.stringValue = String(localized: "Compacting the database…")
        bar.isIndeterminate = true
        bar.startAnimation(nil)
        panel.displayIfNeeded()
    }

    func close() { panel.orderOut(nil) }
}
