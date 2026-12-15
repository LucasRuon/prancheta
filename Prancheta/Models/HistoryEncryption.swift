import AppKit
import CryptoKit
import Security
import SQLite3
import SwiftData

/// A chave que cifra o histórico, guardada nas Chaves do macOS.
///
/// Só a Prancheta tem acesso à chave sem pedir: outro programa que tentar
/// lê-la faz o macOS perguntar a você. Como o app é assinado sem certificado
/// da Apple, cada versão nova conta como outro programa, e o macOS pergunta
/// uma vez depois de atualizar (responda "Permitir Sempre").
///
/// Nunca cria uma chave nova por cima de um histórico já cifrado: o arquivo
/// `.chave-id`, ao lado do banco, guarda a identificação da chave em uso.
@MainActor
enum HistoryKey {
    /// Gravada uma vez, na thread principal, na abertura do app.
    nonisolated(unsafe) private static var cached: SymmetricKey?

    /// A chave em uso. Na primeira vez, lê das Chaves (ou cria, num histórico
    /// novo); isso acontece na abertura, em `AppDelegate`, na thread principal.
    nonisolated static var current: SymmetricKey {
        if let cached { return cached }
        guard Thread.isMainThread else { preconditionFailure("Chave do histórico lida fora da thread principal antes de carregar") }
        return MainActor.assumeIsolated {
            let key = loadOrCreate()
            cached = key
            return key
        }
    }

    private static let service = "com.lucasruon.Prancheta.historico"

    /// Um banco de teste (PRANCHETA_STORE_DIR) usa outra chave, para nunca
    /// tocar na do histórico real.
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

    // MARK: Carregar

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
                    // A chave das Chaves não é a que cifrou este histórico.
                    askToStartOver(message: "A chave da Prancheta nas Chaves não é a que protegeu este histórico.")
                    saveID(of: key)
                    return key
                }
                if savedID == nil { saveID(of: key) }
                return key

            case .notFound:
                if savedID != nil {
                    askToStartOver(message: "A chave que protege o histórico não foi encontrada nas Chaves.")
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
            kSecAttrDescription as String: "Cifra o histórico da Prancheta. Apagar esta chave torna o histórico ilegível.",
            kSecValueData as String: data,
        ]
        return SecItemAdd(attributes as CFDictionary, nil)
    }

    // MARK: Avisos

    private static func askToRetry(status: OSStatus, creating: Bool) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = creating
            ? "Não foi possível guardar a chave do histórico nas Chaves"
            : "A Prancheta precisa acessar a chave do histórico"
        let detail = SecCopyErrorMessageString(status, nil) as String? ?? "erro \(status)"
        alert.informativeText = creating
            ? "Sem a chave, o histórico não pode ser protegido. (\(detail))"
            : "O histórico é cifrado com uma chave guardada nas Chaves do macOS. Quando o macOS perguntar, digite a senha do Mac e escolha “Permitir Sempre”. (\(detail))"
        alert.addButton(withTitle: "Tentar de Novo")
        alert.addButton(withTitle: "Sair")
        NSApp.activate()
        if alert.runModal() != .alertFirstButtonReturn { exit(0) }
    }

    /// Histórico cifrado sem a chave certa: só dá para começar um novo
    /// (o antigo vai para o Lixo, para o caso de a chave reaparecer).
    private static func askToStartOver(message: String) {
        let alert = NSAlert()
        alert.alertStyle = .critical
        alert.messageText = message
        alert.informativeText = "Sem ela, o histórico atual não pode ser lido. Você pode sair e restaurar a chave (por exemplo, de um backup das Chaves) ou começar um histórico novo; o atual vai para o Lixo."
        alert.addButton(withTitle: "Sair")
        alert.addButton(withTitle: "Começar Histórico Novo")
        NSApp.activate()
        guard alert.runModal() == .alertSecondButtonReturn else { exit(0) }
        let manager = FileManager.default
        let names = ["Prancheta.store", "Prancheta.store-wal", "Prancheta.store-shm", ".Prancheta_SUPPORT",
                     ".chave-id", ".compactar-pendente"]
        for name in names {
            let url = Persistence.folder.appending(path: name)
            if manager.fileExists(atPath: url.path) { try? manager.trashItem(at: url, resultingItemURL: nil) }
        }
    }
}

/// Cifra o conteúdo guardado por versões anteriores, que estava em texto puro.
///
/// Roda na abertura, antes de o app começar a capturar, em lotes e num
/// contexto à parte (a memória das imagens é liberada a cada lote). Depois,
/// compacta o banco para não sobrar o texto antigo nas páginas livres do SQLite.
@MainActor
enum HistoryEncryption {
    /// Marca, na pasta do banco, de que falta compactar depois de cifrar.
    /// Fica junto do banco (e não nas preferências) para um banco de teste
    /// nunca marcar nada no histórico real.
    private static var vacuumMarker: URL { Persistence.folder.appending(path: ".compactar-pendente") }

    /// Conta os itens ainda em texto puro a cada abertura (leva milissegundos)
    /// e cifra os que houver.
    static func migrateIfNeeded() async {
        if await migrate() {
            FileManager.default.createFile(atPath: vacuumMarker.path, contents: nil)
        }
        if FileManager.default.fileExists(atPath: vacuumMarker.path), compactStore() {
            try? FileManager.default.removeItem(at: vacuumMarker)
        }
    }

    /// Devolve `true` se cifrou todos os itens pendentes (havendo algum).
    private static func migrate() async -> Bool {
        let pendingDescriptor = FetchDescriptor<ClipItem>(predicate: #Predicate { !$0.contentSealed })
        let total = (try? Persistence.container.mainContext.fetchCount(pendingDescriptor)) ?? 0
        guard total > 0 else { return false }

        let progress = total > 300 ? MigrationProgressWindow(total: total) : nil
        defer { progress?.close() }

        var done = 0
        while true {
            let context = ModelContext(Persistence.container)
            context.autosaveEnabled = false
            var descriptor = pendingDescriptor
            descriptor.fetchLimit = 100
            guard let batch = try? context.fetch(descriptor), !batch.isEmpty else { break }
            for item in batch { item.sealLegacyContent() }
            do { try context.save() } catch {
                NSLog("Prancheta: falha ao cifrar um lote do histórico: \(error)")
                return false // o que faltou fica para a próxima abertura
            }
            done += batch.count
            progress?.update(done)
            await Task.yield()
        }
        return true
    }

    /// VACUUM reescreve o banco só com as linhas atuais (já cifradas) e o
    /// checkpoint limpa o -wal. Devolve `false` se não conseguiu (tenta de novo depois).
    private static func compactStore() -> Bool {
        var db: OpaquePointer?
        let path = Persistence.folder.appending(path: "Prancheta.store").path
        guard sqlite3_open_v2(path, &db, SQLITE_OPEN_READWRITE, nil) == SQLITE_OK else {
            sqlite3_close(db)
            return false
        }
        defer { sqlite3_close(db) }
        sqlite3_busy_timeout(db, 5000)
        let vacuum = sqlite3_exec(db, "VACUUM", nil, nil, nil)
        sqlite3_exec(db, "PRAGMA wal_checkpoint(TRUNCATE)", nil, nil, nil)
        return vacuum == SQLITE_OK
    }
}

/// Janelinha de progresso da primeira abertura com histórico grande.
@MainActor
private final class MigrationProgressWindow {
    private let panel: NSPanel
    private let bar = NSProgressIndicator()
    private let total: Int

    init(total: Int) {
        self.total = total
        panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 360, height: 96),
                        styleMask: [.titled], backing: .buffered, defer: false)
        panel.title = "Prancheta"
        let label = NSTextField(labelWithString: "Protegendo o histórico com criptografia…")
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

    func close() { panel.orderOut(nil) }
}
