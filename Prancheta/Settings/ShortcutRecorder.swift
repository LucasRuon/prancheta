import AppKit
import SwiftUI

/// Campo que grava um atalho: clique e aperte a combinação desejada.
struct ShortcutRecorder: View {
    let action: ShortcutAction

    @State private var shortcut: Shortcut?
    @State private var isRecording = false
    @State private var monitor: Any?

    var body: some View {
        HStack(spacing: 0) {
            Button(action: toggleRecording) {
                Text(isRecording ? String(localized: "Type the shortcut…") : (shortcut?.display ?? String(localized: "None")))
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(isRecording ? Color.accentColor : .primary)
                    .frame(minWidth: 110)
            }
            .buttonStyle(.bordered)

            if shortcut != nil && !isRecording {
                Button {
                    shortcut = nil
                    AppSettings.setShortcut(nil, for: action)
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .semibold))
                }
                .buttonStyle(.borderless)
                .padding(.leading, 6)
                .help("Remove shortcut")
            }
        }
        .onAppear { shortcut = AppSettings.shortcut(for: action) }
        .onDisappear(perform: stopRecording)
    }

    private func toggleRecording() {
        isRecording ? stopRecording() : startRecording()
    }

    private func startRecording() {
        isRecording = true
        HotKeyCenter.shared.suspend()
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.keyCode == 53 { // Esc cancela
                stopRecording()
                return nil
            }
            let modifiers = event.modifierFlags.intersection(Shortcut.relevantFlags)
            // Pelo menos ⌘, ⌥ ou ⌃: só letra (ou só ⇧ + letra) atrapalharia a digitação.
            guard !modifiers.subtracting(.shift).isEmpty else {
                NSSound.beep()
                return nil
            }
            let recorded = Shortcut(keyCode: event.keyCode, modifiers: modifiers,
                                    keyLabel: Shortcut.label(keyCode: event.keyCode,
                                                             characters: event.charactersIgnoringModifiers))
            shortcut = recorded
            AppSettings.setShortcut(recorded, for: action)
            stopRecording()
            return nil
        }
    }

    private func stopRecording() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        if isRecording {
            isRecording = false
            HotKeyCenter.shared.resume()
        }
    }
}
