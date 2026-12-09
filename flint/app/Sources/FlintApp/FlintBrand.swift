import AppKit
import SwiftUI

enum FlintAppearance: String, CaseIterable, Identifiable {
    case dark = "Dark"
    case system = "System"
    case light = "Light"

    var id: String { rawValue }

    var colorScheme: ColorScheme? {
        switch self {
        case .dark: return .dark
        case .light: return .light
        case .system: return nil
        }
    }
}

enum FlintTheme {
    // HeroUI v3 default blue accent (--accent: oklch(0.6204 0.195 253.83))
    static let accent = Color(red: 0.00, green: 0.435, blue: 0.933)
    // Logo spark ray color (used exclusively on the Flint logo mark)
    static let logoRay = Color(red: 0.98, green: 0.62, blue: 0.15)
    static let ready = Color(red: 0.20, green: 0.82, blue: 0.48)
    static let danger = Color(red: 0.92, green: 0.32, blue: 0.30)

    static func canvas(_ scheme: ColorScheme) -> Color {
        // Matches HeroUI dark --background: oklch(12% 0.005 285.823)
        scheme == .dark ? Color(red: 0.055, green: 0.055, blue: 0.063) : Color(nsColor: .windowBackgroundColor)
    }

    static func sidebar(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(red: 0.055, green: 0.055, blue: 0.063) : Color(nsColor: .underPageBackgroundColor)
    }

    static func surface(_ scheme: ColorScheme) -> Color {
        // Matches HeroUI dark --surface: oklch(0.2103 0.0059 285.89)
        scheme == .dark ? Color(red: 0.102, green: 0.102, blue: 0.114) : Color.white
    }

    static func surfaceElevated(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(red: 0.153, green: 0.153, blue: 0.168) : Color.black.opacity(0.06)
    }

    static func border(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color.white.opacity(0.14) : Color.black.opacity(0.08)
    }
}

/// Exact vector mark from the user's Flint logo: hollow white/primary triangle + 3 rounded amber rays.
struct FlintLogoMark: View {
    var size: CGFloat = 18
    var raysLit: Bool = true
    var boxed: Bool = false

    var body: some View {
        if boxed {
            ZStack {
                RoundedRectangle(cornerRadius: size * 0.24, style: .continuous)
                    .fill(Color(red: 0.03, green: 0.03, blue: 0.035))
                    .overlay(
                        RoundedRectangle(cornerRadius: size * 0.24, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.12), lineWidth: 0.75)
                    )
                markCanvas(color: .white)
                    .frame(width: size * 0.68, height: size * 0.68)
            }
            .frame(width: size, height: size)
        } else {
            markCanvas(color: .primary)
                .frame(width: size, height: size)
        }
    }

    private func markCanvas(color: Color) -> some View {
        Canvas { ctx, sz in
            let w = sz.width
            let h = sz.height
            let cx = w * 0.5
            let sw = max(1.35, w * 0.115)

            // Triangle (bottom half)
            var tri = Path()
            tri.move(to: CGPoint(x: cx, y: h * 0.43))
            tri.addLine(to: CGPoint(x: cx + w * 0.30, y: h * 0.90))
            tri.addLine(to: CGPoint(x: cx - w * 0.30, y: h * 0.90))
            tri.closeSubpath()
            ctx.stroke(
                tri,
                with: .color(color),
                style: StrokeStyle(lineWidth: sw, lineCap: .round, lineJoin: .round)
            )

            // Three spark rays fanning above apex
            let rayColor: Color = raysLit ? FlintTheme.logoRay : color.opacity(0.55)
            let rayStyle = StrokeStyle(lineWidth: sw * 0.9, lineCap: .round)

            var cRay = Path()
            cRay.move(to: CGPoint(x: cx, y: h * 0.27))
            cRay.addLine(to: CGPoint(x: cx, y: h * 0.09))
            ctx.stroke(cRay, with: .color(rayColor), style: rayStyle)

            var lRay = Path()
            lRay.move(to: CGPoint(x: cx - w * 0.12, y: h * 0.31))
            lRay.addLine(to: CGPoint(x: cx - w * 0.24, y: h * 0.19))
            ctx.stroke(lRay, with: .color(rayColor), style: rayStyle)

            var rRay = Path()
            rRay.move(to: CGPoint(x: cx + w * 0.12, y: h * 0.31))
            rRay.addLine(to: CGPoint(x: cx + w * 0.24, y: h * 0.19))
            ctx.stroke(rRay, with: .color(rayColor), style: rayStyle)
        }
    }
}

enum FlintMenuBarIcon {
    static func render(running: Bool, busy: Bool) -> NSImage {
        let size = NSSize(width: 18, height: 18)
        let colored = running || busy
        let img = NSImage(size: size, flipped: true) { rect in
            let w = rect.width
            let h = rect.height
            let cx = w * 0.5
            let sw: CGFloat = 1.65

            let tri = NSBezierPath()
            tri.move(to: NSPoint(x: cx, y: h * 0.44))
            tri.line(to: NSPoint(x: cx + w * 0.29, y: h * 0.87))
            tri.line(to: NSPoint(x: cx - w * 0.29, y: h * 0.87))
            tri.close()
            tri.lineWidth = sw
            tri.lineJoinStyle = .round
            tri.lineCapStyle = .round
            (colored ? NSColor.white : NSColor.labelColor).setStroke()
            tri.stroke()

            let rayColor = colored
                ? NSColor(red: 0.98, green: 0.62, blue: 0.15, alpha: 1.0)
                : NSColor.labelColor
            rayColor.setStroke()

            func drawRay(_ x1: CGFloat, _ y1: CGFloat, _ x2: CGFloat, _ y2: CGFloat) {
                let p = NSBezierPath()
                p.move(to: NSPoint(x: x1, y: y1))
                p.line(to: NSPoint(x: x2, y: y2))
                p.lineWidth = sw * 0.92
                p.lineCapStyle = .round
                p.stroke()
            }

            drawRay(cx, h * 0.28, cx, h * 0.10)
            drawRay(cx - w * 0.12, h * 0.31, cx - w * 0.24, h * 0.19)
            drawRay(cx + w * 0.12, h * 0.31, cx + w * 0.24, h * 0.19)
            return true
        }
        // Monochrome template when idle so macOS auto-adapts to light/dark menu bar;
        // lit orange rays when running or downloading.
        img.isTemplate = !colored
        return img
    }
}
