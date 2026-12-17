import AppKit
import SwiftUI

struct CardColors {
    let background: Color
    let foreground: Color
}

/// Ícone e cor de cada app de origem, calculados uma vez e guardados em memória.
enum AppIconCache {
    private static var icons: [String: NSImage] = [:]
    private static var colors: [String: CardColors] = [:]

    static let fallback = CardColors(background: Color(white: 0.26), foreground: .white)

    static func icon(for bundleID: String?) -> NSImage? {
        guard let bundleID else { return nil }
        if let cached = icons[bundleID] { return cached }
        if bundleID == ClipboardMonitor.remoteSourceID {
            // Veio do iPhone/iPad: não há app no Mac, então usa o símbolo do aparelho.
            let configuration = NSImage.SymbolConfiguration(pointSize: 40, weight: .regular)
                .applying(.init(paletteColors: [.white]))
            let symbol = NSImage(systemSymbolName: "iphone.gen3", accessibilityDescription: String(localized: "iPhone or iPad"))?
                .withSymbolConfiguration(configuration)
            icons[bundleID] = symbol
            return symbol
        }
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return nil }
        let icon = NSWorkspace.shared.icon(forFile: url.path)
        icons[bundleID] = icon
        return icon
    }

    /// Cor do cabeçalho do card, tirada da cor predominante do ícone do app.
    static func colors(for bundleID: String?) -> CardColors {
        guard let bundleID else { return fallback }
        if bundleID == ClipboardMonitor.remoteSourceID {
            return CardColors(background: Color(red: 0.35, green: 0.36, blue: 0.85), foreground: .white)
        }
        if let cached = colors[bundleID] { return cached }
        let result = icon(for: bundleID).flatMap(dominantColor(of:)).map(makeColors(from:)) ?? fallback
        colors[bundleID] = result
        return result
    }

    /// Desenha o ícone em 32×32 pixels, agrupa os pixels coloridos por matiz
    /// (12 faixas) e devolve a média da faixa mais frequente. Pixels cinza,
    /// escuros ou transparentes não contam.
    private static func dominantColor(of image: NSImage) -> NSColor? {
        let side = 32
        guard let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        ) else { return nil }

        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        image.draw(in: NSRect(x: 0, y: 0, width: side, height: side))
        NSGraphicsContext.restoreGraphicsState()

        struct Bucket { var red = 0.0, green = 0.0, blue = 0.0, count = 0 }
        var buckets = Array(repeating: Bucket(), count: 12)

        for x in 0..<side {
            for y in 0..<side {
                guard let color = bitmap.colorAt(x: x, y: y),
                      color.alphaComponent > 0.6,
                      color.saturationComponent > 0.3,
                      color.brightnessComponent > 0.25
                else { continue }
                let index = min(Int(color.hueComponent * 12), 11)
                buckets[index].red += color.redComponent
                buckets[index].green += color.greenComponent
                buckets[index].blue += color.blueComponent
                buckets[index].count += 1
            }
        }

        guard let best = buckets.max(by: { $0.count < $1.count }), best.count >= 20 else { return nil }
        let count = Double(best.count)
        return NSColor(deviceRed: best.red / count, green: best.green / count,
                       blue: best.blue / count, alpha: 1)
    }

    private static func makeColors(from color: NSColor) -> CardColors {
        // Garante que a cor não fique escura demais nem estourada.
        let adjusted = NSColor(deviceHue: color.hueComponent,
                               saturation: min(color.saturationComponent * 1.1, 1),
                               brightness: min(max(color.brightnessComponent, 0.45), 0.92),
                               alpha: 1)
        // Texto preto em fundo claro, branco em fundo escuro.
        let luminance = 0.299 * adjusted.redComponent + 0.587 * adjusted.greenComponent
            + 0.114 * adjusted.blueComponent
        return CardColors(background: Color(nsColor: adjusted),
                          foreground: luminance > 0.62 ? Color.black.opacity(0.85) : .white)
    }
}
