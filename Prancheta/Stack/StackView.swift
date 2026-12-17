import SwiftUI

/// Conteúdo da janelinha da Pilha.
struct StackView: View {
    let controller: StackController

    var body: some View {
        let items = controller.items()

        VStack(spacing: 0) {
            header(count: items.count)
            Divider()

            if items.isEmpty {
                Text("Copy items to stack them.\nEach ⌘V pastes the next one.")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(Array(items.enumerated()), id: \.element.uuid) { index, item in
                            StackRow(item: item, position: index + 1, isNext: index == 0) {
                                controller.remove(item.uuid)
                            }
                        }
                    }
                    .padding(.vertical, 4)
                }
            }

            if !controller.canWatchPaste {
                permissionWarning
            }

            Divider()
            Text(AppSettings.shortcut(for: .stack).map { String(localized: "⌘V pastes the next one · \($0.display) closes the stack") }
                 ?? String(localized: "⌘V pastes the next one"))
                .font(.system(size: 10))
                .foregroundStyle(.tertiary)
                .frame(height: 29)
        }
        .background(VisualEffectBackground())
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.white.opacity(0.1))
        }
    }

    private func header(count: Int) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "square.stack.3d.up.fill")
                .foregroundStyle(Color.accentColor)
            Text("Stack")
                .font(.system(size: 13, weight: .semibold))
            if count > 0 {
                Text(verbatim: "\(count)")
                    .font(.system(size: 11, weight: .semibold))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1)
                    .background(Color.white.opacity(0.12), in: Capsule())
            }
            Spacer()
            if count > 0 {
                Button("Clear") { controller.clear() }
                    .buttonStyle(.plain)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            Button { controller.deactivate() } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 14))
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .help("Close the stack")
        }
        .padding(.horizontal, 12)
        .frame(height: 43)
    }

    private var permissionWarning: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label("No Accessibility Permission", systemImage: "exclamationmark.triangle.fill")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.orange)
            HStack {
                Text("The stack can't see ⌘V to move on.")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Check") { controller.recheckPermission() }
                    .font(.system(size: 10))
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 58)
    }
}

/// Uma linha da pilha: posição, ícone do app, prévia e botão de tirar.
struct StackRow: View {
    let item: ClipItem
    let position: Int
    let isNext: Bool
    let onRemove: () -> Void

    @State private var isHovering = false

    var body: some View {
        HStack(spacing: 8) {
            Text(verbatim: "\(position)")
                .font(.system(size: 11, weight: .bold, design: .rounded))
                .frame(width: 20, height: 20)
                .background(isNext ? Color.accentColor : Color.white.opacity(0.1), in: Circle())
                .foregroundStyle(isNext ? .white : .secondary)

            if let icon = AppIconCache.icon(for: item.sourceAppBundleID) {
                Image(nsImage: icon).resizable().frame(width: 18, height: 18)
            }

            Text(preview)
                .font(.system(size: 12))
                .lineLimit(1)
                .foregroundStyle(isNext ? .primary : .secondary)

            Spacer(minLength: 4)

            if isHovering {
                Button(action: onRemove) {
                    Image(systemName: "minus.circle.fill")
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .help("Remove from the stack")
            } else if isNext {
                Text("next")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Color.accentColor)
            }
        }
        .padding(.horizontal, 12)
        .frame(height: StackController.rowHeight)
        .background(isNext ? Color.accentColor.opacity(0.12) : .clear)
        .contentShape(Rectangle())
        .onHover { isHovering = $0 }
    }

    private var preview: String {
        if let kind = item.sensitiveKind {
            return "\(kind.label): " + SensitiveDetector.masked(item.text, kind: kind)
        }
        switch item.kind {
        case .text:
            return item.title ?? item.text.trimmingCharacters(in: .whitespacesAndNewlines)
                .components(separatedBy: .newlines).first ?? ""
        case .link:
            return item.title ?? item.linkTitle ?? item.text
        case .image:
            return item.title ?? String(localized: "Image \(Thumbnails.pixelSize(for: item) ?? "")")
        case .file:
            return item.title ?? item.fileURLs.map(\.lastPathComponent).joined(separator: ", ")
        }
    }
}
