import AppKit
import Quartz
import SwiftUI

/// Window that never receives keyboard input: the shelf keeps focus and
/// arrow keys change the preview item.
final class PreviewPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

/// Large item preview (Space), floating above the shelf.
/// Opens like the Dock's "genie": emerges from the selected card, stretching upward
/// and widening last, and returns into the card on close.
final class PreviewController {
    private let links: InteractiveLinkPreview

    init(links: InteractiveLinkPreview = .shared) {
        self.links = links
    }

    private var panel: PreviewPanel?
    private var hosting: NSHostingView<PreviewView>?
    /// Changes on every open/close, so a delayed close does not hide a new opening.
    private var generation = 0
    private var isClosing = false

    var isShown: Bool { (panel?.isVisible ?? false) && !isClosing }

    /// - Parameter cardFrame: the selected card's location on screen, where the animation starts.
    func show(_ item: ClipItem, above shelfFrame: NSRect, on screen: NSScreen, from cardFrame: NSRect? = nil) {
        if panel == nil { makePanel(item: item) }
        guard let panel, let hosting else { return }

        let wasShown = isShown
        links.select(item, switching: wasShown)
        generation += 1
        isClosing = false
        hosting.layer?.removeAnimation(forKey: Self.animationKey)
        hosting.layer?.removeAnimation(forKey: Self.fadeKey)

        hosting.rootView = PreviewView(item: item, links: links)
        panel.sharingType = AppSettings.showDuringScreenSharing ? .readOnly : .none

        let available = screen.visibleFrame.maxY - shelfFrame.maxY - 40
        let width = min(760, screen.frame.width - 80)
        let height = max(min(520, available), 200)
        let frame = NSRect(x: screen.frame.midX - width / 2, y: shelfFrame.maxY + 16,
                           width: width, height: height)
        panel.setFrame(frame, display: true)
        panel.orderFront(nil)

        // Changing items while preview is open does not repeat the effect.
        guard !wasShown, let cardFrame, canAnimate else {
            panel.hasShadow = true
            panel.invalidateShadow()
            return
        }
        animate(opening: true, cardFrame: cardFrame, panelFrame: frame, then: nil)
    }

    func hide(cardFrame: NSRect? = nil) {
        links.stop()
        guard let panel, panel.isVisible, !isClosing else { return }
        generation += 1
        let token = generation

        guard let cardFrame, canAnimate else {
            panel.orderOut(nil)
            return
        }
        isClosing = true
        animate(opening: false, cardFrame: cardFrame, panelFrame: panel.frame) { [weak self] in
            guard let self, self.generation == token else { return }
            self.isClosing = false
            self.panel?.orderOut(nil)
            self.hosting?.layer?.removeAnimation(forKey: Self.animationKey)
            self.hosting?.layer?.removeAnimation(forKey: Self.fadeKey)
        }
    }

    // MARK: - Genie animation

    private static let animationKey = "genie"
    private static let fadeKey = "genieFade"

    private var canAnimate: Bool {
        !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }

    /// Grow from the card (or return to it). The window always stays at its
    /// final size; only the layer transforms, so content is not rebuilt every frame.
    private func animate(opening: Bool, cardFrame: NSRect, panelFrame: NSRect, then completion: (() -> Void)?) {
        guard let panel, let layer = hosting?.layer else { completion?(); return }

        let size = layer.bounds.size
        guard size.width > 0, size.height > 0 else { completion?(); return }

        // The layer rotates around its anchor point; the calculation below compensates for that.
        let anchor = CGPoint(x: layer.anchorPoint.x * size.width, y: layer.anchorPoint.y * size.height)
        // Preview foot (bottom edge midpoint) and the card point it emerges from.
        let foot = CGPoint(x: size.width / 2, y: 0)
        let mouth = CGPoint(x: cardFrame.midX - panelFrame.minX,
                            y: cardFrame.maxY - panelFrame.minY - 24)

        let startScaleX = min(max(cardFrame.width / size.width, 0.16), 0.5)
        let startScaleY: CGFloat = 0.05

        let steps = 36
        var transforms: [NSValue] = []
        var opacities: [NSNumber] = []
        for step in 0...steps {
            let t = CGFloat(step) / CGFloat(steps)
            // Height stretches first (with slight overshoot); width follows.
            let riseY = Self.easeOutBack(t, overshoot: 0.9)
            let riseX = pow(Self.easeOutCubic(t), 1.7)
            let move = Self.easeOutCubic(t)

            let sx = startScaleX + (1 - startScaleX) * riseX
            let sy = startScaleY + (1 - startScaleY) * riseY
            let target = CGPoint(x: mouth.x + (foot.x - mouth.x) * move,
                                 y: mouth.y + (foot.y - mouth.y) * move)
            // We want: point = target + S·(p − foot). Around the anchor, this is the translation:
            let tx = target.x - anchor.x - sx * (foot.x - anchor.x)
            let ty = target.y - anchor.y - sy * (foot.y - anchor.y)

            var transform = CATransform3DMakeTranslation(tx, ty, 0)
            transform = CATransform3DScale(transform, sx, sy, 1)
            transforms.append(NSValue(caTransform3D: transform))
            opacities.append(NSNumber(value: Double(min(t / 0.35, 1))))
        }
        if !opening {
            transforms.reverse()
            opacities.reverse()
        }

        let duration: CFTimeInterval = opening ? 0.34 : 0.22

        let move = CAKeyframeAnimation(keyPath: "transform")
        move.values = transforms
        move.duration = duration
        move.calculationMode = .linear
        move.timingFunction = opening ? nil : CAMediaTimingFunction(name: .easeIn)

        let fade = CAKeyframeAnimation(keyPath: "opacity")
        fade.values = opacities
        fade.duration = duration
        fade.calculationMode = .linear
        fade.timingFunction = move.timingFunction

        if !opening {
            // Stay on the last frame until the window leaves the screen.
            for animation in [move, fade] {
                animation.fillMode = .forwards
                animation.isRemovedOnCompletion = false
            }
        }

        // The window shadow is a stationary rectangle: hide it during the effect.
        panel.hasShadow = false
        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak self] in
            if opening {
                self?.panel?.hasShadow = true
                self?.panel?.invalidateShadow()
            }
            completion?()
        }
        layer.add(move, forKey: Self.animationKey)
        layer.add(fade, forKey: Self.fadeKey)
        CATransaction.commit()
    }

    private static func easeOutCubic(_ t: CGFloat) -> CGFloat {
        1 - pow(1 - t, 3)
    }

    private static func easeOutBack(_ t: CGFloat, overshoot: CGFloat) -> CGFloat {
        let c1 = overshoot
        let c3 = c1 + 1
        return 1 + c3 * pow(t - 1, 3) + c1 * pow(t - 1, 2)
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

        // Content goes inside a container: the animated layer belongs to the
        // content, not the window root.
        let container = NSView()
        container.wantsLayer = true
        let hosting = NSHostingView(rootView: PreviewView(item: item, links: links))
        hosting.sizingOptions = []
        hosting.wantsLayer = true
        hosting.frame = container.bounds
        hosting.autoresizingMask = [.width, .height]
        container.addSubview(hosting)
        panel.contentView = container
        self.panel = panel
        self.hosting = hosting
    }
}

struct PreviewView: View {
    let item: ClipItem
    let links: InteractiveLinkPreview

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
            InteractiveLinkView(item: item, preview: links).id(item.uuid)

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
    /// Column of selectable text recognized in the image.
    func recognizedText(_ text: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Text in Image", systemImage: "text.viewfinder")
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

/// Quick Look viewer (the same as Space in Finder) for files.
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
