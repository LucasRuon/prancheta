import Foundation
import SQLite3
import SwiftData

/// The app database, shared by the monitor and the interface.
enum Persistence {
    /// Dedicated folder at ~/Library/Application Support/Prancheta. Without it,
    /// SwiftData would use a generic "default.store", which another app outside
    /// the sandbox could also use. The PRANCHETA_STORE_DIR environment variable
    /// overrides the folder (used in tests to avoid touching real history).
    static let folder: URL = {
        if let custom = ProcessInfo.processInfo.environment["PRANCHETA_STORE_DIR"], !custom.isEmpty {
            return URL(fileURLWithPath: custom, isDirectory: true)
        }
        return URL.applicationSupportDirectory.appending(path: "Prancheta", directoryHint: .isDirectory)
    }()

    static let container: ModelContainer = {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        let configuration = ModelConfiguration(url: folder.appending(path: "Prancheta.store"))
        do {
            let container = try ModelContainer(for: ClipItem.self, Pinboard.self,
                                               configurations: configuration)
            ensureIndexes()
            return container
        } catch {
            fatalError("Could not open the Prancheta database: \(error)")
        }
    }()

    /// Sum of `byteSize` across all items, computed directly in SQLite.
    ///
    /// Pruning runs on every copy and only needs to know whether the total exceeds the limit.
    /// Summing through objects loaded all 16,000 items (300 ms per copy and
    /// ~400 MB of memory); SQL summation takes about 2 ms. Returns -1 if unreadable.
    static func totalAttachmentBytes() -> Int {
        var db: OpaquePointer?
        guard sqlite3_open_v2(folder.appending(path: "Prancheta.store").path, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK
        else { sqlite3_close(db); return -1 }
        defer { sqlite3_close(db) }
        sqlite3_busy_timeout(db, 3000)
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, "SELECT COALESCE(SUM(ZBYTESIZE), 0) FROM ZCLIPITEM", -1, &statement, nil) == SQLITE_OK
        else { return -1 }
        defer { sqlite3_finalize(statement) }
        guard sqlite3_step(statement) == SQLITE_ROW else { return -1 }
        return Int(sqlite3_column_int64(statement, 0))
    }

    /// Indexes SwiftData does not create itself (the `#Index` macro requires macOS 15).
    ///
    /// Without them, every list reload makes SQLite sort all rows
    /// by date, copying text and images to temporary files
    /// (1.4 s for 16,000 items, versus 0.3 s with an index), and finding an item by
    /// uuid scans the entire table. Core Data ignores extra indexes.
    private static func ensureIndexes() {
        var db: OpaquePointer?
        guard sqlite3_open_v2(folder.appending(path: "Prancheta.store").path, &db, SQLITE_OPEN_READWRITE, nil) == SQLITE_OK
        else { sqlite3_close(db); return }
        defer { sqlite3_close(db) }
        sqlite3_busy_timeout(db, 3000)
        for statement in [
            "CREATE INDEX IF NOT EXISTS Prancheta_ClipItem_createdAt ON ZCLIPITEM (ZCREATEDAT)",
            "CREATE INDEX IF NOT EXISTS Prancheta_ClipItem_uuid ON ZCLIPITEM (ZUUID)",
            "CREATE INDEX IF NOT EXISTS Prancheta_ClipItem_contentHash ON ZCLIPITEM (ZCONTENTHASH)",
        ] {
            sqlite3_exec(db, statement, nil, nil, nil) // table does not exist on first launch: retry next time
        }
    }
}
