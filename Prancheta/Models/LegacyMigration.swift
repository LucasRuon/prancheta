import Foundation

/// Bring over data from when the app was called MeuPaste.
///
/// Run once, on Prancheta's first launch, before opening the database:
/// - move history from ~/Library/Application Support/MeuPaste to .../Prancheta;
/// - copy settings from the old domain (com.lucasruon.MeuPaste).
enum LegacyMigration {
    private static let oldBundleID = "com.lucasruon.MeuPaste"
    private static let doneKey = "migratedFromMeuPaste"

    static func run() {
        guard ProcessInfo.processInfo.environment["PRANCHETA_STORE_DIR"] == nil else { return }
        moveDataFolder()
        copySettings()
    }

    /// Move the database and rename its files. SQLite stores the database in three
    /// files (.store, -wal, -shm) that must move together; large images
    /// live in the hidden ".<name>_SUPPORT" folder, which follows the database name.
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
            // Delete the old folder if it is empty.
            if (try? manager.contentsOfDirectory(atPath: oldFolder.path))?.isEmpty == true {
                try? manager.removeItem(at: oldFolder)
            }
        } catch {
            NSLog("Prancheta: could not migrate the MeuPaste history: \(error)")
        }
    }

    /// Copy settings saved by MeuPaste (shortcuts, privacy...).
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
