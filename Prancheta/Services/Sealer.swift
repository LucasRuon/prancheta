import CryptoKit
import Foundation

/// Cifra e decifra o conteúdo do histórico (AES-GCM de 256 bits).
///
/// Cada valor cifrado leva uma marca no começo, para distinguir do conteúdo
/// guardado por versões antigas, que ainda pode estar em texto puro até a
/// migração passar por ele. Só Foundation e CryptoKit: dá para testar isolado.
nonisolated enum Sealer {
    /// Marca dos textos cifrados: "enc1:" + base64(nonce + cifra + tag).
    static let textPrefix = "enc1:"
    /// Marca dos dados cifrados: "PRC" + versão 1, seguida de nonce + cifra + tag.
    static let dataMagic = Data([0x50, 0x52, 0x43, 0x01])

    // MARK: Texto

    /// Texto vazio continua vazio (as buscas por "sem índice" dependem disso).
    static func seal(_ text: String, key: SymmetricKey) -> String {
        guard !text.isEmpty else { return "" }
        guard let box = try? AES.GCM.seal(Data(text.utf8), using: key), let combined = box.combined else {
            preconditionFailure("AES-GCM não conseguiu cifrar")
        }
        return textPrefix + combined.base64EncodedString()
    }

    /// `nil` se o valor está cifrado mas a chave não abre (chave errada ou dado alterado).
    static func open(_ stored: String, key: SymmetricKey) -> String? {
        guard isSealed(stored) else { return stored } // texto antigo, ainda não cifrado
        guard let combined = Data(base64Encoded: String(stored.dropFirst(textPrefix.count))),
              let box = try? AES.GCM.SealedBox(combined: combined),
              let plain = try? AES.GCM.open(box, using: key)
        else { return nil }
        return String(decoding: plain, as: UTF8.self)
    }

    static func isSealed(_ stored: String) -> Bool { stored.hasPrefix(textPrefix) }

    // MARK: Dados

    static func seal(_ data: Data, key: SymmetricKey) -> Data {
        guard let box = try? AES.GCM.seal(data, using: key), let combined = box.combined else {
            preconditionFailure("AES-GCM não conseguiu cifrar")
        }
        return dataMagic + combined
    }

    static func open(_ stored: Data, key: SymmetricKey) -> Data? {
        guard isSealed(stored) else { return stored }
        guard let box = try? AES.GCM.SealedBox(combined: stored.dropFirst(dataMagic.count)),
              let plain = try? AES.GCM.open(box, using: key)
        else { return nil }
        return plain
    }

    static func isSealed(_ stored: Data) -> Bool { stored.starts(with: dataMagic) }

    // MARK: Comparação sem decifrar

    /// Impressão digital de um texto (HMAC-SHA256), para achar itens repetidos
    /// no banco sem guardar o texto aberto. Sem a chave, não dá para testar palpites.
    static func fingerprint(_ text: String, key: SymmetricKey) -> String {
        HMAC<SHA256>.authenticationCode(for: Data(text.utf8), using: key)
            .map { String(format: "%02x", $0) }.joined()
    }

    /// Identifica a chave sem revelá-la; fica gravado ao lado do banco para
    /// perceber se a chave das Chaves sumiu ou foi trocada.
    static func keyID(_ key: SymmetricKey) -> String {
        String(fingerprint("prancheta-chave-v1", key: key).prefix(16))
    }
}
