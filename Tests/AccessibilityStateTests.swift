import Foundation

func runAccessibilityStateTests() {
    section("Permissão de Acessibilidade")

    expect(AccessibilityState.isStale(trusted: true, wasGranted: true, askedBefore: true), false,
           "com permissão válida, não está desatualizada")
    expect(AccessibilityState.isStale(trusted: false, wasGranted: true, askedBefore: false), true,
           "já funcionou e agora não vale: desatualizada (atualização do app)")
    expect(AccessibilityState.isStale(trusted: false, wasGranted: false, askedBefore: true), true,
           "já foi pedida antes e continua sem valer: desatualizada")
    expect(AccessibilityState.isStale(trusted: false, wasGranted: false, askedBefore: false), false,
           "nunca pedida: é o primeiro pedido, não uma permissão velha")
}
