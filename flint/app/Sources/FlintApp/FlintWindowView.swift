import AppKit
import SwiftUI

enum FlintTab: String, CaseIterable, Identifiable {
    case models = "Models"
    case agents = "Agents"
    case settings = "Settings"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .models: return "square.stack.3d.up"
        case .agents: return "terminal"
        case .settings: return "slider.horizontal.3"
        }
    }
}

/// Proper native macOS application window inspired by Linear's dark minimalism.
struct FlintWindowView: View {
    @Bindable var ctrl: FlintController
    @State private var tab: FlintTab = .models
    @State private var hfInput: String = ""
    @State private var showLogs: Bool = false
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            Rectangle()
                .fill(FlintTheme.border(scheme))
                .frame(width: 1)
            detailPane
        }
        .frame(minWidth: 700, minHeight: 470)
        .background(FlintTheme.canvas(scheme))
        .preferredColorScheme(ctrl.appearance.colorScheme)
        .overlay(alignment: .bottomTrailing) {
            if let toast = ctrl.toastMessage {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(FlintTheme.ready)
                    Text(toast)
                        .font(.system(size: 12, weight: .medium))
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(FlintTheme.canvas(scheme))
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .strokeBorder(FlintTheme.border(scheme), lineWidth: 1)
                        )
                        .shadow(color: .black.opacity(0.35), radius: 12, y: 4)
                )
                .padding(16)
                .transition(.opacity)
            }
        }
        .onAppear {
            ctrl.refreshLocalModels()
            ctrl.refreshIntegrations()
        }
    }

    // MARK: - Sidebar

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Brand header (leaves room for macOS traffic lights)
            HStack(spacing: 8) {
                FlintLogoMark(size: 20, raysLit: true, boxed: true)
                Text("Flint")
                    .font(.system(size: 14, weight: .semibold))
                Spacer()
            }
            .padding(.horizontal, 14)
            .padding(.top, 14)
            .padding(.bottom, 16)

            // Navigation items
            VStack(spacing: 2) {
                ForEach(FlintTab.allCases) { item in
                    let active = tab == item
                    Button(action: { tab = item }) {
                        HStack(spacing: 9) {
                            Image(systemName: item.icon)
                                .font(.system(size: 12.5, weight: active ? .semibold : .regular))
                                .foregroundStyle(active ? Color.primary : Color.secondary)
                                .frame(width: 16)
                            Text(item.rawValue)
                                .font(.system(size: 12.5, weight: active ? .medium : .regular))
                                .foregroundStyle(active ? Color.primary : Color.secondary)
                            Spacer()
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6.5)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(active ? FlintTheme.surfaceElevated(scheme) : Color.clear)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 8)

            Spacer()

            // Bottom live server dock
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(ctrl.serverState == .running ? FlintTheme.ready : (ctrl.serverState == .starting ? FlintTheme.ember : Color.secondary.opacity(0.45)))
                        .frame(width: 6.5, height: 6.5)
                    Text(ctrl.serverState == .running ? "Running · :\(ctrl.port)" : ctrl.serverState.label)
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .foregroundStyle(.secondary)
                    Spacer()
                }

                if ctrl.serverState == .running && (ctrl.liveTps > 0.1 || ctrl.sessionTps > 0.1) {
                    let rate = ctrl.isGenerating ? ctrl.liveTps : ctrl.sessionTps
                    Text(String(format: "%.1f tok/s", rate))
                        .font(.system(size: 12, weight: .medium, design: .monospaced))
                        .foregroundStyle(FlintTheme.ember)
                }

                Button(action: { ctrl.toggleServer() }) {
                    HStack {
                        Spacer()
                        if ctrl.serverState == .starting {
                            ProgressView().controlSize(.mini).scaleEffect(0.75)
                        }
                        Text(ctrl.serverState.isActive ? "Stop Server" : "Start Server")
                            .font(.system(size: 11.5, weight: .medium))
                        Spacer()
                    }
                    .padding(.vertical, 6)
                    .foregroundStyle(ctrl.serverState.isActive ? Color.primary : Color.black)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(ctrl.serverState.isActive ? FlintTheme.surfaceElevated(scheme) : FlintTheme.ember)
                    )
                }
                .buttonStyle(.plain)
            }
            .padding(12)
            .background(FlintTheme.surface(scheme))
            .overlay(alignment: .top) {
                Rectangle().fill(FlintTheme.border(scheme)).frame(height: 1)
            }
        }
        .frame(width: 192)
        .background(FlintTheme.sidebar(scheme))
    }

    // MARK: - Detail Pane

    @ViewBuilder
    private var detailPane: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 20) {
                switch tab {
                case .models: modelsPane
                case .agents: agentsPane
                case .settings: settingsPane
                }
            }
            .padding(24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(FlintTheme.canvas(scheme))
    }

    // MARK: - Models Pane

    private var modelsPane: some View {
        VStack(alignment: .leading, spacing: 20) {
            paneHeader("Models", subtitle: "Download, import, or switch active models.")

            // Active download progress banner
            if let dl = ctrl.activeDownload {
                downloadBanner(dl)
            } else if let err = ctrl.downloadError {
                inlineError(err)
            }

            // Single featured LatentMode model
            VStack(alignment: .leading, spacing: 8) {
                sectionLabel("Recommended")
                HStack(spacing: 12) {
                    FlintLogoMark(size: 32, raysLit: true, boxed: true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(FlintController.featuredModelName)
                            .font(.system(size: 13.5, weight: .semibold))
                        Text("\(FlintController.featuredModelId) · \(ctrl.modelSizes[FlintController.featuredModelId] ?? FlintController.featuredModelSizeHint)")
                            .font(.system(size: 11.5, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()

                    if ctrl.isFeaturedInstalled {
                        if ctrl.selectedModelId == FlintController.featuredModelId {
                            activeBadge
                        } else {
                            secondaryButton("Use") { ctrl.selectModel(FlintController.featuredModelId) }
                        }
                    } else {
                        primaryButton("Download") {
                            ctrl.downloadModel(FlintController.featuredModelId)
                        }
                        .disabled(ctrl.activeDownload != nil)
                    }
                }
                .padding(14)
                .background(cardBackground(highlighted: ctrl.selectedModelId == FlintController.featuredModelId))
            }

            // Add model: Hugging Face URL / repo ID or Import Local
            VStack(alignment: .leading, spacing: 8) {
                sectionLabel("Add Model")
                HStack(spacing: 8) {
                    TextField("Hugging Face URL or owner/repo", text: $hfInput)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12, design: .monospaced))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(FlintTheme.surface(scheme))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                                        .strokeBorder(FlintTheme.border(scheme), lineWidth: 1)
                                )
                        )
                        .onSubmit { triggerDownload() }

                    secondaryButton("Download") { triggerDownload() }
                        .disabled(hfInput.trimmingCharacters(in: .whitespaces).isEmpty || ctrl.activeDownload != nil)

                    secondaryButton("Import Local…") { ctrl.importLocalModel() }
                }
            }

            // Installed / Imported models list
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    sectionLabel("Installed")
                    Spacer()
                    Button("Refresh") { ctrl.refreshLocalModels() }
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .buttonStyle(.plain)
                }

                if ctrl.installedModels.isEmpty {
                    Text("No models downloaded yet.")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(cardBackground())
                } else {
                    VStack(spacing: 0) {
                        ForEach(Array(ctrl.installedModels.enumerated()), id: \.element.id) { idx, model in
                            if idx > 0 {
                                Divider().opacity(0.35).padding(.leading, 12)
                            }
                            installedModelRow(model)
                        }
                    }
                    .background(cardBackground())
                }
            }

            // Speculative drafter compact row
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Speculative Drafter")
                        .font(.system(size: 12.5, weight: .medium))
                    Text(ctrl.draftLocalPath != nil ? "RadixArk DFlash2 · Installed" : "RadixArk DFlash2 · 2.4 GB")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if ctrl.draftLocalPath == nil {
                    secondaryButton("Download") { ctrl.downloadModel(FlintController.defaultDraftRepo) }
                        .disabled(ctrl.activeDownload != nil)
                }
                Toggle("", isOn: $ctrl.speculativeEnabled)
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .labelsHidden()
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(cardBackground())
        }
    }

    private func triggerDownload() {
        let raw = hfInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty else { return }
        hfInput = ""
        ctrl.downloadModel(raw)
    }

    private func installedModelRow(_ model: LocalModelEntry) -> some View {
        let isActive = ctrl.selectedModelId == model.id
        return HStack(spacing: 10) {
            Circle()
                .fill(isActive ? FlintTheme.ember : Color.secondary.opacity(0.3))
                .frame(width: 7, height: 7)

            VStack(alignment: .leading, spacing: 1.5) {
                Text(model.name)
                    .font(.system(size: 12.5, weight: isActive ? .semibold : .medium))
                    .lineLimit(1)
                Text(model.id)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer()

            if let sz = ctrl.modelSizes[model.id] {
                Text(sz)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.secondary)
            }

            if isActive {
                activeBadge
            } else {
                secondaryButton("Use") { ctrl.selectModel(model.id) }
            }

            Menu {
                Button("Reveal in Finder") { ctrl.revealInFinder(model.path) }
                Divider()
                if model.path.hasPrefix(ctrl.modelsRoot.path) {
                    Button("Delete from Disk", role: .destructive) { ctrl.removeModel(model, deleteFiles: true) }
                } else {
                    Button("Remove from List", role: .destructive) { ctrl.removeModel(model, deleteFiles: false) }
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .frame(width: 24, height: 24)
            }
            .menuStyle(.borderlessButton)
            .frame(width: 24)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    private func downloadBanner(_ dl: DownloadProgress) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Downloading \(dl.repoId)")
                    .font(.system(size: 12, weight: .medium))
                    .lineLimit(1)
                Spacer()
                Button("Cancel") { ctrl.cancelDownload() }
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .buttonStyle(.plain)
            }
            ProgressView(value: min(100, max(0, dl.pct)), total: 100)
                .tint(FlintTheme.ember)
                .controlSize(.small)
            HStack {
                Text(dl.totalBytes > 0 ? "\(FlintController.formatBytes(dl.downloadedBytes)) / \(FlintController.formatBytes(dl.totalBytes))" : dl.phase)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.secondary)
                Spacer()
                if dl.speedBps > 0 {
                    Text("\(FlintController.formatSpeed(dl.speedBps)) · \(Int(dl.pct))%")
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .foregroundStyle(FlintTheme.ember)
                }
            }
        }
        .padding(12)
        .background(cardBackground(highlighted: true))
    }

    // MARK: - Agents Pane

    private var agentsPane: some View {
        VStack(alignment: .leading, spacing: 20) {
            paneHeader("Agents", subtitle: "Connect coding tools to your local Flint server in one click.")

            VStack(spacing: 0) {
                agentRow(
                    name: "OpenCode",
                    path: "~/.config/opencode/opencode.json",
                    connected: ctrl.opencode.configured,
                    onConnect: { ctrl.configureIntegration("opencode") },
                    onOpen: { ctrl.launchClientInTerminal("opencode") }
                )
                Divider().opacity(0.35).padding(.leading, 14)
                agentRow(
                    name: "Pi",
                    path: "~/.pi/agent/models.json",
                    connected: ctrl.pi.configured,
                    onConnect: { ctrl.configureIntegration("pi") },
                    onOpen: { ctrl.launchClientInTerminal("pi") }
                )
                Divider().opacity(0.35).padding(.leading, 14)
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text("Flint CLI")
                                .font(.system(size: 13, weight: .medium))
                            if ctrl.cliInstalled {
                                connectedTag
                            }
                        }
                        Text("flint serve · flint download · flint setup all")
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    secondaryButton(ctrl.cliInstalled ? "Reinstall" : "Install") {
                        ctrl.installCLI()
                    }
                }
                .padding(14)
            }
            .background(cardBackground())

            VStack(alignment: .leading, spacing: 8) {
                sectionLabel("OpenAI-Compatible API")
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(ctrl.baseURLString)
                            .font(.system(size: 12.5, weight: .medium, design: .monospaced))
                        Text("API key: \(ctrl.apiKey)")
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    secondaryButton("Copy URL") { ctrl.copyBaseURL() }
                }
                .padding(14)
                .background(cardBackground())
            }
        }
    }

    private func agentRow(
        name: String,
        path: String,
        connected: Bool,
        onConnect: @escaping () -> Void,
        onOpen: @escaping () -> Void
    ) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(name)
                        .font(.system(size: 13, weight: .medium))
                    if connected {
                        connectedTag
                    }
                }
                Text(path)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            secondaryButton(connected ? "Sync" : "Connect", action: onConnect)
            secondaryButton("Open", action: onOpen)
                .disabled(ctrl.serverState != .running)
        }
        .padding(14)
    }

    // MARK: - Settings Pane

    private var settingsPane: some View {
        VStack(alignment: .leading, spacing: 20) {
            paneHeader("Settings", subtitle: "Runtime preferences and server output.")

            VStack(spacing: 0) {
                settingRow("Appearance") {
                    Picker("", selection: $ctrl.appearance) {
                        ForEach(FlintAppearance.allCases) { mode in
                            Text(mode.rawValue).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 185)
                }
                Divider().opacity(0.35).padding(.leading, 14)
                settingRow("Vision") {
                    Toggle("", isOn: $ctrl.visionEnabled)
                        .toggleStyle(.switch)
                        .controlSize(.small)
                        .labelsHidden()
                }
                Divider().opacity(0.35).padding(.leading, 14)
                settingRow("Speculative decoding") {
                    Toggle("", isOn: $ctrl.speculativeEnabled)
                        .toggleStyle(.switch)
                        .controlSize(.small)
                        .labelsHidden()
                }
                Divider().opacity(0.35).padding(.leading, 14)
                settingRow("Port") {
                    TextField("8000", value: $ctrl.port, format: .number.grouping(.never))
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 12, design: .monospaced))
                        .frame(width: 84)
                }
                Divider().opacity(0.35).padding(.leading, 14)
                settingRow("Memory limit") {
                    TextField("35G", text: $ctrl.maxMemory)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 12, design: .monospaced))
                        .frame(width: 84)
                }
                Divider().opacity(0.35).padding(.leading, 14)
                settingRow("Models folder") {
                    HStack(spacing: 8) {
                        Text("~/.flint/models")
                            .font(.system(size: 11.5, design: .monospaced))
                            .foregroundStyle(.secondary)
                        secondaryButton("Open") { ctrl.openModelsFolder() }
                    }
                }
            }
            .background(cardBackground())

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    sectionLabel("Server Log")
                    Spacer()
                    if !ctrl.logLines.isEmpty {
                        Button("Copy") {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(ctrl.logLines.joined(separator: "\n"), forType: .string)
                            ctrl.showToast("Copied logs")
                        }
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .buttonStyle(.plain)

                        Button("Clear") { ctrl.logLines.removeAll() }
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .buttonStyle(.plain)
                    }
                }

                ScrollView {
                    Text(ctrl.logLines.isEmpty ? "No server output yet." : ctrl.logLines.suffix(80).joined(separator: "\n"))
                        .font(.system(size: 10.5, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                }
                .frame(height: 120)
                .padding(10)
                .background(cardBackground())
            }
        }
    }

    // MARK: - Reusable Primitives

    private func paneHeader(_ title: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.system(size: 18, weight: .semibold))
            Text(subtitle)
                .font(.system(size: 12.5))
                .foregroundStyle(.secondary)
        }
    }

    private func sectionLabel(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(.secondary)
    }

    private func settingRow<Content: View>(_ label: String, @ViewBuilder content: () -> Content) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 12.5))
            Spacer()
            content()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    private var activeBadge: some View {
        Text("Active")
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(FlintTheme.ember)
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(FlintTheme.ember.opacity(0.14))
            )
    }

    private var connectedTag: some View {
        Text("Connected")
            .font(.system(size: 10, weight: .medium))
            .foregroundStyle(FlintTheme.ready)
            .padding(.horizontal, 6)
            .padding(.vertical, 1.5)
            .background(Capsule().fill(FlintTheme.ready.opacity(0.14)))
    }

    private func primaryButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(Color.black)
                .padding(.horizontal, 11)
                .padding(.vertical, 5.5)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(FlintTheme.ember)
                )
        }
        .buttonStyle(.plain)
    }

    private func secondaryButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(Color.primary)
                .padding(.horizontal, 10)
                .padding(.vertical, 5.5)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(FlintTheme.surfaceElevated(scheme))
                        .overlay(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .strokeBorder(FlintTheme.border(scheme), lineWidth: 0.75)
                        )
                )
        }
        .buttonStyle(.plain)
    }

    private func inlineError(_ message: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 12))
                .foregroundStyle(FlintTheme.danger)
            Text(message)
                .font(.system(size: 12))
                .lineLimit(2)
            Spacer()
        }
        .padding(11)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(FlintTheme.danger.opacity(0.10))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(FlintTheme.danger.opacity(0.25), lineWidth: 0.75)
                )
        )
    }

    private func cardBackground(highlighted: Bool = false) -> some View {
        RoundedRectangle(cornerRadius: 9, style: .continuous)
            .fill(highlighted ? FlintTheme.ember.opacity(0.055) : FlintTheme.surface(scheme))
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(highlighted ? FlintTheme.ember.opacity(0.28) : FlintTheme.border(scheme), lineWidth: 0.85)
            )
    }
}
