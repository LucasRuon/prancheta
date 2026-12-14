import SwiftUI

/// Moldura comum das janelinhas de edição.
private struct ModalCard<Content: View>: View {
    let title: String
    var width: CGFloat = 360
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.system(size: 14, weight: .semibold))
            content
        }
        .padding(16)
        .frame(width: width)
        .background(Color(white: 0.17), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.white.opacity(0.1))
        }
        .shadow(color: .black.opacity(0.4), radius: 16)
    }
}

struct EditTextView: View {
    let title: String
    let initialText: String
    let onSave: (String) -> Void
    let onCancel: () -> Void

    @State private var draft = ""
    @FocusState private var focused: Bool

    var body: some View {
        ModalCard(title: title, width: 520) {
            TextEditor(text: $draft)
                .font(.system(size: 12))
                .focused($focused)
                .scrollContentBackground(.hidden)
                .padding(6)
                .background(Color.black.opacity(0.3), in: RoundedRectangle(cornerRadius: 6))
                .frame(height: 130)
            HStack {
                Text("⌘↩ salva")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Cancelar", action: onCancel)
                Button("Salvar", action: save)
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.return, modifiers: .command)
                    .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .onAppear {
            draft = initialText
            focused = true
        }
    }

    private func save() {
        onSave(draft)
    }
}

struct ConfirmDeleteSelectionView: View {
    let count: Int
    let onConfirm: () -> Void
    let onCancel: () -> Void

    var body: some View {
        ModalCard(title: "Excluir \(count) itens?") {
            Text("Não dá para desfazer. Se algum estiver em favoritos ou pinboards, ele também sai de lá.")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
            HStack {
                Spacer()
                Button("Cancelar", action: onCancel)
                    .keyboardShortcut(.cancelAction)
                Button("Excluir", role: .destructive, action: onConfirm)
                    .buttonStyle(.borderedProminent)
                    .tint(.red)
                    .keyboardShortcut(.defaultAction)
            }
        }
    }
}

struct ConfirmClearView: View {
    let onConfirm: () -> Void
    let onCancel: () -> Void

    var body: some View {
        ModalCard(title: "Limpar o histórico?") {
            Text("Os itens favoritos e os que estão em pinboards continuam.")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
            HStack {
                Spacer()
                Button("Cancelar", action: onCancel)
                Button("Limpar", role: .destructive, action: onConfirm)
                    .buttonStyle(.borderedProminent)
                    .tint(.red)
            }
        }
    }
}
