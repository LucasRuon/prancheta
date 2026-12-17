import AppKit
import SwiftUI

/// Translucent, blurred macOS background (the same glass effect as system panels).
struct VisualEffectBackground: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .hudWindow
        view.blendingMode = .behindWindow
        view.state = .active
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}

/// "3 minutes ago", "now"...
enum RelativeTime {
    static func string(for date: Date) -> String {
        if Date.now.timeIntervalSince(date) < 10 { return String(localized: "now", comment: "Card date: copied a few seconds ago") }
        return AppLanguage.relativeDate(date, language: .current)
    }
}

extension Color {
    /// Color from "#RRGGBB".
    init(hex: String) {
        let digits = hex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        let value = UInt64(digits, radix: 16) ?? 0
        self.init(.sRGB,
                  red: Double((value >> 16) & 0xFF) / 255,
                  green: Double((value >> 8) & 0xFF) / 255,
                  blue: Double(value & 0xFF) / 255)
    }
}

/// Checkerboard background, to reveal transparent parts of an image.
struct Checkerboard: View {
    var squareSize: CGFloat = 8

    var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(white: 0.16)))
            let columns = Int(size.width / squareSize) + 1
            let rows = Int(size.height / squareSize) + 1
            for row in 0..<rows {
                for column in 0..<columns where (row + column).isMultiple(of: 2) {
                    let rect = CGRect(x: CGFloat(column) * squareSize, y: CGFloat(row) * squareSize,
                                      width: squareSize, height: squareSize)
                    context.fill(Path(rect), with: .color(Color(white: 0.22)))
                }
            }
        }
    }
}
