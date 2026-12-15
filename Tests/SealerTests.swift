import CryptoKit
import Foundation

func runSealerTests() {
    section("Criptografia do histórico")
    let key = SymmetricKey(size: .bits256)
    let other = SymmetricKey(size: .bits256)

    let sealed = Sealer.seal("senha do banco: 1234", key: key)
    expect(Sealer.isSealed(sealed), true, "texto sai marcado como cifrado")
    expect(sealed.contains("senha"), false, "texto cifrado não mostra o original")
    expect(Sealer.open(sealed, key: key), "senha do banco: 1234", "volta com a mesma chave")
    expect(Sealer.open(sealed, key: other), nil, "chave errada não abre")
    expect(Sealer.seal("igual", key: key) == Sealer.seal("igual", key: key), false, "mesmo texto, cifras diferentes")
    expect(Sealer.seal("", key: key), "", "texto vazio continua vazio")
    expect(Sealer.open("texto antigo em claro", key: key), "texto antigo em claro", "texto antigo passa direto")
    expect(Sealer.open("Olá, ação 🎉", key: key), "Olá, ação 🎉", "acentos e emoji (antigo)")
    expect(Sealer.open(Sealer.seal("Olá, ação 🎉", key: key), key: key), "Olá, ação 🎉", "acentos e emoji (cifrado)")

    var tampered = Array(sealed)
    let index = tampered.count - 5
    tampered[index] = tampered[index] == "A" ? "B" : "A"
    expect(Sealer.open(String(tampered), key: key), nil, "texto alterado é recusado")

    let png = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A] + Array(repeating: 7, count: 500))
    let sealedData = Sealer.seal(png, key: key)
    expect(Sealer.isSealed(sealedData), true, "dados saem marcados")
    expect(Sealer.isSealed(png), false, "PNG antigo não parece cifrado")
    expect(Sealer.open(sealedData, key: key), png, "dados voltam iguais")
    expect(Sealer.open(sealedData, key: other), nil, "dados com chave errada")
    expect(Sealer.open(png, key: key), png, "dados antigos passam direto")

    expect(Sealer.fingerprint("abc", key: key), Sealer.fingerprint("abc", key: key), "impressão digital estável")
    expect(Sealer.fingerprint("abc", key: key) == Sealer.fingerprint("abc", key: other), false, "impressão depende da chave")
    expect(Sealer.keyID(key).count, 16, "identificação da chave")
}
