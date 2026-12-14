import Foundation

/// Regras para ler um backup sem confiar no que vem dentro dele.
///
/// Só Foundation, sem nada do app: dá para testar isolado.
nonisolated enum BackupSafety {
    /// Maior anexo aceito: imagem (até 25 MB na captura) com folga.
    static let maxAttachmentBytes = 32 * 1024 * 1024

    /// O arquivo de um anexo, só se ele estiver mesmo dentro da pasta do backup.
    ///
    /// O `manifest.json` diz onde está cada anexo. Um backup adulterado poderia
    /// apontar para fora ("../../.ssh/id_rsa") ou trazer um link simbólico para
    /// um arquivo do Mac, e o conteúdo desse arquivo entraria no histórico.
    /// Aceita só "anexos/<nome>", arquivo comum (não link) e de tamanho razoável.
    static func attachmentURL(_ relative: String, in root: URL) -> URL? {
        let parts = relative.split(separator: "/", omittingEmptySubsequences: false)
        guard parts.count == 2, parts[0] == "anexos",
              let name = parts.last, !name.isEmpty, name != ".", name != "..",
              !name.contains("\\"), !name.contains("\0")
        else { return nil }

        let folder = root.appending(path: "anexos", directoryHint: .isDirectory)
        let url = folder.appending(path: String(name), directoryHint: .notDirectory)

        // lstat: olha o próprio arquivo, sem seguir link simbólico.
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: url.path),
              attributes[.type] as? FileAttributeType == .typeRegular,
              let size = attributes[.size] as? Int, size <= maxAttachmentBytes
        else { return nil }

        // A pasta "anexos" também não pode ser um link para outro lugar.
        let realRoot = root.resolvingSymlinksInPath().standardizedFileURL.path
        let realFile = url.resolvingSymlinksInPath().standardizedFileURL.path
        guard realFile.hasPrefix(realRoot.hasSuffix("/") ? realRoot : realRoot + "/") else { return nil }
        return url
    }
}
