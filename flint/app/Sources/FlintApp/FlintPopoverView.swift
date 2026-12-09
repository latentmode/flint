import AppKit
import SwiftUI

/// Minimal floating menu bar popover: status, live TPS + sparkline, model switcher, and Open Flint.
struct FlintPopoverView: View {
    @Bindable var ctrl: FlintController
    @Environment(\.openWindow) private var openWindow
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(spacing: 0) {
            // Top bar: brand + live state + Start/Stop
            HStack(spacing: 8) {
                FlintLogoMark(size: 17, raysLit: ctrl.serverState.isActive)
                Text("Flint")
                    .font(.system(size: 13, weight: .semibold))
                Circle()
                    .fill(statusDotColor)
                    .frame(width: 6, height: 6)
                Spacer()
                Button(action: { ctrl.toggleServer() }) {
                    HStack(spacing: 4) {
                        if ctrl.serverState == .starting {
                            ProgressView()
                                .controlSize(.mini)
                                .scaleEffect(0.7)
                        } else {
                            Image(systemName: ctrl.serverState.isActive ? "stop.fill" : "play.fill")
                                .font(.system(size: 8.5, weight: .bold))
                        }
                        Text(ctrl.serverState.isActive ? "Stop" : "Start")
                            .font(.system(size: 11.5, weight: .medium))
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4.5)
                    .foregroundStyle(ctrl.serverState.isActive ? Color.primary : Color.black)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(ctrl.serverState.isActive ? FlintTheme.surfaceElevated(scheme) : FlintTheme.ember)
                    )
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)

            Divider().opacity(0.35)

            VStack(spacing: 10) {
                // Hero TPS telemetry card
                tpsCard

                // Compact model switcher
                modelSwitcher

                // Active download strip (only while downloading)
                if let dl = ctrl.activeDownload {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(dl.repoId.split(separator: "/").last.map(String.init) ?? dl.repoId)
                                .font(.system(size: 10.5, weight: .medium))
                                .lineLimit(1)
                            Spacer()
                            Text("\(Int(dl.pct))%")
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundStyle(FlintTheme.ember)
                        }
                        ProgressView(value: min(100, max(0, dl.pct)), total: 100)
                            .tint(FlintTheme.ember)
                            .controlSize(.mini)
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 7)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(FlintTheme.surface(scheme))
                            .overlay(
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .strokeBorder(FlintTheme.border(scheme), lineWidth: 0.75)
                            )
                    )
                }
            }
            .padding(12)

            Divider().opacity(0.35)

            // Clean footer
            HStack {
                Button(action: openMainWindow) {
                    HStack(spacing: 5) {
                        Image(systemName: "macwindow")
                            .font(.system(size: 11))
                        Text("Open Flint")
                            .font(.system(size: 11.5, weight: .medium))
                    }
                    .foregroundStyle(.primary)
                }
                .buttonStyle(.plain)

                Spacer()

                Button("Quit") {
                    ctrl.stopServer()
                    ctrl.cancelDownload()
                    NSApplication.shared.terminate(nil)
                }
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
        }
        .frame(width: 274)
        .background(FlintTheme.canvas(scheme))
        .preferredColorScheme(ctrl.appearance.colorScheme)
        .onAppear {
            ctrl.refreshLocalModels()
        }
    }

    private var statusDotColor: Color {
        switch ctrl.serverState {
        case .running: return ctrl.isGenerating ? FlintTheme.ember : FlintTheme.ready
        case .starting: return FlintTheme.ember
        case .error: return FlintTheme.danger
        case .stopped: return Color.secondary.opacity(0.45)
        }
    }

    private var tpsCard: some View {
        let displayTps = ctrl.isGenerating ? ctrl.liveTps : (ctrl.sessionTps > 0 ? ctrl.sessionTps : ctrl.liveTps)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                if ctrl.serverState == .running && displayTps > 0.1 {
                    Text(String(format: "%.1f", displayTps))
                        .font(.system(size: 28, weight: .medium, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.primary)
                    Text("tok/s")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(.secondary)
                } else {
                    Text("—")
                        .font(.system(size: 26, weight: .regular, design: .rounded))
                        .foregroundStyle(.tertiary)
                    Text("tok/s")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.tertiary)
                }
                Spacer()
                if ctrl.tpsHistory.count >= 2 {
                    TpsSparkline(values: ctrl.tpsHistory)
                        .frame(width: 72, height: 26)
                }
            }

            HStack(spacing: 6) {
                Text(subtitleText)
                    .font(.system(size: 10.5, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer()
                if ctrl.serverState == .running {
                    Button(action: { ctrl.copyBaseURL() }) {
                        Text(":\(ctrl.port)")
                            .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .help("Copy http://127.0.0.1:\(ctrl.port)/v1")
                }
            }
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(FlintTheme.surface(scheme))
                .overlay(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .strokeBorder(FlintTheme.border(scheme), lineWidth: 0.75)
                )
        )
    }

    private var subtitleText: String {
        switch ctrl.serverState {
        case .stopped: return "Offline"
        case .starting: return "Loading model…"
        case .error(let msg): return msg
        case .running:
            if ctrl.isGenerating { return "Generating" }
            if ctrl.totalOutputTokens > 0 { return "\(ctrl.totalOutputTokens) tokens · Ready" }
            return "Ready"
        }
    }

    private var modelSwitcher: some View {
        Menu {
            if ctrl.installedModels.isEmpty {
                Button("Download Qwen4-35B-A3B-Q4X-min…") {
                    openMainWindow()
                }
            } else {
                ForEach(ctrl.installedModels) { model in
                    Button(action: { ctrl.selectModel(model.id) }) {
                        HStack {
                            Text(model.name)
                            if model.id == ctrl.selectedModelId {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
                Divider()
                Button("Manage Models…") { openMainWindow() }
            }
        } label: {
            HStack(spacing: 6) {
                Text(ctrl.selectedModelDisplayName)
                    .font(.system(size: 11.5, weight: .medium))
                    .lineLimit(1)
                    .foregroundStyle(.primary)
                Spacer()
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 6.5)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(FlintTheme.surface(scheme))
                    .overlay(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .strokeBorder(FlintTheme.border(scheme), lineWidth: 0.75)
                    )
            )
        }
        .menuStyle(.borderlessButton)
    }

    private func openMainWindow() {
        NSApp.setActivationPolicy(.regular)
        openWindow(id: "main")
        NSApp.activate(ignoringOtherApps: true)
    }
}

struct TpsSparkline: View {
    let values: [Double]

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let minV = (values.min() ?? 0) * 0.85
            let maxV = max((values.max() ?? 1), minV + 1)
            let span = maxV - minV

            let pts: [CGPoint] = values.enumerated().map { idx, v in
                let x = values.count > 1 ? CGFloat(idx) / CGFloat(values.count - 1) * w : w
                let y = h - CGFloat((v - minV) / span) * (h - 4) - 2
                return CGPoint(x: x, y: y)
            }

            ZStack {
                Path { p in
                    guard let first = pts.first else { return }
                    p.move(to: CGPoint(x: first.x, y: h))
                    for pt in pts { p.addLine(to: pt) }
                    if let last = pts.last { p.addLine(to: CGPoint(x: last.x, y: h)) }
                    p.closeSubpath()
                }
                .fill(
                    LinearGradient(
                        colors: [FlintTheme.ember.opacity(0.26), FlintTheme.ember.opacity(0.0)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )

                Path { p in
                    guard let first = pts.first else { return }
                    p.move(to: first)
                    for pt in pts.dropFirst() { p.addLine(to: pt) }
                }
                .stroke(FlintTheme.ember, style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
            }
        }
    }
}
