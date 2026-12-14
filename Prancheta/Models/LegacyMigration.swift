import Foundation

/// Traz os dados da época em que o app se chamava MeuPaste.
///
/// Roda uma vez, na primeira abertura da Prancheta, antes de o banco ser aberto:
/// - move o histórico de ~/Library/Application Support/MeuPaste para .../Prancheta;
/// - copia as configurações do domínio antigo (com.lucasruon.MeuPaste).
enum LegacyMigration {
    private static let oldBundleID = "com.lucasruon.MeuPaste"
    private static let doneKey = "migratedFromMeuPaste"

    static func run() {
        guard ProcessInfo.processInfo.environment["PRANCHETA_STORE_DIR"] == nil else { return }
        moveDataFolder()
        copySettings()
    }

    /// Move o banco e renomeia os arquivos. O SQLite guarda o banco em três
    /// arquivos (.store, -wal, -shm) que precisam ir juntos; as imagens grandes
    /// ficam na pasta oculta ".<nome>_SUPPORT", que acompanha o nome do banco.
    private static func moveDataFolder() {
        let manager = FileManager.default
        let oldFolder = URL.applicationSupportDirectory.appending(path: "MeuPaste", directoryHint: .isDirectory)
        let newFolder = Persistence.folder
        guard manager.fileExists(atPath: oldFolder.appending(path: "MeuPaste.store").path),
              !manager.fileExists(atPath: newFolder.appending(path: "Prancheta.store").path)
        else { return }

        do {
            try manager.createDirectory(at: newFolder, withIntermediateDirectories: true)
            let renames = [
                ("MeuPaste.store", "Prancheta.store"),
                ("MeuPaste.store-wal", "Prancheta.store-wal"),
                ("MeuPaste.store-shm", "Prancheta.store-shm"),
                (".MeuPaste_SUPPORT", ".Prancheta_SUPPORT"),
            ]
            for (oldName, newName) in renames {
                let source = oldFolder.appending(path: oldName)
                guard manager.fileExists(atPath: source.path) else { continue }
                try manager.moveItem(at: source, to: newFolder.appending(path: newName))
            }
            // Apaga a pasta antiga se ficou vazia.
            if (try? manager.contentsOfDirectory(atPath: oldFolder.path))?.isEmpty == true {
                try? manager.removeItem(at: oldFolder)
            }
        } catch {
            NSLog("Prancheta: não foi possível migrar o histórico do MeuPaste: \(error)")
        }
    }

    /// Copia as configurações salvas pelo MeuPaste (atalhos, privacidade...).
    private static func copySettings() {
        let defaults = UserDefaults.standard
        guard !defaults.bool(forKey: doneKey) else { return }
        defer { defaults.set(true, forKey: doneKey) }

        let domain = oldBundleID as CFString
        guard let keys = CFPreferencesCopyKeyList(domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost) as? [String]
        else { return }
        for key in keys where defaults.object(forKey: key) == nil {
            if let value = CFPreferencesCopyAppValue(key as CFString, domain) {
                defaults.set(value, forKey: key)
            }
        }
    }
}
