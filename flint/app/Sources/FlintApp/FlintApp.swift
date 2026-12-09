import AppKit
import SwiftUI

final class FlintAppDelegate: NSObject, NSApplicationDelegate {
    var onTerminate: (() -> Void)?

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        // Keep Flint alive in the menu bar when the main window is closed,
        // and return cleanly to accessory mode so the Dock stays uncluttered.
        NSApp.setActivationPolicy(.accessory)
        return false
    }

    func applicationWillTerminate(_ notification: Notification) {
        onTerminate?()
    }
}

@main
struct FlintApp: App {
    @NSApplicationDelegateAdaptor(FlintAppDelegate.self) private var delegate
    @State private var controller = FlintController()

    var body: some Scene {
        // Minimal floating status-bar popover
        MenuBarExtra {
            FlintPopoverView(ctrl: controller)
                .onAppear {
                    wireTermination()
                }
        } label: {
            HStack(spacing: 4) {
                Image(nsImage: FlintMenuBarIcon.render(
                    running: controller.serverState == .running,
                    busy: controller.serverState == .starting || controller.activeDownload != nil
                ))
                if let dl = controller.activeDownload {
                    Text("\(Int(dl.pct))%")
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                } else if controller.serverState == .running && controller.isGenerating && controller.liveTps > 0.1 {
                    Text(String(format: "%.0f t/s", controller.liveTps))
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                }
            }
        }
        .menuBarExtraStyle(.window)

        // Full native macOS management window (HeroUI v3 via WKWebView)
        Window("Flint", id: "main") {
            FlintWindowView(ctrl: controller)
                .onAppear {
                    wireTermination()
                }
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 840, height: 540)
        .windowResizability(.contentMinSize)
    }

    private func wireTermination() {
        let ctrl = controller
        delegate.onTerminate = {
            MainActor.assumeIsolated {
                ctrl.stopServer()
                ctrl.pauseDownload()
            }
        }
    }
}
