import Foundation

/// Failure counter and assertion function shared by all tests.
var failures = 0

func expect<T: Equatable>(_ got: T, _ expected: T, _ label: String) {
    let ok = got == expected
    if !ok { failures += 1 }
    print(ok ? "✅" : "❌", label,
          "→ \(got)", ok ? "" : "(expected \(expected))")
}

func section(_ title: String) {
    print("\n== \(title) ==")
}
