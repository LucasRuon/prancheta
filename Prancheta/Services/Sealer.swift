import CryptoKit
import Foundation

/// Encrypt and decrypt history content (256-bit AES-GCM).
///
/// Each encrypted value starts with a marker to distinguish it from content
/// stored by older versions, which may still be plaintext until
/// migration reaches it. Only Foundation and CryptoKit: testable in isolation.
nonisolated enum Sealer {
    /// Encrypted text marker: "enc1:" + base64(nonce + ciphertext + tag).
    static let textPrefix = "enc1:"
    /// Encrypted data marker: "PRC" + version 1, followed by nonce + ciphertext + tag.
    static let dataMagic = Data([0x50, 0x52, 0x43, 0x01])

    // MARK: Text

    /// Empty text stays empty (searches for "no index" depend on this).
    static func seal(_ text: String, key: SymmetricKey) -> String {
        guard !text.isEmpty else { return "" }
        guard let box = try? AES.GCM.seal(Data(text.utf8), using: key), let combined = box.combined else {
            preconditionFailure("AES-GCM could not encrypt")
        }
        return textPrefix + combined.base64EncodedString()
    }

    /// `nil` if the value is encrypted but the key cannot open it (wrong key or altered data).
    static func open(_ stored: String, key: SymmetricKey) -> String? {
        guard isSealed(stored) else { return stored } // old text, not yet encrypted
        guard let combined = Data(base64Encoded: String(stored.dropFirst(textPrefix.count))),
              let box = try? AES.GCM.SealedBox(combined: combined),
              let plain = try? AES.GCM.open(box, using: key)
        else { return nil }
        return String(decoding: plain, as: UTF8.self)
    }

    static func isSealed(_ stored: String) -> Bool { stored.hasPrefix(textPrefix) }

    // MARK: Data

    static func seal(_ data: Data, key: SymmetricKey) -> Data {
        guard let box = try? AES.GCM.seal(data, using: key), let combined = box.combined else {
            preconditionFailure("AES-GCM could not encrypt")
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

    // MARK: Comparison without decryption

    /// Text fingerprint (HMAC-SHA256), for finding duplicate items
    /// in the database without storing plaintext. Without the key, guesses cannot be tested.
    static func fingerprint(_ text: String, key: SymmetricKey) -> String {
        HMAC<SHA256>.authenticationCode(for: Data(text.utf8), using: key)
            .map { String(format: "%02x", $0) }.joined()
    }

    /// Identify the key without revealing it; stored beside the database to
    /// detect whether the Keychain key disappeared or was replaced.
    static func keyID(_ key: SymmetricKey) -> String {
        String(fingerprint("prancheta-chave-v1", key: key).prefix(16))
    }
}
