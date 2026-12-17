import AppKit

/// macOS Services menu (app → Services → "Save to Prancheta").
///
/// Save selected text to history without going through the
/// clipboard: previously copied content stays there. The service name and
/// `saveSelection` message are in `Config/Prancheta-Info.plist` (NSServices).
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
