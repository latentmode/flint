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

@MainActor
private enum FlintArtwork {
    static let image: NSImage = {
        if let url = Bundle.main.resourceURL?.appendingPathComponent("webui/flint.svg"),
           let image = NSImage(contentsOf: url) {
            return image
        }
        return NSWorkspace.shared.icon(forFile: Bundle.main.bundlePath)
    }()
}

struct FlintLogoMark: View {
    let size: CGFloat
    let active: Bool

    var body: some View {
        Image(nsImage: FlintArtwork.image)
            .resizable()
            .frame(width: size, height: size)
            .saturation(active ? 1 : 0.65)
            .accessibilityHidden(true)
    }
}

@MainActor
enum FlintMenuBarIcon {
    static func render(running: Bool, busy: Bool) -> NSImage {
        running || busy ? active : idle
    }

    private static let active = icon(opacity: 1)
    private static let idle = icon(opacity: 0.76)

    private static func icon(opacity: CGFloat) -> NSImage {
        let image = FlintArtwork.image
        return NSImage(size: NSSize(width: 18, height: 18), flipped: false) { rect in
            image.draw(in: rect, from: .zero, operation: .sourceOver, fraction: opacity)
            return true
        }
    }
}
