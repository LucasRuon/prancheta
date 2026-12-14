import SwiftUI

/// Campo de nome que aparece no lugar do texto (cabeçalho do card, aba do pinboard).
/// Já nasce com o texto selecionado; Enter ou clicar fora confirmam. O Esc é
/// tratado pelo painel, que sai do modo de edição antes de o campo confirmar.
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
                // Foco no próximo ciclo: assim o campo seleciona o texto inteiro.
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
