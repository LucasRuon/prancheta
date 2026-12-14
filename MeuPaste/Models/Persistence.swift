import Foundation
import SwiftData

/// O banco de dados do app, compartilhado entre o monitor e a interface.
enum Persistence {
    /// Pasta própria em ~/Library/Application Support/MeuPaste. Sem isso, o
    /// SwiftData usaria um "default.store" genérico, que outro app fora do
    /// sandbox também poderia usar. A variável de ambiente MEUPASTE_STORE_DIR
    /// troca a pasta (usada nos testes, para não mexer no histórico real).
    static let folder: URL = {
        if let custom = ProcessInfo.processInfo.environment["MEUPASTE_STORE_DIR"], !custom.isEmpty {
            return URL(fileURLWithPath: custom, isDirectory: true)
        }
        return URL.applicationSupportDirectory.appending(path: "MeuPaste", directoryHint: .isDirectory)
    }()

    static let container: ModelContainer = {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        let configuration = ModelConfiguration(url: folder.appending(path: "MeuPaste.store"))
        do {
            return try ModelContainer(for: ClipItem.self, Pinboard.self,
                                      configurations: configuration)
        } catch {
            fatalError("Não foi possível abrir o banco do MeuPaste: \(error)")
        }
    }()
}
