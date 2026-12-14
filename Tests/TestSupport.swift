import Foundation

/// Contador de falhas e função de verificação usados por todos os testes.
var failures = 0

func expect<T: Equatable>(_ got: T, _ expected: T, _ label: String) {
    let ok = got == expected
    if !ok { failures += 1 }
    let name = label.count > 44 ? String(label.prefix(43)) + "…" : label
    print(ok ? "✅" : "❌", name.padding(toLength: 46, withPad: " ", startingAt: 0),
          "→ \(got)", ok ? "" : "(esperado \(expected))")
}

func section(_ title: String) {
    print("\n== \(title) ==")
}
