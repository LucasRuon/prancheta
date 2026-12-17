import AppKit
import SwiftUI

/// Field that records a shortcut: click and press the desired combination.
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
            if event.keyCode == 53 { // Esc cancels
                stopRecording()
                return nil
            }
            let modifiers = event.modifierFlags.intersection(Shortcut.relevantFlags)
            // At least ⌘, ⌥ or ⌃: a letter alone (or just ⇧ + letter) would interfere with typing.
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
