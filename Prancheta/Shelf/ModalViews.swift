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

struct RenameView: View {
    let item: ClipItem
    let onClose: () -> Void

    @State private var draft = ""
    @FocusState private var focused: Bool

    var body: some View {
        ModalCard(title: "Renomear") {
            TextField("Nome (vazio volta para “\(item.kind.label)”)", text: $draft)
                .textFieldStyle(.roundedBorder)
                .focused($focused)
                .onSubmit(save)
            HStack {
                Spacer()
                Button("Cancelar", action: onClose)
                Button("Salvar", action: save)
                    .buttonStyle(.borderedProminent)
            }
        }
        .onAppear {
            draft = item.title ?? ""
            focused = true
        }
    }

    private func save() {
        let trimmed = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        item.title = trimmed.isEmpty ? nil : trimmed
        item.refreshSearchIndex()
        onClose()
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

struct PinboardEditorView: View {
    let title: String
    let initialName: String
    let initialColor: String
    let onSave: (_ name: String, _ colorHex: String) -> Void
    let onCancel: () -> Void

    @State private var name = ""
    @State private var color = ""
    @FocusState private var focused: Bool

    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        ModalCard(title: title) {
            TextField("Nome do pinboard", text: $name)
                .textFieldStyle(.roundedBorder)
                .focused($focused)
                .onSubmit(save)
            HStack(spacing: 8) {
                ForEach(PinboardPalette.colors, id: \.self) { hex in
                    Circle()
                        .fill(Color(hex: hex))
                        .frame(width: 20, height: 20)
                        .overlay {
                            if hex == color {
                                Circle().strokeBorder(.white, lineWidth: 2)
                            }
                        }
                        .onTapGesture { color = hex }
                }
            }
            HStack {
                Spacer()
                Button("Cancelar", action: onCancel)
                Button("Salvar", action: save)
                    .buttonStyle(.borderedProminent)
                    .disabled(trimmedName.isEmpty)
            }
        }
        .onAppear {
            name = initialName
            color = initialColor
            focused = true
        }
    }

    private func save() {
        guard !trimmedName.isEmpty else { return }
        onSave(trimmedName, color)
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
