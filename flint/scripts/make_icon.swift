#!/usr/bin/env swift
import AppKit
import Foundation

guard CommandLine.arguments.count >= 2 else {
    fputs("Usage: make_icon.swift <output.icns>\n", stderr)
    exit(1)
}
let outIcns = URL(fileURLWithPath: CommandLine.arguments[1])
let tmpDir = FileManager.default.temporaryDirectory.appendingPathComponent("flint-\(UUID().uuidString).iconset", isDirectory: true)
try FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(at: tmpDir) }

// Exact Flint logo mark: black macOS squircle, crisp white outlined triangle,
// and three rounded warm-orange spark rays fanning above the apex.
func renderIcon(px: Int) -> Data {
    let s = CGFloat(px)
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: px,
        pixelsHigh: px,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    )!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let ctx = NSGraphicsContext.current!.cgContext
    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)

    // macOS app icon squircle bounds
    let inset = s * 0.088
    let box = CGRect(x: inset, y: inset, width: s - 2 * inset, height: s - 2 * inset)
    let radius = box.width * 0.225
    let squircle = CGPath(roundedRect: box, cornerWidth: radius, cornerHeight: radius, transform: nil)

    // Pure black squircle with subtle edge separation
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -s * 0.014), blur: s * 0.028, color: NSColor.black.withAlphaComponent(0.35).cgColor)
    ctx.addPath(squircle)
    ctx.setFillColor(NSColor(red: 0.02, green: 0.02, blue: 0.025, alpha: 1.0).cgColor)
    ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(squircle)
    ctx.clip()

    let cx = box.midX
    let strokeW = box.width * 0.056

    // White hollow triangle (lower center, matching uploaded logo proportions)
    let triBaseY = box.minY + box.height * 0.275
    let triTopY = box.minY + box.height * 0.545
    let triHalfW = box.width * 0.165

    let tri = CGMutablePath()
    tri.move(to: CGPoint(x: cx, y: triTopY))
    tri.addLine(to: CGPoint(x: cx + triHalfW, y: triBaseY))
    tri.addLine(to: CGPoint(x: cx - triHalfW, y: triBaseY))
    tri.closeSubpath()

    ctx.setStrokeColor(NSColor.white.cgColor)
    ctx.setLineWidth(strokeW)
    ctx.setLineJoin(.round)
    ctx.setLineCap(.round)
    ctx.addPath(tri)
    ctx.strokePath()

    // Three warm-orange rounded spark rays above the triangle apex (#F99E26)
    let sparkColor = NSColor(red: 0.98, green: 0.62, blue: 0.15, alpha: 1.0).cgColor
    ctx.setStrokeColor(sparkColor)
    ctx.setLineWidth(strokeW * 0.88)
    ctx.setLineCap(.round)

    // Center vertical ray
    let cBotY = box.minY + box.height * 0.635
    let cTopY = box.minY + box.height * 0.745
    ctx.move(to: CGPoint(x: cx, y: cBotY))
    ctx.addLine(to: CGPoint(x: cx, y: cTopY))
    ctx.strokePath()

    // Left angled ray
    ctx.move(to: CGPoint(x: cx - box.width * 0.068, y: box.minY + box.height * 0.615))
    ctx.addLine(to: CGPoint(x: cx - box.width * 0.125, y: box.minY + box.height * 0.680))
    ctx.strokePath()

    // Right angled ray
    ctx.move(to: CGPoint(x: cx + box.width * 0.068, y: box.minY + box.height * 0.615))
    ctx.addLine(to: CGPoint(x: cx + box.width * 0.125, y: box.minY + box.height * 0.680))
    ctx.strokePath()

    // Hairline subtle border on squircle
    ctx.addPath(squircle)
    ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.10).cgColor)
    ctx.setLineWidth(max(1.0, s * 0.006))
    ctx.strokePath()
    ctx.restoreGState()

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

let sizes: [(String, Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024),
]

for (name, px) in sizes {
    try renderIcon(px: px).write(to: tmpDir.appendingPathComponent(name))
}

let proc = Process()
proc.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
proc.arguments = ["-c", "icns", tmpDir.path, "-o", outIcns.path]
try proc.run()
proc.waitUntilExit()
if proc.terminationStatus != 0 {
    exit(proc.terminationStatus)
}
print("Generated \(outIcns.path)")
