import Foundation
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
            return try ModelContainer(for: ClipItem.self, Pinboard.self,
                                      configurations: configuration)
        } catch {
            fatalError("Não foi possível abrir o banco da Prancheta: \(error)")
        }
    }()
}
