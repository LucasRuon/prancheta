import Foundation

/// Decide quando a permissão de Acessibilidade provavelmente ficou presa a uma
/// versão anterior do app. Puro, para poder ser testado sem o sistema.
enum AccessibilityState {
    /// `true` quando o app não é confiável agora, mas a permissão já existiu ou já foi
    /// pedida neste Mac. Aí a linha da Prancheta em Ajustes costuma estar ligada, só que
    /// amarrada ao binário antigo (assinatura ad-hoc muda a cada build).
    nonisolated static func isStale(trusted: Bool, wasGranted: Bool, askedBefore: Bool) -> Bool {
        !trusted && (wasGranted || askedBefore)
    }
}
