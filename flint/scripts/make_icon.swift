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

    // Standard macOS icon padding (~10% margin)
    let inset = s * 0.095
    let box = CGRect(x: inset, y: inset, width: s - 2 * inset, height: s - 2 * inset)
    let radius = box.width * 0.225
    let squircle = CGPath(roundedRect: box, cornerWidth: radius, cornerHeight: radius, transform: nil)

    // Subtle drop shadow
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -s * 0.018), blur: s * 0.032, color: NSColor.black.withAlphaComponent(0.35).cgColor)
    ctx.addPath(squircle)
    ctx.setFillColor(NSColor(red: 0.09, green: 0.09, blue: 0.10, alpha: 1.0).cgColor)
    ctx.fillPath()
    ctx.restoreGState()

    // Clip to squircle for interior gradients
    ctx.saveGState()
    ctx.addPath(squircle)
    ctx.clip()

    // Deep obsidian linear gradient
    let cs = CGColorSpaceCreateDeviceRGB()
    let bgGrad = CGGradient(
        colorsSpace: cs,
        colors: [
            NSColor(red: 0.16, green: 0.16, blue: 0.18, alpha: 1.0).cgColor,
            NSColor(red: 0.07, green: 0.07, blue: 0.08, alpha: 1.0).cgColor,
        ] as CFArray,
        locations: [0.0, 1.0]
    )!
    ctx.drawLinearGradient(bgGrad, start: CGPoint(x: s * 0.5, y: box.maxY), end: CGPoint(x: s * 0.5, y: box.minY), options: [])

    // Subtle warm ember ambient glow behind spark
    let glowGrad = CGGradient(
        colorsSpace: cs,
        colors: [
            NSColor(red: 0.98, green: 0.58, blue: 0.12, alpha: 0.28).cgColor,
            NSColor(red: 0.98, green: 0.58, blue: 0.12, alpha: 0.0).cgColor,
        ] as CFArray,
        locations: [0.0, 1.0]
    )!
    let center = CGPoint(x: s * 0.5, y: s * 0.5)
    ctx.drawRadialGradient(glowGrad, startCenter: center, startRadius: 0, endCenter: center, endRadius: box.width * 0.48, options: [])

    // Faceted Flint spark geometry
    let sw = box.width * 0.56
    let sh = box.height * 0.62
    let ox = box.midX - sw * 0.5
    let oy = box.midY - sh * 0.5
    let spark = CGMutablePath()
    spark.move(to: CGPoint(x: ox + sw * 0.54, y: oy + sh * 0.98))
    spark.addLine(to: CGPoint(x: ox + sw * 0.90, y: oy + sh * 0.56))
    spark.addLine(to: CGPoint(x: ox + sw * 0.59, y: oy + sh * 0.51))
    spark.addLine(to: CGPoint(x: ox + sw * 0.46, y: oy + sh * 0.02))
    spark.addLine(to: CGPoint(x: ox + sw * 0.10, y: oy + sh * 0.44))
    spark.addLine(to: CGPoint(x: ox + sw * 0.41, y: oy + sh * 0.49))
    spark.closeSubpath()

    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -s * 0.01), blur: s * 0.04, color: NSColor(red: 1.0, green: 0.55, blue: 0.08, alpha: 0.45).cgColor)
    ctx.addPath(spark)
    ctx.clip()
    let sparkGrad = CGGradient(
        colorsSpace: cs,
        colors: [
            NSColor(red: 1.00, green: 0.86, blue: 0.42, alpha: 1.0).cgColor,
            NSColor(red: 0.97, green: 0.58, blue: 0.14, alpha: 1.0).cgColor,
            NSColor(red: 0.88, green: 0.36, blue: 0.08, alpha: 1.0).cgColor,
        ] as CFArray,
        locations: [0.0, 0.55, 1.0]
    )!
    ctx.drawLinearGradient(sparkGrad, start: CGPoint(x: ox + sw * 0.5, y: oy + sh), end: CGPoint(x: ox + sw * 0.5, y: oy), options: [])
    ctx.restoreGState()

    // Crisp specular inner rim
    ctx.addPath(squircle)
    ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.14).cgColor)
    ctx.setLineWidth(max(1.0, s * 0.008))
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
