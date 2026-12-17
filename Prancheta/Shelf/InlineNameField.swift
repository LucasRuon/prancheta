import SwiftUI

/// Name field replacing the text (card header, pinboard tab).
/// Starts with the text selected; Enter or clicking outside confirms. Esc is
/// handled by the panel, which leaves editing mode before the field confirms.
struct InlineNameField: View {
    let initialText: String
    let placeholder: String
    var font: Font = .system(size: 13, weight: .semibold)
    let onFinish: (String) -> Void

    @State private var text = ""
    @State private var finished = false
    @FocusState private var focused: Bool

    var body: some View {
        TextField(placeholder, text: $text)
            .textFieldStyle(.plain)
            .font(font)
            .focused($focused)
            .focusEffectDisabled()
            .onSubmit(finish)
            .onAppear {
                text = initialText
                // Focus on the next cycle, so the field selects all its text.
                DispatchQueue.main.async { focused = true }
            }
            .onChange(of: focused) { _, isFocused in
                if !isFocused { finish() }
            }
    }

    private func finish() {
        guard !finished else { return }
        finished = true
        onFinish(text)
    }
}
