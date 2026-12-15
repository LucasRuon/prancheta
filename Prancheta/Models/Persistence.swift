import Foundation
import SQLite3
import SwiftData

/// O banco de dados do app, compartilhado entre o monitor e a interface.
enum Persistence {
    /// Pasta própria em ~/Library/Application Support/Prancheta. Sem isso, o
    /// SwiftData usaria um "default.store" genérico, que outro app fora do
    /// sandbox também poderia usar. A variável de ambiente PRANCHETA_STORE_DIR
    /// troca a pasta (usada nos testes, para não mexer no histórico real).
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
            fatalError("Não foi possível abrir o banco da Prancheta: \(error)")
        }
    }()

    /// Soma de `byteSize` de todos os itens, calculada direto no SQLite.
    ///
    /// A poda roda a cada cópia e só precisa saber se o total passou do limite.
    /// Somar pelos objetos carregava os 16 mil itens (300 ms por cópia e
    /// ~400 MB de memória); a soma em SQL leva uns 2 ms. Devolve -1 se não deu para ler.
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

    /// Índices que o SwiftData não cria sozinho (a macro `#Index` exige macOS 15).
    ///
    /// Sem eles, cada vez que a lista é recarregada o SQLite ordena todas as
    /// linhas por data copiando textos e imagens para arquivos temporários
    /// (1,4 s com 16 mil itens, contra 0,3 s com índice), e achar um item pelo
    /// uuid lê a tabela inteira. O Core Data ignora índices extras.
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
            sqlite3_exec(db, statement, nil, nil, nil) // tabela ainda não existe na 1ª abertura: tenta de novo na próxima
        }
    }
}
