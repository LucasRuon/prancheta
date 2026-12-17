import CryptoKit
import Foundation

func runSealerTests() {
    section("History encryption")
    let key = SymmetricKey(size: .bits256)
    let other = SymmetricKey(size: .bits256)

    let sealed = Sealer.seal("senha do banco: 1234", key: key)
    expect(Sealer.isSealed(sealed), true, "text is marked as encrypted")
    expect(sealed.contains("senha"), false, "encrypted text does not reveal the original")
    expect(Sealer.open(sealed, key: key), "senha do banco: 1234", "round trip with the same key")
    expect(Sealer.open(sealed, key: other), nil, "wrong key cannot decrypt")
    expect(Sealer.seal("igual", key: key) == Sealer.seal("igual", key: key), false, "same text, different ciphertext")
    expect(Sealer.seal("", key: key), "", "empty text stays empty")
    expect(Sealer.open("texto antigo em claro", key: key), "texto antigo em claro", "old text passes through")
    expect(Sealer.open("Olá, ação 🎉", key: key), "Olá, ação 🎉", "accents and emoji (old)")
    expect(Sealer.open(Sealer.seal("Olá, ação 🎉", key: key), key: key), "Olá, ação 🎉", "accents and emoji (encrypted)")

    var tampered = Array(sealed)
    let index = tampered.count - 5
    tampered[index] = tampered[index] == "A" ? "B" : "A"
    expect(Sealer.open(String(tampered), key: key), nil, "tampered text is rejected")

    let png = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A] + Array(repeating: 7, count: 500))
    let sealedData = Sealer.seal(png, key: key)
    expect(Sealer.isSealed(sealedData), true, "data is marked")
    expect(Sealer.isSealed(png), false, "old PNG does not look encrypted")
    expect(Sealer.open(sealedData, key: key), png, "data round trip unchanged")
    expect(Sealer.open(sealedData, key: other), nil, "data with wrong key")
    expect(Sealer.open(png, key: key), png, "old data passes through")

    expect(Sealer.fingerprint("abc", key: key), Sealer.fingerprint("abc", key: key), "stable fingerprint")
    expect(Sealer.fingerprint("abc", key: key) == Sealer.fingerprint("abc", key: other), false, "fingerprint depends on the key")
    expect(Sealer.keyID(key).count, 16, "key identifier")
}
