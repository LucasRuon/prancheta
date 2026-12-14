import Foundation

func runSensitiveDetectorTests() {
    section("Dados sensíveis")

    func check(_ text: String, _ expected: SensitiveKind?, _ note: String = "") {
        let got = SensitiveDetector.detect(text)?.rawValue ?? "nada"
        let label = note.isEmpty ? text.replacingOccurrences(of: "\n", with: " ") : "\(note): \(text)"
        expect(got, expected?.rawValue ?? "nada", label)
    }

    // Devem ser detectados
    check("DistpXGg3CTQ#1", .password)
    check("Consigaz@@##", .password)
    check("qONMNqz1", .password)
    check("11.222.333/0001-81", .cnpj)
    check("11222333000181", .cnpj)
    check("12.ABC.345/01DE-35", .cnpj, "CNPJ alfanumérico")
    check("529.982.247-25", .cpf)
    check("52998224725", .cpf)
    check("4111 1111 1111 1111", .card)
    check("5555-5555-5555-4444", .card)
    check("sk-ant-api03-abcdefghijklmnopqrstuvwxyz0123456789", .apiKey)
    check("ghp_abcdefghijklmnopqrstuvwxyz0123456789AB", .apiKey)
    check("AKIAIOSFODNN7EXAMPLE", .apiKey)
    check("eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxMjM0NTY3ODkwIn0.dozjgNryP4J3jVmNHl0w5N_XgL0n3I9PlFUP0THsR8U", .apiKey, "JWT")
    check("Authorization: Bearer abcdefghijklmnopqrstuvwxyz123456", .apiKey)
    check("aB3dE5fG7hJ9kL1mN3pQ5rS7tU9vW1xY3zA5", .apiKey, "token genérico")
    check("-----BEGIN OPENSSH PRIVATE KEY-----\nb3BlbnNzaC1rZXktdjEAAAA\n-----END OPENSSH PRIVATE KEY-----", .apiKey, "chave privada")
    check("segue a chave: sk-proj-abcdefghijklmnopqrstuvwxyz123 valeu", .apiKey, "chave no meio do texto")

    // Não podem disparar
    check("João 4:46–54", nil)
    check("teste da Prancheta", nil)
    check("distribuidor.acesso@teste.com.", nil, "e-mail")
    check("Prancheta.xcodeproj", nil, "nome de arquivo")
    check("com.lucasruon.Prancheta", nil, "bundle id")
    check("R$1.234,56", nil, "valor em reais")
    check("12/10/2026", nil, "data")
    check("111.111.111-11", nil, "CPF repetido")
    check("529.982.247-26", nil, "CPF com dígito errado")
    check("11.222.333/0001-82", nil, "CNPJ com dígito errado")
    check("4111 1111 1111 1112", nil, "cartão inválido")
    check("3f2a9c1e8b7d6a5f4e3d2c1b0a9f8e7d6c5b4a39", nil, "hash do git")
    check("550e8400-e29b-41d4-a716-446655440000", nil, "UUID")
    check("https://www.apple.com/br/macbook-air/", nil, "link")
    check("/Users/lucasruon/Developer/Prancheta", nil, "caminho")
    check("Olá do teste da v1", nil)
    check("useState", nil, "variável")
    check(String(repeating: "texto longo com CPF 529.982.247-25 no meio. ", count: 10), nil, "texto longo com CPF")

    // Máscaras
    expect(SensitiveDetector.masked("4111 1111 1111 1111", kind: .card), "•••• •••• •••• 1111", "máscara de cartão")
    expect(SensitiveDetector.masked("529.982.247-25", kind: .cpf), "•••.•••.•••-25", "máscara de CPF")
    expect(SensitiveDetector.masked("11.222.333/0001-81", kind: .cnpj), "••.•••.•••/••••-81", "máscara de CNPJ")
    expect(SensitiveDetector.masked("AKIAIOSFODNN7EXAMPLE", kind: .apiKey), "AKIA••••••••••••", "máscara de chave")
}
