import AppKit

/// Menu Serviços do macOS (app → Serviços → "Salvar na Prancheta").
///
/// Guarda o texto selecionado no histórico sem passar pela área de
/// transferência: o que você tinha copiado continua lá. O nome do serviço e a
/// mensagem `saveSelection` estão em `Config/Prancheta-Info.plist` (NSServices).
@MainActor
final class ServicesProvider: NSObject {
    static let shared = ServicesProvider()

    @objc func saveSelection(_ pasteboard: NSPasteboard, userData: String,
                             error: AutoreleasingUnsafeMutablePointer<NSString>) {
        guard let text = pasteboard.string(forType: .string),
              PanelController.shared.createTextItem(text) != nil
        else {
            error.pointee = String(localized: "There is no text to save.") as NSString
            return
        }
        SoundEffects.play()
    }
}
