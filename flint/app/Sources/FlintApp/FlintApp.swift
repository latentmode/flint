import AppKit
import SwiftUI

@main
struct FlintApp: App {
    @State private var controller = FlintController()

    var body: some Scene {
        MenuBarExtra {
            FlintPopoverView(ctrl: controller)
        } label: {
            HStack(spacing: 3) {
                Image(nsImage: Self.menuBarIcon(running: controller.serverState == .running, busy: controller.serverState == .starting || controller.activeDownload != nil))
                if let dl = controller.activeDownload {
                    Text("\(Int(dl.pct))%")
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                }
            }
        }
        .menuBarExtraStyle(.window)
    }

    private static func menuBarIcon(running: Bool, busy: Bool) -> NSImage {
        let size = NSSize(width: 18, height: 18)
        let img = NSImage(size: size, flipped: false) { rect in
            let w = rect.width
            let h = rect.height
            let path = NSBezierPath()
            path.move(to: NSPoint(x: w * 0.54, y: h * 0.94))
            path.line(to: NSPoint(x: w * 0.84, y: h * 0.56))
            path.line(to: NSPoint(x: w * 0.58, y: h * 0.52))
            path.line(to: NSPoint(x: w * 0.46, y: h * 0.06))
            path.line(to: NSPoint(x: w * 0.16, y: h * 0.44))
            path.line(to: NSPoint(x: w * 0.42, y: h * 0.48))
            path.close()

            if running {
                NSColor.labelColor.setFill()
                path.fill()
                let dot = NSBezierPath(ovalIn: NSRect(x: w - 5.5, y: 1.0, width: 4.5, height: 4.5))
                NSColor(red: 0.18, green: 0.80, blue: 0.46, alpha: 1.0).setFill()
                dot.fill()
            } else if busy {
                NSColor(red: 0.96, green: 0.58, blue: 0.14, alpha: 1.0).setFill()
                path.fill()
            } else {
                NSColor.labelColor.setFill()
                path.fill()
            }
            return true
        }
        // Only use template rendering when idle so the running emerald dot & busy ember stay crisp
        img.isTemplate = (!running && !busy)
        return img
    }
}
