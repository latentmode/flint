import AppKit
import SwiftUI

// Sharp geometric Flint spark glyph (rendered natively in SwiftUI)
struct FlintSparkShape: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width
        let h = rect.height
        var p = Path()
        // Crisp faceted diamond-spark silhouette
        p.move(to: CGPoint(x: w * 0.54, y: h * 0.04))
        p.addLine(to: CGPoint(x: w * 0.86, y: h * 0.44))
        p.addLine(to: CGPoint(x: w * 0.58, y: h * 0.48))
        p.addLine(to: CGPoint(x: w * 0.46, y: h * 0.96))
        p.addLine(to: CGPoint(x: w * 0.14, y: h * 0.56))
        p.addLine(to: CGPoint(x: w * 0.42, y: h * 0.52))
        p.closeSubpath()
        return p
    }
}

private enum FlintPalette {
    static let ember = Color(red: 0.96, green: 0.58, blue: 0.14)      // #F59424
    static let ready = Color(red: 0.18, green: 0.80, blue: 0.46)      // #2ECC75
    static let danger = Color(red: 0.92, green: 0.30, blue: 0.28)
    static let hairline = Color.primary.opacity(0.08)
    static let surface = Color.primary.opacity(0.04)
    static let surfaceHover = Color.primary.opacity(0.075)
}

struct FlintPopoverView: View {
    @Bindable var ctrl: FlintController
    @State private var showCustomRepo = false
    @State private var customRepoInput = ""
    @State private var showSettings = false
    @State private var showLogs = false

    var body: some View {
        VStack(spacing: 0) {
            headerSection
            Divider().opacity(0.45)

            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    if ctrl.serverState == .running {
                        activeEndpointCard
                    } else if case .error(let msg) = ctrl.serverState {
                        errorBanner(msg)
                    }

                    if let dl = ctrl.activeDownload {
                        activeDownloadCard(dl)
                    } else if let err = ctrl.downloadError {
                        errorBanner(err)
                    }

                    modelsSection
                    drafterRow
                    settingsSection
                    integrationsSection

                    if showLogs {
                        logsSection
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
            }
            .frame(maxHeight: 500)

            if let toast = ctrl.toastMessage {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(FlintPalette.ready)
                    Text(toast)
                        .font(.system(size: 11.5, weight: .medium))
                        .lineLimit(1)
                    Spacer()
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background(FlintPalette.ready.opacity(0.10))
                .transition(.opacity)
            }

            Divider().opacity(0.45)
            footerBar
        }
        .frame(width: 356)
        .onAppear {
            ctrl.refreshLocalModels()
            ctrl.refreshIntegrations()
        }
    }

    // MARK: - Header

    private var headerSection: some View {
        HStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color(white: 0.16), Color(white: 0.08)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.12), lineWidth: 0.75)
                    )
                FlintSparkShape()
                    .fill(
                        LinearGradient(
                            colors: [Color(red: 1.0, green: 0.76, blue: 0.28), FlintPalette.ember],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .frame(width: 15, height: 15)
            }
            .frame(width: 28, height: 28)

            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Text("Flint")
                        .font(.system(size: 14, weight: .semibold, design: .default))
                    statusPill
                }
                Text("Qwen4 Metal 4 Engine · M3–M6")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Button(action: { ctrl.toggleServer() }) {
                HStack(spacing: 5) {
                    if ctrl.serverState == .starting {
                        ProgressView()
                            .controlSize(.mini)
                            .scaleEffect(0.75)
                    } else {
                        Image(systemName: ctrl.serverState.isActive ? "stop.fill" : "play.fill")
                            .font(.system(size: 9.5, weight: .bold))
                    }
                    Text(ctrl.serverState.isActive ? "Stop" : "Start")
                        .font(.system(size: 12, weight: .semibold))
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .foregroundStyle(ctrl.serverState.isActive ? Color.primary : Color.black)
                .background(
                    Capsule(style: .continuous)
                        .fill(ctrl.serverState.isActive ? FlintPalette.surfaceHover : FlintPalette.ember)
                )
            }
            .buttonStyle(.plain)
            .disabled(ctrl.activeDownload != nil && !ctrl.isModelInstalled(ctrl.selectedModelId))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
    }

    private var statusPill: some View {
        let dotColor: Color = switch ctrl.serverState {
        case .running: FlintPalette.ready
        case .starting: FlintPalette.ember
        case .error: FlintPalette.danger
        case .stopped: Color.secondary.opacity(0.5)
        }
        let text: String = switch ctrl.serverState {
        case .running: ":\(ctrl.port)"
        default: ctrl.serverState.label
        }
        return HStack(spacing: 4) {
            Circle()
                .fill(dotColor)
                .frame(width: 6, height: 6)
            Text(text)
                .font(.system(size: 10, weight: .medium, design: .monospaced))
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .background(Capsule().fill(FlintPalette.surface))
    }

    // MARK: - Active Server Strip

    private var activeEndpointCard: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                Text(ctrl.selectedModelId.split(separator: "/").last.map(String.init) ?? ctrl.selectedModelId)
                    .font(.system(size: 12, weight: .semibold))
                    .lineLimit(1)
                Spacer()
                HStack(spacing: 4) {
                    tagChip(ctrl.visionEnabled ? "Vision" : "Text")
                    if ctrl.speculativeEnabled {
                        tagChip("DFlash2")
                    }
                    tagChip(ctrl.activeContextLabel)
                }
            }
            HStack {
                Text(ctrl.baseURLString)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.secondary)
                Spacer()
                Button(action: { ctrl.copyBaseURL() }) {
                    Label("Copy", systemImage: "doc.on.doc")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(FlintPalette.ready.opacity(0.07))
                .overlay(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .strokeBorder(FlintPalette.ready.opacity(0.22), lineWidth: 0.75)
                )
        )
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(alignment: .top, spacing: 7) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 11))
                .foregroundStyle(FlintPalette.danger)
                .padding(.top, 1)
            Text(message)
                .font(.system(size: 11))
                .foregroundStyle(.primary)
                .lineLimit(3)
            Spacer()
        }
        .padding(9)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(FlintPalette.danger.opacity(0.10))
        )
    }

    private func activeDownloadCard(_ dl: DownloadProgress) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Downloading \(dl.repoId.split(separator: "/").last.map(String.init) ?? dl.repoId)")
                    .font(.system(size: 11.5, weight: .semibold))
                    .lineLimit(1)
                Spacer()
                Button("Cancel") { ctrl.cancelDownload() }
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(.secondary)
                    .buttonStyle(.plain)
            }

            ProgressView(value: min(100.0, max(0.0, dl.pct)), total: 100.0)
                .tint(FlintPalette.ember)
                .controlSize(.small)

            HStack {
                if dl.totalBytes > 0 {
                    Text("\(FlintController.formatBytes(dl.downloadedBytes)) / \(FlintController.formatBytes(dl.totalBytes))")
                        .font(.system(size: 10.5, design: .monospaced))
                        .foregroundStyle(.secondary)
                } else {
                    Text(dl.phase)
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if dl.speedBps > 0 {
                    Text("\(FlintController.formatSpeed(dl.speedBps)) · \(Int(dl.pct))%")
                        .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(FlintPalette.ember)
                }
            }
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(FlintPalette.ember.opacity(0.08))
                .overlay(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .strokeBorder(FlintPalette.ember.opacity(0.25), lineWidth: 0.75)
                )
        )
    }

    // MARK: - Models Section

    private var modelsSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                sectionHeader("MODELS")
                Spacer()
                Button(action: { ctrl.chooseExtraModelsFolder() }) {
                    Text(ctrl.extraModelsDir.isEmpty ? "Link Folder" : "Folder Linked")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)

                Text("·").foregroundStyle(.tertiary)

                Button(action: { withAnimation(.easeOut(duration: 0.15)) { showCustomRepo.toggle() } }) {
                    Image(systemName: showCustomRepo ? "minus" : "plus")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help("Download custom Hugging Face repo")
            }

            if showCustomRepo {
                HStack(spacing: 6) {
                    TextField("owner/repo (Hugging Face)", text: $customRepoInput)
                        .textFieldStyle(.plain)
                        .font(.system(size: 11.5, design: .monospaced))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(FlintPalette.surface)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .strokeBorder(FlintPalette.hairline, lineWidth: 0.75)
                                )
                        )
                        .onSubmit { triggerCustomDownload() }

                    Button("Get") { triggerCustomDownload() }
                        .font(.system(size: 11, weight: .semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(RoundedRectangle(cornerRadius: 6).fill(FlintPalette.ember))
                        .foregroundStyle(.black)
                        .buttonStyle(.plain)
                        .disabled(customRepoInput.trimmingCharacters(in: .whitespaces).isEmpty || ctrl.activeDownload != nil)
                }
            }

            VStack(spacing: 4) {
                ForEach(ctrl.allModels) { model in
                    modelRow(model)
                }
            }
        }
    }

    private func triggerCustomDownload() {
        let repo = customRepoInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard repo.contains("/") else { return }
        customRepoInput = ""
        showCustomRepo = false
        ctrl.downloadModel(repo)
    }

    private func modelRow(_ model: CuratedModel) -> some View {
        let installed = ctrl.isModelInstalled(model.id)
        let selected = ctrl.selectedModelId == model.id
        let isDownloadingThis = ctrl.activeDownload?.repoId == model.id

        return HStack(spacing: 9) {
            ZStack {
                Circle()
                    .strokeBorder(selected ? FlintPalette.ember : Color.secondary.opacity(0.35), lineWidth: 1.5)
                    .frame(width: 14, height: 14)
                if selected {
                    Circle()
                        .fill(FlintPalette.ember)
                        .frame(width: 7, height: 7)
                }
            }

            VStack(alignment: .leading, spacing: 1.5) {
                HStack(spacing: 5) {
                    Text(model.title)
                        .font(.system(size: 12, weight: selected ? .semibold : .medium))
                        .lineLimit(1)
                    if model.recommended {
                        Text("Best")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(FlintPalette.ember)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Capsule().fill(FlintPalette.ember.opacity(0.14)))
                    }
                }
                Text(model.subtitle)
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            if isDownloadingThis {
                Text("\(Int(ctrl.activeDownload?.pct ?? 0))%")
                    .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                    .foregroundStyle(FlintPalette.ember)
            } else if installed {
                Text(ctrl.localModelSizes[model.id] ?? model.sizeHint)
                    .font(.system(size: 10.5, design: .monospaced))
                    .foregroundStyle(.secondary)
            } else {
                Button(action: { ctrl.downloadModel(model.id) }) {
                    HStack(spacing: 3) {
                        Image(systemName: "arrow.down.circle.fill")
                            .font(.system(size: 10.5))
                        Text(model.sizeHint)
                            .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                    }
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3.5)
                    .background(Capsule().fill(FlintPalette.surfaceHover))
                }
                .buttonStyle(.plain)
                .disabled(ctrl.activeDownload != nil)
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(selected ? FlintPalette.ember.opacity(0.08) : FlintPalette.surface)
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(selected ? FlintPalette.ember.opacity(0.32) : FlintPalette.hairline, lineWidth: 0.75)
                )
        )
        .contentShape(Rectangle())
        .onTapGesture {
            ctrl.selectedModelId = model.id
        }
    }

    // MARK: - Drafter Row

    private var drafterRow: some View {
        HStack(spacing: 8) {
            Image(systemName: "bolt.fill")
                .font(.system(size: 10.5))
                .foregroundStyle(ctrl.speculativeEnabled ? FlintPalette.ember : .secondary)
            VStack(alignment: .leading, spacing: 1) {
                Text("DFlash2 Speculative Drafter")
                    .font(.system(size: 11.5, weight: .medium))
                Text(ctrl.draftLocalPath != nil ? "Installed · ~2× faster decode" : "2.4 GB · Auto-downloads on start")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if ctrl.draftLocalPath == nil && ctrl.activeDownload == nil {
                Button("Get") { ctrl.downloadModel(FlintController.defaultDraftRepo) }
                    .font(.system(size: 10.5, weight: .medium))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(FlintPalette.surfaceHover))
                    .buttonStyle(.plain)
            }
            Toggle("", isOn: $ctrl.speculativeEnabled)
                .toggleStyle(.switch)
                .controlSize(.mini)
                .labelsHidden()
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6.5)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(FlintPalette.surface)
        )
    }

    // MARK: - Settings

    private var settingsSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button(action: { withAnimation(.easeOut(duration: 0.15)) { showSettings.toggle() } }) {
                HStack {
                    sectionHeader("ENGINE")
                    Spacer()
                    Text("\(ctrl.visionEnabled ? "Vision" : "Text") · :\(ctrl.port) · \(ctrl.maxMemory)")
                        .font(.system(size: 10.5, design: .monospaced))
                        .foregroundStyle(.secondary)
                    Image(systemName: showSettings ? "chevron.up" : "chevron.down")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
            }
            .buttonStyle(.plain)

            if showSettings {
                VStack(spacing: 8) {
                    HStack {
                        Text("Vision Tower")
                            .font(.system(size: 11.5))
                        Spacer()
                        Toggle("", isOn: $ctrl.visionEnabled)
                            .toggleStyle(.switch)
                            .controlSize(.mini)
                            .labelsHidden()
                    }
                    HStack {
                        Text("Port")
                            .font(.system(size: 11.5))
                        Spacer()
                        TextField("8000", value: $ctrl.port, format: .number.grouping(.never))
                            .textFieldStyle(.roundedBorder)
                            .font(.system(size: 11, design: .monospaced))
                            .frame(width: 72)
                    }
                    HStack {
                        Text("Memory Cap")
                            .font(.system(size: 11.5))
                        Spacer()
                        TextField("35G", text: $ctrl.maxMemory)
                            .textFieldStyle(.roundedBorder)
                            .font(.system(size: 11, design: .monospaced))
                            .frame(width: 72)
                    }
                }
                .padding(9)
                .background(RoundedRectangle(cornerRadius: 8).fill(FlintPalette.surface))
            }
        }
    }

    // MARK: - Integrations (OpenCode, Pi, CLI)

    private var integrationsSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            sectionHeader("CODING AGENTS & CLI")
            VStack(spacing: 4) {
                integrationRow(
                    title: "OpenCode",
                    subtitle: ctrl.opencode.configured ? "Provider synced to opencode.json" : "Add Flint models to opencode.json",
                    configured: ctrl.opencode.configured,
                    onSetup: { ctrl.configureIntegration("opencode") },
                    onLaunch: { ctrl.launchClientInTerminal("opencode") }
                )
                integrationRow(
                    title: "Pi",
                    subtitle: ctrl.pi.configured ? "Provider synced to models.json" : "Add Flint models to models.json",
                    configured: ctrl.pi.configured,
                    onSetup: { ctrl.configureIntegration("pi") },
                    onLaunch: { ctrl.launchClientInTerminal("pi") }
                )
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("flint CLI")
                            .font(.system(size: 11.5, weight: .medium))
                        Text(ctrl.cliInstalled ? "Available on PATH" : "Install ~/.local/bin/flint")
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button(ctrl.cliInstalled ? "Reinstall" : "Install") {
                        ctrl.installCLI()
                    }
                    .font(.system(size: 10.5, weight: .medium))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3.5)
                    .background(Capsule().fill(FlintPalette.surfaceHover))
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 6.5)
                .background(RoundedRectangle(cornerRadius: 8).fill(FlintPalette.surface))
            }
        }
    }

    private func integrationRow(
        title: String,
        subtitle: String,
        configured: Bool,
        onSetup: @escaping () -> Void,
        onLaunch: @escaping () -> Void
    ) -> some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 5) {
                    Text(title)
                        .font(.system(size: 11.5, weight: .medium))
                    if configured {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 10))
                            .foregroundStyle(FlintPalette.ready)
                    }
                }
                Text(subtitle)
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer()
            Button(configured ? "Sync" : "Setup", action: onSetup)
                .font(.system(size: 10.5, weight: .medium))
                .padding(.horizontal, 8)
                .padding(.vertical, 3.5)
                .background(Capsule().fill(FlintPalette.surfaceHover))
                .buttonStyle(.plain)

            Button("Open", action: onLaunch)
                .font(.system(size: 10.5, weight: .semibold))
                .padding(.horizontal, 8)
                .padding(.vertical, 3.5)
                .background(Capsule().fill(ctrl.serverState == .running ? FlintPalette.ember.opacity(0.20) : FlintPalette.surface))
                .foregroundStyle(ctrl.serverState == .running ? FlintPalette.ember : .secondary)
                .buttonStyle(.plain)
                .disabled(ctrl.serverState != .running)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6.5)
        .background(RoundedRectangle(cornerRadius: 8).fill(FlintPalette.surface))
    }

    // MARK: - Logs

    private var logsSection: some View {
        VStack(alignment: .leading, spacing: 4) {
            sectionHeader("SERVER LOG")
            ScrollView {
                Text(ctrl.logLines.isEmpty ? "No output yet." : ctrl.logLines.suffix(40).joined(separator: "\n"))
                    .font(.system(size: 9.5, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
            }
            .frame(height: 110)
            .padding(7)
            .background(RoundedRectangle(cornerRadius: 7).fill(Color.black.opacity(0.22)))
        }
    }

    // MARK: - Footer

    private var footerBar: some View {
        HStack(spacing: 12) {
            Button(showLogs ? "Hide Logs" : "Logs") {
                withAnimation(.easeOut(duration: 0.15)) { showLogs.toggle() }
            }
            .font(.system(size: 11))
            .foregroundStyle(.secondary)
            .buttonStyle(.plain)

            Button("Models Folder") { ctrl.openModelsFolder() }
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .buttonStyle(.plain)

            Spacer()

            Button("Quit") {
                ctrl.stopServer()
                ctrl.cancelDownload()
                NSApplication.shared.terminate(nil)
            }
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(.secondary)
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
    }

    private func sectionHeader(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold))
            .tracking(0.7)
            .foregroundStyle(.secondary)
    }

    private func tagChip(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 9.5, weight: .medium, design: .monospaced))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 5)
            .padding(.vertical, 1.5)
            .background(Capsule().fill(FlintPalette.surfaceHover))
    }
}
