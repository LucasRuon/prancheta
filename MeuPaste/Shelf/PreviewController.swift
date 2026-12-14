import AppKit
import Quartz
import SwiftUI

/// Janela que nunca recebe o teclado: assim a barra continua com o foco e
/// as setas trocam o item da pré-visualização.
final class PreviewPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

/// Pré-visualização grande do item (Espaço), flutuando acima da barra.
final class PreviewController {
    private var panel: PreviewPanel?
    private var hosting: NSHostingView<PreviewView>?

    var isShown: Bool { panel?.isVisible ?? false }

    func show(_ item: ClipItem, above shelfFrame: NSRect, on screen: NSScreen) {
        if panel == nil { makePanel(item: item) }
        guard let panel, let hosting else { return }

        hosting.rootView = PreviewView(item: item)
        panel.sharingType = AppSettings.showDuringScreenSharing ? .readOnly : .none

        let available = screen.visibleFrame.maxY - shelfFrame.maxY - 40
        let width = min(760, screen.frame.width - 80)
        let height = max(min(520, available), 200)
        let frame = NSRect(x: screen.frame.midX - width / 2, y: shelfFrame.maxY + 16,
                           width: width, height: height)
        panel.setFrame(frame, display: true)
        panel.orderFront(nil)
    }

    func hide() {
        panel?.orderOut(nil)
    }

    private func makePanel(item: ClipItem) {
        let panel = PreviewPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                                 backing: .buffered, defer: false)
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1)
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.appearance = NSAppearance(named: .darkAqua)
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]

        let hosting = NSHostingView(rootView: PreviewView(item: item))
        hosting.sizingOptions = []
        panel.contentView = hosting
        self.panel = panel
        self.hosting = hosting
    }
}

struct PreviewView: View {
    let item: ClipItem

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(VisualEffectBackground())
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.white.opacity(0.1))
        }
    }

    private var header: some View {
        HStack(spacing: 8) {
            if let icon = AppIconCache.icon(for: item.sourceAppBundleID) {
                Image(nsImage: icon).resizable().frame(width: 20, height: 20)
            }
            Text(item.title ?? item.linkTitle ?? item.kind.label)
                .font(.system(size: 13, weight: .semibold))
                .lineLimit(1)
            Spacer()
            Text(RelativeTime.string(for: item.createdAt))
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    @ViewBuilder
    private var content: some View {
        switch item.kind {
        case .text:
            ScrollView {
                Text(item.text)
                    .font(.system(size: 13))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
            }

        case .link:
            VStack(alignment: .leading, spacing: 10) {
                if let data = item.linkImageData, let image = NSImage(data: data) {
                    Image(nsImage: image)
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                }
                if let title = item.linkTitle {
                    Text(title).font(.system(size: 15, weight: .semibold))
                }
                Text(item.text)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }
            .padding(14)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

        case .image:
            HStack(spacing: 0) {
                ZStack {
                    Checkerboard()
                    if let data = item.imageData, let image = NSImage(data: data) {
                        Image(nsImage: image)
                            .resizable()
                            .scaledToFit()
                            .padding(10)
                    }
                }
                if let ocrText = item.ocrText {
                    Divider()
                    recognizedText(ocrText)
                }
            }

        case .file:
            if let url = item.fileURLs.first {
                QuickLookView(url: url)
            }
        }
    }
}

extension PreviewView {
    /// Coluna com o texto lido na imagem, selecionável.
    func recognizedText(_ text: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Texto na imagem", systemImage: "text.viewfinder")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)
            ScrollView {
                Text(text)
                    .font(.system(size: 12))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(12)
        .frame(width: 240)
    }
}

/// Visualizador do Quick Look (o mesmo da barra de espaço no Finder) para arquivos.
struct QuickLookView: NSViewRepresentable {
    let url: URL

    func makeNSView(context: Context) -> QLPreviewView {
        let view = QLPreviewView(frame: .zero, style: .normal) ?? QLPreviewView()
        view.autostarts = true
        view.previewItem = url as NSURL
        return view
    }

    func updateNSView(_ nsView: QLPreviewView, context: Context) {
        nsView.previewItem = url as NSURL
    }
}
