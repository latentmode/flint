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

// Render the supplied tile once, including its own background and rounded corners.
let source = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
    .appendingPathComponent("../webui/public/flint.svg")
guard let mark = NSImage(contentsOf: source) else {
    fputs("Cannot load Flint artwork.\n", stderr)
    exit(1)
}

func renderIcon(px: Int) -> Data {
    let s = CGFloat(px)
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
    )!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    // Allow for the transparent edge already present in the 64-unit SVG.
    let inset = (s * 0.0859375).rounded()
    mark.draw(in: NSRect(x: 0, y: 0, width: s, height: s).insetBy(dx: inset, dy: inset))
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
