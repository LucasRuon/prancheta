import SwiftUI

/// A history card: header in the source app's color, content and footer.
struct ClipCardView: View {
    let item: ClipItem
    let isSelected: Bool
    /// Position in multiple selection (1, 2, 3…): the order items will be pasted.
    var selectionNumber: Int?
    let shortcutLabel: String?
    /// The name is being edited in the header itself.
    var isRenaming = false
    var onRename: (String) -> Void = { _ in }

    static let size = CGSize(width: 230, height: 272)
    private let corner: CGFloat = 12

    /// Sensitive data stays hidden until the mouse hovers over it.
    @State private var isHovering = false

    var body: some View {
        VStack(spacing: 0) {
            header
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            if item.kind != .link { footer }
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .background(Color(white: 0.13))
        .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: corner, style: .continuous)
                .strokeBorder(isSelected ? Color.accentColor : Color.white.opacity(0.07),
                              lineWidth: isSelected ? 3 : 1)
        }
        .overlay(alignment: .bottomTrailing) {
            if let selectionNumber {
                Text(verbatim: "\(selectionNumber)")
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .frame(minWidth: 22, minHeight: 22)
                    .background(Color.accentColor, in: Capsule())
                    .padding(8)
            }
        }
        .shadow(color: .black.opacity(0.3), radius: 6, y: 3)
        .contentShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
        .onHover { isHovering = $0 }
        // Links copied before this version fetch their previews when shown.
        .task {
            if item.sensitiveKind == nil { LinkPreviewService.shared.fetchIfNeeded(item) }
        }
    }

    // MARK: - Header

    private var header: some View {
        let colors = AppIconCache.colors(for: item.sourceAppBundleID)

        return VStack(alignment: .leading, spacing: 1) {
            HStack(spacing: 4) {
                if item.isFavorite {
                    Image(systemName: "star.fill").font(.system(size: 10))
                }
                if item.sensitiveKind != nil {
                    Image(systemName: "lock.fill").font(.system(size: 10))
                }
                if isRenaming {
                    InlineNameField(initialText: item.title ?? "", placeholder: item.kind.label, onFinish: onRename)
                } else {
                    Text(item.title ?? item.sensitiveKind?.label ?? item.kind.label)
                        .font(.system(size: 13, weight: .semibold))
                        .lineLimit(1)
                }
            }
            // Update "X minutes ago" every 30 seconds.
            TimelineView(.periodic(from: .now, by: 30)) { _ in
                Text(RelativeTime.string(for: item.createdAt))
                    .font(.system(size: 11))
                    .opacity(0.8)
            }
        }
        .padding(.leading, 10)
        .padding(.trailing, 56)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .frame(height: 48)
        .background(colors.background)
        .overlay(alignment: .trailing) {
            if let icon = AppIconCache.icon(for: item.sourceAppBundleID) {
                Image(nsImage: icon)
                    .resizable()
                    .frame(width: 56, height: 56)
                    .offset(x: 10, y: 6)
                    .help(item.sourceAppName ?? "")
            }
        }
        .foregroundStyle(colors.foreground)
        .clipped()
    }

    // MARK: - Content

    @ViewBuilder
    private var content: some View {
        if let sensitive = item.sensitiveKind, !isHovering {
            maskedContent(sensitive)
        } else {
            plainContent
        }
    }

    private func maskedContent(_ kind: SensitiveKind) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(SensitiveDetector.masked(item.text, kind: kind))
                .font(.system(size: 14, weight: .medium, design: .monospaced))
                .foregroundStyle(.white.opacity(0.9))
                .lineLimit(2)
            Label("Hover to see", systemImage: "eye")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
        }
        .padding(10)
    }

    @ViewBuilder
    private var plainContent: some View {
        switch item.kind {
        case .text:
            Text(item.text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(600))
                .font(.system(size: 12))
                .foregroundStyle(.white.opacity(0.92))
                .lineLimit(9)
                .padding(10)

        case .link:
            // Page image above; title and address below.
            VStack(alignment: .leading, spacing: 0) {
                Color.black.opacity(0.25).overlay {
                    if let image = Thumbnails.linkImage(for: item) {
                        Image(nsImage: image)
                            .resizable()
                            .scaledToFill()
                    } else {
                        Image(systemName: "link")
                            .font(.system(size: 26, weight: .medium))
                            .foregroundStyle(.secondary)
                    }
                }
                .clipped()

                VStack(alignment: .leading, spacing: 2) {
                    Text(item.linkTitle ?? item.linkURL?.host() ?? item.text)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    HStack(spacing: 4) {
                        Text(displayAddress)
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                        let trackers = LinkCleaner.trackerCount(item.text)
                        if trackers > 0 {
                            Spacer(minLength: 2)
                            Label(String(trackers), systemImage: "eye.trianglebadge.exclamationmark")
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(.orange)
                                .help(trackers == 1 ? String(localized: "1 tracker in the link") : String(localized: "\(trackers) trackers in the link"))
                        }
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
            }

        case .image:
            // Checkerboard behind, to reveal transparent areas.
            ZStack {
                Checkerboard()
                if let image = Thumbnails.image(for: item) {
                    Image(nsImage: image)
                        .resizable()
                        .scaledToFit()
                        .padding(8)
                }
            }
            .clipped()

        case .file:
            let urls = item.fileURLs
            if urls.count == 1, let image = Thumbnails.fileImage(at: urls[0]) {
                // Image file: show the image itself.
                ZStack {
                    Checkerboard()
                    Image(nsImage: image)
                        .resizable()
                        .scaledToFit()
                        .padding(8)
                }
                .clipped()
            } else {
                fileIcons(urls)
            }
        }
    }

    private func fileIcons(_ urls: [URL]) -> some View {
        let missing = !urls.contains { FileManager.default.fileExists(atPath: $0.path) }
        return VStack(spacing: 8) {
            if missing {
                Image(systemName: "questionmark.folder")
                    .font(.system(size: 40))
                    .foregroundStyle(.secondary)
            } else if let first = urls.first {
                Image(nsImage: NSWorkspace.shared.icon(forFile: first.path))
                    .resizable()
                    .frame(width: 64, height: 64)
            }
            Text(urls.map(\.lastPathComponent).joined(separator: ", "))
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.white.opacity(missing ? 0.5 : 0.92))
                .multilineTextAlignment(.center)
                .lineLimit(3)
            if missing {
                Text("The file is no longer available")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Footer

    private var footer: some View {
        ZStack {
            if let expiresAt = item.expiresAt {
                // Countdown until the item deletes itself.
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    Label(Self.countdown(until: expiresAt, now: context.date), systemImage: "timer")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.orange)
                }
            } else {
                Text(footerText)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .padding(.horizontal, 30)
            }

            HStack(spacing: 3) {
                // Dots in the colors of pinboards containing the item.
                ForEach(item.pinboards.prefix(4)) { pinboard in
                    Circle().fill(Color(hex: pinboard.colorHex)).frame(width: 7, height: 7)
                }
                if item.ocrText != nil {
                    Image(systemName: "text.viewfinder")
                        .font(.system(size: 10))
                        .foregroundStyle(.tertiary)
                        .help("Recognized text: shows up in search")
                }
                Spacer()
                if let shortcutLabel {
                    Text(shortcutLabel)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.tertiary)
                }
            }
            .padding(.horizontal, 10)
        }
        .frame(height: 28)
    }

    /// "developer.apple.com/swiftui", without "https://www.".
    private var displayAddress: String {
        guard let url = item.linkURL, let host = url.host() else { return item.text }
        let shortHost = host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
        let path = url.path() == "/" ? "" : url.path()
        return shortHost + path
    }

    /// "deletes in 4:32"
    static func countdown(until date: Date, now: Date) -> String {
        let seconds = max(Int(date.timeIntervalSince(now)), 0)
        let time = "\(seconds / 60):" + String(format: "%02d", seconds % 60)
        return String(localized: "erases in \(time)")
    }

    private var footerText: String {
        switch item.kind {
        case .text:
            let count = item.text.count
            return count == 1 ? String(localized: "1 character") : String(localized: "\(count.formatted()) characters")
        case .link:
            return item.sourceAppName ?? String(localized: "Link")
        case .image:
            return Thumbnails.pixelSize(for: item) ?? String(localized: "Image")
        case .file:
            let urls = item.fileURLs
            return urls.count == 1 ? urls[0].lastPathComponent : String(localized: "\(urls.count) files")
        }
    }
}
