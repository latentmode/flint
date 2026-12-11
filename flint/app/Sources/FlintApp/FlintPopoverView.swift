import AppKit
import SwiftUI

/// Crisp, native macOS menu bar popover: status + live TPS telemetry, clean model switcher,
/// and vertically stacked native menu actions.
struct FlintPopoverView: View {
    @Bindable var ctrl: FlintController
    @Environment(\.openWindow) private var openWindow
    @Environment(\.colorScheme) private var systemScheme

    private var effectiveScheme: ColorScheme {
        switch ctrl.appearance {
        case .dark: return .dark
        case .light: return .light
        case .system: return systemScheme
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            // Header: Flint mark + wordmark + Start/Stop pill
            HStack(spacing: 8) {
                FlintLogoMark(size: 16, raysLit: ctrl.serverState.isActive)
                Text("Flint")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(.primary)

                statusBadge

                Spacer(minLength: 8)

                Button(action: { ctrl.toggleServer() }) {
                    HStack(spacing: 4) {
                        if ctrl.serverState == .starting {
                            ProgressView()
                                .controlSize(.mini)
                                .scaleEffect(0.68)
                        } else {
                            Image(systemName: ctrl.serverState.isActive ? "stop.fill" : "play.fill")
                                .font(.system(size: 8.5, weight: .semibold))
                        }
                        Text(ctrl.serverState.isActive ? "Stop" : "Start")
                            .font(.system(size: 12, weight: .medium))
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .fixedSize(horizontal: true, vertical: false)
                    .foregroundStyle(ctrl.serverState.isActive ? Color.primary : Color.white)
                    .background(
                        Capsule()
                            .fill(ctrl.serverState.isActive ? FlintTheme.surfaceElevated(effectiveScheme) : FlintTheme.accent)
                    )
                }
                .buttonStyle(.plain)
                .layoutPriority(1)
            }
            .padding(.horizontal, 12)
            .padding(.top, 12)
            .padding(.bottom, 10)

            // Telemetry card + model switcher
            VStack(spacing: 8) {
                tpsCard
                modelSwitcher

                if let dl = ctrl.activeDownload {
                    downloadCard(dl)
                }
            }
            .padding(.horizontal, 10)
            .padding(.bottom, 10)

            Divider()
                .overlay(FlintTheme.border(effectiveScheme))
                .padding(.horizontal, 10)

            // Vertically stacked native macOS menu rows
            VStack(spacing: 2) {
                if ctrl.updateState.hasAvailableUpdate, let latest = ctrl.updateState.latestVersion {
                    let title: String = {
                        switch ctrl.updateState.phase {
                        case .downloading: return "Updating… \(Int(ctrl.updateState.downloadPct))%"
                        case .installing: return "Installing v\(latest)…"
                        default: return "Update to v\(latest)"
                        }
                    }()
                    PopoverMenuRow(
                        title: title,
                        icon: "arrow.down.circle",
                        trailingHint: ctrl.updateState.phase == .available ? "OTA" : nil,
                        scheme: effectiveScheme
                    ) {
                        if ctrl.updateState.phase == .available {
                            ctrl.installUpdate()
                        } else {
                            openMainWindow()
                        }
                    }

                    Divider()
                        .overlay(FlintTheme.border(effectiveScheme).opacity(0.65))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                }

                PopoverMenuRow(
                    title: "Open Flint",
                    icon: "macwindow",
                    trailingHint: "↗",
                    scheme: effectiveScheme,
                    action: openMainWindow
                )

                Divider()
                    .overlay(FlintTheme.border(effectiveScheme).opacity(0.65))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)

                PopoverMenuRow(
                    title: "Quit Flint",
                    icon: nil,
                    trailingHint: "⌘Q",
                    isSecondary: true,
                    scheme: effectiveScheme
                ) {
                    ctrl.stopServer()
                    ctrl.pauseDownload()
                    NSApplication.shared.terminate(nil)
                }
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 6)
        }
        .frame(width: 268)
        .background(FlintTheme.canvas(effectiveScheme))
        .environment(\.colorScheme, effectiveScheme)
        .preferredColorScheme(ctrl.appearance.colorScheme)
        .onAppear {
            ctrl.refreshLocalModels()
        }
    }

    // MARK: - Subviews

    private var statusDotColor: Color {
        switch ctrl.serverState {
        case .running: return (ctrl.isGenerating || ctrl.isPrefilling) ? FlintTheme.accent : FlintTheme.ready
        case .starting: return FlintTheme.accent
        case .error: return FlintTheme.danger
        case .stopped: return Color.secondary.opacity(0.5)
        }
    }

    private var statusBadge: some View {
        HStack(spacing: 4) {
            Circle()
                .fill(statusDotColor)
                .frame(width: 6, height: 6)
            Text(ctrl.serverState.label)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .background(
            Capsule()
                .fill(FlintTheme.surface(effectiveScheme))
        )
    }

    private var tpsCard: some View {
        let displayTps = ctrl.isGenerating ? ctrl.liveTps : (ctrl.sessionTps > 0 ? ctrl.sessionTps : ctrl.liveTps)
        let isError: Bool = {
            if case .error = ctrl.serverState { return true }
            return false
        }()

        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .center, spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    if ctrl.serverState == .running && displayTps > 0.1 {
                        Text(String(format: "%.1f", displayTps))
                            .font(.system(size: 26, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(.primary)
                    } else {
                        Text("0.0")
                            .font(.system(size: 24, weight: .medium, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(.tertiary)
                    }
                    Text("tok/s")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(.secondary)
                }

                Spacer()

                if ctrl.tpsHistory.count >= 2 {
                    TpsSparkline(values: ctrl.tpsHistory)
                        .frame(width: 68, height: 24)
                }
            }

            HStack(spacing: 6) {
                Text(subtitleText)
                    .font(.system(size: 11, weight: isError ? .medium : .regular))
                    .foregroundStyle(isError ? FlintTheme.danger : .secondary)
                    .lineLimit(1)
                    .truncationMode(.tail)

                Spacer()

                if ctrl.serverState == .running {
                    Button(action: { ctrl.copyBaseURL() }) {
                        Text(":\(String(ctrl.port))")
                            .font(.system(size: 11, weight: .medium, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(
                                RoundedRectangle(cornerRadius: 5, style: .continuous)
                                    .fill(FlintTheme.surfaceElevated(effectiveScheme))
                            )
                    }
                    .buttonStyle(.plain)
                    .help("Copy http://127.0.0.1:\(ctrl.port)/v1")
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(FlintTheme.surface(effectiveScheme))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(FlintTheme.border(effectiveScheme), lineWidth: 0.75)
                )
        )
    }

    private var subtitleText: String {
        switch ctrl.serverState {
        case .stopped: return "Server offline"
        case .starting: return ctrl.startupDetail.isEmpty ? "Loading model…" : ctrl.startupDetail
        case .error(let msg): return msg
        case .running:
            if ctrl.isPrefilling {
                return ctrl.prefillTps > 1 ? "Prefilling · \(Int(ctrl.prefillTps)) tok/s" : "Prefilling prompt…"
            }
            if ctrl.isGenerating { return "Generating" }
            if ctrl.totalOutputTokens > 0 { return "\(ctrl.totalOutputTokens) tokens generated" }
            return "Ready for requests"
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
            HStack(spacing: 8) {
                Image(systemName: "cube")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.secondary)
                Text(ctrl.selectedModelDisplayName)
                    .font(.system(size: 12, weight: .medium))
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .foregroundStyle(.primary)
                Spacer()
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(FlintTheme.surface(effectiveScheme))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(FlintTheme.border(effectiveScheme), lineWidth: 0.75)
                    )
            )
            .contentShape(Rectangle())
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
    }

    private func downloadCard(_ dl: DownloadProgress) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Text(dl.repoId.split(separator: "/").last.map(String.init) ?? dl.repoId)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Spacer()
                Text(dl.retrying ? "Retrying" : "\(Int(dl.pct))%")
                    .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                    .foregroundStyle(dl.retrying ? Color.orange : FlintTheme.accent)
                Button(action: { ctrl.pauseDownload() }) {
                    Image(systemName: "pause.fill")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 18, height: 18)
                }
                .buttonStyle(.plain)
                .help("Pause download")
            }
            ProgressView(value: min(100, max(0, dl.pct)), total: 100)
                .tint(dl.retrying ? Color.orange : FlintTheme.accent)
                .controlSize(.mini)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(FlintTheme.surface(effectiveScheme))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(FlintTheme.border(effectiveScheme), lineWidth: 0.75)
                )
        )
    }

    private func openMainWindow() {
        NSApp.setActivationPolicy(.regular)
        openWindow(id: "main")
        NSApp.activate(ignoringOtherApps: true)
    }
}

private struct PopoverMenuRow: View {
    let title: String
    let icon: String?
    let trailingHint: String?
    var isSecondary: Bool = false
    let scheme: ColorScheme
    let action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let icon {
                    Image(systemName: icon)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(isHovering ? .primary : .secondary)
                        .frame(width: 15)
                }
                Text(title)
                    .font(.system(size: 12.5, weight: isSecondary ? .regular : .medium))
                    .foregroundStyle(isSecondary && !isHovering ? .secondary : .primary)
                Spacer()
                if let trailingHint {
                    Text(trailingHint)
                        .font(.system(size: 11, weight: .regular))
                        .foregroundStyle(.tertiary)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(isHovering ? FlintTheme.surfaceElevated(scheme) : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            isHovering = hovering
        }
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
                        colors: [FlintTheme.accent.opacity(0.28), FlintTheme.accent.opacity(0.0)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )

                Path { p in
                    guard let first = pts.first else { return }
                    p.move(to: first)
                    for pt in pts.dropFirst() { p.addLine(to: pt) }
                }
                .stroke(FlintTheme.accent, style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
            }
        }
    }
}
