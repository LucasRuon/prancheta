#!/usr/bin/env swift
// Draw the Prancheta icon in code and build AppIcon.appiconset.
//
// Usage: swift scripts/generate-icon.swift [appiconset-folder] [--preview file.png]
// Without arguments, write to Prancheta/Assets.xcassets/AppIcon.appiconset.

import AppKit

// MARK: - Drawing (coordinates in a 1024 × 1024 frame, origin at bottom left)

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
}

func gradient(_ stops: [(UInt32, CGFloat)]) -> CGGradient {
    CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: stops.map { color($0.0) } as CFArray,
               locations: stops.map { $0.1 })!
}

func roundedRect(_ rect: CGRect, _ radius: CGFloat) -> CGPath {
    CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
}

func draw(in ctx: CGContext) {
    // Icon body: the standard macOS "squircle" (824 pt within 1024, margin of 100).
    let body = CGRect(x: 100, y: 100, width: 824, height: 824)
    let bodyPath = roundedRect(body, 186)

    // Outer shadow.
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -14), blur: 34, color: color(0x000000, 0.38))
    ctx.setFillColor(color(0x3B3FD8))
    ctx.addPath(bodyPath)
    ctx.fillPath()
    ctx.restoreGState()

    // Gradient background (blue → violet).
    ctx.saveGState()
    ctx.addPath(bodyPath)
    ctx.clip()
    ctx.drawLinearGradient(gradient([(0x5CA2FF, 0), (0x4B63F0, 0.55), (0x3A2BC9, 1)]),
                           start: CGPoint(x: 300, y: 924), end: CGPoint(x: 724, y: 100),
                           options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    // Soft highlight at the top.
    ctx.drawRadialGradient(
        CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                   colors: [color(0xFFFFFF, 0.28), color(0xFFFFFF, 0)] as CFArray, locations: [0, 1])!,
        startCenter: CGPoint(x: 400, y: 900), startRadius: 0,
        endCenter: CGPoint(x: 400, y: 900), endRadius: 620, options: [])
    ctx.restoreGState()

    // Thin inner border to add depth.
    ctx.saveGState()
    ctx.addPath(roundedRect(body.insetBy(dx: 1.5, dy: 1.5), 184.5))
    ctx.setStrokeColor(color(0xFFFFFF, 0.22))
    ctx.setLineWidth(3)
    ctx.strokePath()
    ctx.restoreGState()

    // Tilted rear card: recalls the history of copied items.
    ctx.saveGState()
    ctx.translateBy(x: 512, y: 470)
    ctx.rotate(by: 8 * .pi / 180)
    ctx.setShadow(offset: CGSize(width: 0, height: -8), blur: 22, color: color(0x10104A, 0.30))
    ctx.setFillColor(color(0xFFFFFF, 0.42))
    ctx.addPath(roundedRect(CGRect(x: -220, y: -280, width: 440, height: 560), 52))
    ctx.fillPath()
    ctx.restoreGState()

    // The clipboard (white board).
    let board = CGRect(x: 292, y: 178, width: 440, height: 572)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -16), blur: 34, color: color(0x10104A, 0.42))
    ctx.setFillColor(color(0xFFFFFF))
    ctx.addPath(roundedRect(board, 54))
    ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(roundedRect(board, 54))
    ctx.clip()
    ctx.drawLinearGradient(gradient([(0xFFFFFF, 0), (0xE9EDFB, 1)]),
                           start: CGPoint(x: 512, y: board.maxY), end: CGPoint(x: 512, y: board.minY), options: [])
    ctx.restoreGState()

    // Text lines.
    let lines: [(width: CGFloat, hex: UInt32)] = [
        (300, 0x4B63F0), (236, 0xB6BEDA), (300, 0xB6BEDA), (176, 0xB6BEDA), (262, 0xB6BEDA),
    ]
    var y: CGFloat = 626
    for line in lines {
        ctx.setFillColor(color(line.hex))
        ctx.addPath(roundedRect(CGRect(x: 352, y: y, width: line.width, height: 30), 15))
        ctx.fillPath()
        y -= 78
    }

    // Metal clip at the top.
    let clip = CGRect(x: 392, y: 690, width: 240, height: 120)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -8), blur: 16, color: color(0x000000, 0.35))
    ctx.setFillColor(color(0x2A2F45))
    ctx.addPath(roundedRect(clip, 40))
    ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(roundedRect(clip, 40))
    ctx.clip()
    ctx.drawLinearGradient(gradient([(0x5A6280, 0), (0x2C3148, 0.55), (0x1B1F33, 1)]),
                           start: CGPoint(x: 512, y: clip.maxY), end: CGPoint(x: 512, y: clip.minY), options: [])
    ctx.restoreGState()

    // Clip hole.
    ctx.setFillColor(color(0xD7DCF0))
    ctx.addPath(roundedRect(CGRect(x: 462, y: 742, width: 100, height: 34), 17))
    ctx.fillPath()
    ctx.setFillColor(color(0x8F98BD))
    ctx.addPath(roundedRect(CGRect(x: 462, y: 742, width: 100, height: 10), 5))
    ctx.fillPath()
}

// MARK: - Output

func renderPNG(pixels: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
                               bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    let context = NSGraphicsContext(bitmapImageRep: rep)!
    context.cgContext.interpolationQuality = .high
    context.cgContext.scaleBy(x: CGFloat(pixels) / 1024, y: CGFloat(pixels) / 1024)
    draw(in: context.cgContext)
    return rep.representation(using: .png, properties: [:])!
}

var arguments = Array(CommandLine.arguments.dropFirst())
if let flag = arguments.firstIndex(of: "--preview"), flag + 1 < arguments.count {
    try renderPNG(pixels: 1024).write(to: URL(fileURLWithPath: arguments[flag + 1]))
    exit(0)
}

let folder = URL(fileURLWithPath: arguments.first ?? "Prancheta/Assets.xcassets/AppIcon.appiconset", isDirectory: true)
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

// Sizes required by macOS: 16, 32, 128, 256 and 512 points, at 1x and 2x.
var images: [[String: String]] = []
for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let name = "icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"
        try renderPNG(pixels: points * scale).write(to: folder.appending(path: name))
        images.append(["idiom": "mac", "size": "\(points)x\(points)", "scale": "\(scale)x", "filename": name])
    }
}
let contents: [String: Any] = ["images": images, "info": ["author": "xcode", "version": 1]]
try JSONSerialization.data(withJSONObject: contents, options: [.prettyPrinted, .sortedKeys])
    .write(to: folder.appending(path: "Contents.json"))

try """
{
  "info" : {
    "author" : "xcode",
    "version" : 1
  }
}

""".write(to: folder.deletingLastPathComponent().appending(path: "Contents.json"), atomically: true, encoding: .utf8)
print("Icon generated at \(folder.path)")
