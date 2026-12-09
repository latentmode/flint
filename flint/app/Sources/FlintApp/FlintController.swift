import AppKit
import Foundation
import Observation

struct CuratedModel: Identifiable, Hashable {
    let id: String          // Hugging Face repo ID (owner/repo)
    let title: String
    let subtitle: String
    let sizeHint: String
    let recommended: Bool
}

struct DownloadProgress: Equatable {
    let repoId: String
    var downloadedBytes: Int64 = 0
    var totalBytes: Int64 = 0
    var speedBps: Int64 = 0
    var pct: Double = 0.0
    var phase: String = "Resolving…"
}

enum ServerState: Equatable {
    case stopped
    case starting
    case running
    case error(String)

    var label: String {
        switch self {
        case .stopped: return "Stopped"
        case .starting: return "Starting…"
        case .running: return "Running"
        case .error: return "Error"
        }
    }

    var isActive: Bool {
        switch self {
        case .starting, .running: return true
        default: return false
        }
    }
}

struct IntegrationInfo: Equatable {
    var installed: Bool = false
    var configured: Bool = false
}

@MainActor
@Observable
final class FlintController {
    static let defaultDraftRepo = "RadixArk/Qwen4-35B-A3B-Dflash2"

    static let curatedCatalog: [CuratedModel] = [
        CuratedModel(
            id: "latentmode/Qwen4-35B-A3B-Q4X-min",
            title: "Qwen4-35B-A3B-Q4X-min",
            subtitle: "4-bit experts · 95.7% HumanEval · Vision",
            sizeHint: "34.4 GB",
            recommended: true
        ),
        CuratedModel(
            id: "latentmode/Qwen4-35B-A3B-oQ3e-mtp-coherent",
            title: "Qwen4-35B-A3B-oQ3e-coherent",
            subtitle: "3-bit experts · Vision · Lighter RAM",
            sizeHint: "28.7 GB",
            recommended: false
        ),
        CuratedModel(
            id: "latentmode/Qwen4-35B-A3B-oQ3e-mtp-coherent-heretic",
            title: "Qwen4-35B-A3B-oQ3e-heretic",
            subtitle: "3-bit experts · Uncensored · Vision",
            sizeHint: "28.7 GB",
            recommended: false
        ),
    ]

    // Server & model state
    var serverState: ServerState = .stopped
    var selectedModelId: String {
        didSet { UserDefaults.standard.set(selectedModelId, forKey: "flint.selectedModelId") }
    }
    var visionEnabled: Bool {
        didSet { UserDefaults.standard.set(visionEnabled, forKey: "flint.visionEnabled") }
    }
    var speculativeEnabled: Bool {
        didSet { UserDefaults.standard.set(speculativeEnabled, forKey: "flint.speculativeEnabled") }
    }
    var port: Int {
        didSet { UserDefaults.standard.set(port, forKey: "flint.port") }
    }
    var maxMemory: String {
        didSet { UserDefaults.standard.set(maxMemory, forKey: "flint.maxMemory") }
    }
    var apiKey: String {
        didSet { UserDefaults.standard.set(apiKey, forKey: "flint.apiKey") }
    }
    var extraModelsDir: String {
        didSet {
            UserDefaults.standard.set(extraModelsDir, forKey: "flint.extraModelsDir")
            refreshLocalModels()
        }
    }

    // Discovered local models: repoId -> directory URL
    var localModelPaths: [String: URL] = [:]
    var localModelSizes: [String: String] = [:]
    var draftLocalPath: URL? = nil

    // Downloads
    var activeDownload: DownloadProgress? = nil
    var downloadError: String? = nil

    // Integrations
    var opencode = IntegrationInfo()
    var pi = IntegrationInfo()
    var cliInstalled: Bool = false
    var toastMessage: String? = nil

    // Logs
    var logLines: [String] = []
    var activeContextLabel: String = "1024K"

    private var serverProcess: Process?
    private var downloadProcess: Process?
    private var downloadBuffer: String = ""
    private var healthTask: Task<Void, Never>?

    init() {
        let d = UserDefaults.standard
        self.selectedModelId = d.string(forKey: "flint.selectedModelId") ?? Self.curatedCatalog[0].id
        self.visionEnabled = d.object(forKey: "flint.visionEnabled") == nil ? true : d.bool(forKey: "flint.visionEnabled")
        self.speculativeEnabled = d.object(forKey: "flint.speculativeEnabled") == nil ? true : d.bool(forKey: "flint.speculativeEnabled")
        let savedPort = d.integer(forKey: "flint.port")
        self.port = savedPort > 0 ? savedPort : 8000
        self.apiKey = d.string(forKey: "flint.apiKey") ?? "1234"
        self.extraModelsDir = d.string(forKey: "flint.extraModelsDir") ?? ""

        if let savedMem = d.string(forKey: "flint.maxMemory"), !savedMem.isEmpty {
            self.maxMemory = savedMem
        } else {
            let gb = Int(ProcessInfo.processInfo.physicalMemory / (1024 * 1024 * 1024))
            let target = max(16, min(gb - 10, Int(Double(gb) * 0.74)))
            self.maxMemory = "\(target)G"
        }

        refreshLocalModels()
        refreshIntegrations()
        probeExistingServer()
    }

    // MARK: - Paths

    var modelsRoot: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".flint", isDirectory: true)
            .appendingPathComponent("models", isDirectory: true)
    }

    var runtimeRoot: URL {
        // 1. Bundled inside Flint.app/Contents/Resources/runtime
        if let res = Bundle.main.resourceURL {
            let bundled = res.appendingPathComponent("runtime", isDirectory: true)
            if FileManager.default.fileExists(atPath: bundled.appendingPathComponent("flint/cli.py").path) {
                return bundled
            }
        }
        // 2. Fallback to development checkout relative to executable
        let exe = URL(fileURLWithPath: CommandLine.arguments[0]).resolvingSymlinksInPath()
        var cur = exe.deletingLastPathComponent()
        for _ in 0..<8 {
            if FileManager.default.fileExists(atPath: cur.appendingPathComponent("flint/cli.py").path) {
                return cur
            }
            cur.deleteLastPathComponent()
        }
        return URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
    }

    var bundledCliPath: URL? {
        if let res = Bundle.main.resourceURL {
            let bin = res.appendingPathComponent("bin/flint")
            if FileManager.default.isExecutableFile(atPath: bin.path) {
                return bin
            }
        }
        let dev = runtimeRoot.appendingPathComponent("flint/bin/flint")
        return FileManager.default.isExecutableFile(atPath: dev.path) ? dev : nil
    }

    var pythonExecutable: URL {
        let candidates = [
            runtimeRoot.appendingPathComponent("python/bin/python3"),
            runtimeRoot.appendingPathComponent(".venv/bin/python"),
            URL(fileURLWithPath: "/opt/homebrew/bin/python3"),
            URL(fileURLWithPath: "/usr/bin/python3"),
        ]
        for c in candidates where FileManager.default.isExecutableFile(atPath: c.path) {
            return c
        }
        return URL(fileURLWithPath: "/usr/bin/env")
    }

    var baseURLString: String {
        "http://127.0.0.1:\(port)/v1"
    }

    var customLocalModels: [CuratedModel] {
        let curatedIds = Set(Self.curatedCatalog.map(\.id))
        return localModelPaths.keys
            .filter { !curatedIds.contains($0) && !$0.lowercased().contains("dflash") }
            .sorted()
            .map { id in
                CuratedModel(
                    id: id,
                    title: id.split(separator: "/").last.map(String.init) ?? id,
                    subtitle: id,
                    sizeHint: localModelSizes[id] ?? "Local",
                    recommended: false
                )
            }
    }

    var allModels: [CuratedModel] {
        Self.curatedCatalog + customLocalModels
    }

    func isModelInstalled(_ id: String) -> Bool {
        localModelPaths[id] != nil
    }

    // MARK: - Model Discovery

    func refreshLocalModels() {
        var found: [String: URL] = [:]
        var draft: URL? = nil
        let fm = FileManager.default

        var roots: [URL] = [modelsRoot]
        if !extraModelsDir.isEmpty {
            roots.append(URL(fileURLWithPath: (extraModelsDir as NSString).expandingTildeInPath, isDirectory: true))
        }
        // Also check common local directories if present
        let omlxDraft = fm.homeDirectoryForCurrentUser.appendingPathComponent(".omlx/dflash/RadixArk--Qwen4-35B-A3B-Dflash2")
        if fm.fileExists(atPath: omlxDraft.appendingPathComponent("config.json").path) {
            draft = omlxDraft
        }

        for root in roots where fm.fileExists(atPath: root.path) {
            guard let top = try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles]) else {
                continue
            }
            for entry in top {
                let name = entry.lastPathComponent
                if name.hasPrefix("_") || name.hasPrefix(".") { continue }
                if fm.fileExists(atPath: entry.appendingPathComponent("config.json").path) {
                    let mapped = canonicalId(forFlatName: name)
                    if mapped.lowercased().contains("dflash") {
                        if draft == nil { draft = entry }
                    } else if found[mapped] == nil {
                        found[mapped] = entry
                    }
                } else {
                    guard let subs = try? fm.contentsOfDirectory(at: entry, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles]) else {
                        continue
                    }
                    for sub in subs where fm.fileExists(atPath: sub.appendingPathComponent("config.json").path) {
                        let repoId = "\(name)/\(sub.lastPathComponent)"
                        if repoId == Self.defaultDraftRepo || repoId.lowercased().contains("dflash") {
                            draft = sub
                        } else if found[repoId] == nil {
                            found[repoId] = sub
                        }
                    }
                }
            }
        }

        localModelPaths = found
        draftLocalPath = draft

        // Compute human-readable sizes asynchronously for any newly found models
        let snapshot = found
        Task.detached(priority: .utility) {
            var sizes: [String: String] = [:]
            for (id, url) in snapshot {
                let bytes = Self.directorySize(url)
                if bytes > 0 {
                    sizes[id] = Self.formatBytes(bytes)
                }
            }
            await MainActor.run {
                self.localModelSizes = sizes
            }
        }
    }

    private func canonicalId(forFlatName name: String) -> String {
        switch name {
        case "Qwen4-35B-A3B-Q4X-min": return "latentmode/Qwen4-35B-A3B-Q4X-min"
        case "Qwen4-35B-A3B-oQ3e-mtp-coherent": return "latentmode/Qwen4-35B-A3B-oQ3e-mtp-coherent"
        case "Qwen4-35B-A3B-oQ3e-mtp-coherent-heretic": return "latentmode/Qwen4-35B-A3B-oQ3e-mtp-coherent-heretic"
        default: return "local/\(name)"
        }
    }

    nonisolated private static func directorySize(_ url: URL) -> Int64 {
        let fm = FileManager.default
        guard let en = fm.enumerator(at: url, includingPropertiesForKeys: [.fileSizeKey], options: [.skipsHiddenFiles]) else {
            return 0
        }
        var total: Int64 = 0
        for case let fileURL as URL in en {
            if let sz = try? fileURL.resourceValues(forKeys: [.fileSizeKey]).fileSize {
                total += Int64(sz)
            }
        }
        return total
    }

    nonisolated static func formatBytes(_ bytes: Int64) -> String {
        let gb = Double(bytes) / 1_000_000_000.0
        if gb >= 1.0 { return String(format: "%.1f GB", gb) }
        let mb = Double(bytes) / 1_000_000.0
        return String(format: "%.0f MB", mb)
    }

    nonisolated static func formatSpeed(_ bps: Int64) -> String {
        let mbs = Double(bps) / 1_000_000.0
        if mbs >= 1.0 { return String(format: "%.1f MB/s", mbs) }
        let kbs = Double(bps) / 1_000.0
        return String(format: "%.0f KB/s", kbs)
    }

    // MARK: - Server Lifecycle

    func toggleServer() {
        if serverState.isActive {
            stopServer()
        } else {
            startServer()
        }
    }

    func startServer() {
        guard !serverState.isActive else { return }
        logLines.removeAll()
        serverState = .starting

        var args: [String] = [
            "-u", runtimeRoot.appendingPathComponent("flint/cli.py").path,
            "serve",
            "--model", selectedModelId,
            "--port", "\(port)",
            "--api-key", apiKey,
            "--max-memory", maxMemory,
            "--no-webui",
        ]

        if let localDir = localModelPaths[selectedModelId] {
            args += ["--model-dir", localDir.path]
            if !speculativeEnabled || draftLocalPath != nil {
                args += ["--offline"]
            }
        }
        if speculativeEnabled {
            if let dpath = draftLocalPath {
                args += ["--draft-model", dpath.path]
            } else {
                args += ["--draft-model", Self.defaultDraftRepo]
            }
        }
        if !visionEnabled {
            args += ["--language-only"]
        }

        let proc = Process()
        proc.executableURL = pythonExecutable
        proc.arguments = args
        proc.currentDirectoryURL = runtimeRoot
        var env = ProcessInfo.processInfo.environment
        env["HF_XET_HIGH_PERFORMANCE"] = "1"
        env["PYTHONUNBUFFERED"] = "1"
        proc.environment = env

        let pipe = Pipe()
        proc.standardOutput = pipe
        proc.standardError = pipe

        pipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            guard !data.isEmpty, let chunk = String(data: data, encoding: .utf8) else { return }
            let lines = chunk.split(whereSeparator: \.isNewline).map(String.init)
            Task { @MainActor [weak self] in
                guard let self else { return }
                for line in lines {
                    self.appendLog(line)
                    if line.contains("Ready ·") {
                        self.serverState = .running
                    }
                }
            }
        }

        proc.terminationHandler = { [weak self] p in
            pipe.fileHandleForReading.readabilityHandler = nil
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.healthTask?.cancel()
                self.serverProcess = nil
                if case .stopped = self.serverState { return }
                if p.terminationStatus == 0 || p.terminationReason == .uncaughtSignal {
                    self.serverState = .stopped
                } else {
                    let lastErr = self.logLines.last(where: { !$0.trimmingCharacters(in: .whitespaces).isEmpty }) ?? "Server exited (\(p.terminationStatus))"
                    self.serverState = .error(lastErr)
                }
            }
        }

        do {
            try proc.run()
            self.serverProcess = proc
            startHealthPolling()
        } catch {
            self.serverState = .error(error.localizedDescription)
        }
    }

    func stopServer() {
        healthTask?.cancel()
        serverState = .stopped
        guard let proc = serverProcess else { return }
        serverProcess = nil
        if proc.isRunning {
            proc.terminate()
            DispatchQueue.global().asyncAfter(deadline: .now() + 5.0) {
                if proc.isRunning {
                    kill(proc.processIdentifier, SIGKILL)
                }
            }
        }
    }

    private func startHealthPolling() {
        healthTask?.cancel()
        let url = URL(string: "http://127.0.0.1:\(port)/v1/models")!
        let key = apiKey
        healthTask = Task { [weak self] in
            for _ in 0..<240 {
                if Task.isCancelled { return }
                var req = URLRequest(url: url)
                req.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
                req.timeoutInterval = 2.0
                if let (_, resp) = try? await URLSession.shared.data(for: req),
                   let http = resp as? HTTPURLResponse, http.statusCode == 200 {
                    await MainActor.run {
                        if case .starting = self?.serverState {
                            self?.serverState = .running
                        }
                    }
                    return
                }
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    private func probeExistingServer() {
        let url = URL(string: "http://127.0.0.1:\(port)/v1/models")!
        let key = apiKey
        Task { [weak self] in
            var req = URLRequest(url: url)
            req.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
            req.timeoutInterval = 1.2
            if let (_, resp) = try? await URLSession.shared.data(for: req),
               let http = resp as? HTTPURLResponse, http.statusCode == 200 {
                await MainActor.run {
                    if self?.serverState == .stopped {
                        self?.serverState = .running
                    }
                }
            }
        }
    }

    private func appendLog(_ line: String) {
        logLines.append(line)
        if logLines.count > 250 {
            logLines.removeFirst(logLines.count - 250)
        }
    }

    // MARK: - Fast Model Downloads (hf_xet)

    func downloadModel(_ repoId: String) {
        let trimmed = repoId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, activeDownload == nil else { return }
        downloadError = nil
        activeDownload = DownloadProgress(repoId: trimmed)

        let proc = Process()
        proc.executableURL = pythonExecutable
        proc.arguments = [
            "-u", runtimeRoot.appendingPathComponent("flint/download.py").path,
            trimmed, "--json", "--workers", "8",
        ]
        proc.currentDirectoryURL = runtimeRoot
        var env = ProcessInfo.processInfo.environment
        env["HF_XET_HIGH_PERFORMANCE"] = "1"
        env["FLINT_MODELS_DIR"] = modelsRoot.path
        proc.environment = env

        let pipe = Pipe()
        proc.standardOutput = pipe
        proc.standardError = pipe

        downloadBuffer = ""
        pipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            guard !data.isEmpty, let chunk = String(data: data, encoding: .utf8) else { return }
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.downloadBuffer += chunk
                while let nl = self.downloadBuffer.firstIndex(of: "\n") {
                    let line = String(self.downloadBuffer[..<nl]).trimmingCharacters(in: .whitespacesAndNewlines)
                    self.downloadBuffer = String(self.downloadBuffer[self.downloadBuffer.index(after: nl)...])
                    self.handleDownloadLine(line)
                }
            }
        }

        proc.terminationHandler = { [weak self] p in
            pipe.fileHandleForReading.readabilityHandler = nil
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.downloadProcess = nil
                let completedRepo = self.activeDownload?.repoId
                self.activeDownload = nil
                self.refreshLocalModels()
                if p.terminationStatus == 0, let repo = completedRepo {
                    if repo != Self.defaultDraftRepo {
                        self.selectedModelId = repo
                    }
                    self.showToast("Downloaded \(repo.split(separator: "/").last ?? Substring(repo))")
                } else if p.terminationStatus != 130 && p.terminationReason != .uncaughtSignal {
                    if self.downloadError == nil {
                        self.downloadError = "Download failed (exit \(p.terminationStatus))"
                    }
                }
            }
        }

        do {
            try proc.run()
            self.downloadProcess = proc
        } catch {
            self.activeDownload = nil
            self.downloadError = error.localizedDescription
        }
    }

    func cancelDownload() {
        downloadProcess?.terminate()
        downloadProcess = nil
        activeDownload = nil
    }

    private func handleDownloadLine(_ line: String) {
        guard line.hasPrefix("{"),
              let data = line.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let event = obj["event"] as? String else {
            return
        }
        switch event {
        case "resolving":
            activeDownload?.phase = "Resolving…"
        case "start":
            activeDownload?.phase = "Downloading…"
            activeDownload?.totalBytes = (obj["total_bytes"] as? NSNumber)?.int64Value ?? 0
        case "progress":
            activeDownload?.phase = "Downloading…"
            activeDownload?.downloadedBytes = (obj["downloaded_bytes"] as? NSNumber)?.int64Value ?? 0
            activeDownload?.totalBytes = (obj["total_bytes"] as? NSNumber)?.int64Value ?? activeDownload?.totalBytes ?? 0
            activeDownload?.speedBps = (obj["speed_bps"] as? NSNumber)?.int64Value ?? 0
            activeDownload?.pct = (obj["pct"] as? NSNumber)?.doubleValue ?? 0.0
        case "done":
            activeDownload?.pct = 100.0
            activeDownload?.phase = "Complete"
        case "error":
            downloadError = obj["message"] as? String ?? "Download failed"
        default:
            break
        }
    }

    // MARK: - Integrations (CLI, OpenCode, Pi)

    func refreshIntegrations() {
        let py = pythonExecutable
        let cli = runtimeRoot.appendingPathComponent("flint/cli.py").path
        let root = runtimeRoot
        Task.detached(priority: .utility) {
            let proc = Process()
            proc.executableURL = py
            proc.arguments = [cli, "setup", "status", "--json"]
            proc.currentDirectoryURL = root
            let pipe = Pipe()
            proc.standardOutput = pipe
            proc.standardError = FileHandle.nullDevice
            guard (try? proc.run()) != nil else { return }
            proc.waitUntilExit()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return }
            let oc = obj["opencode"] as? [String: Any]
            let piObj = obj["pi"] as? [String: Any]
            let cliObj = obj["cli"] as? [String: Any]
            let ocInst = oc?["installed"] as? Bool ?? false
            let ocConf = oc?["configured"] as? Bool ?? false
            let piInst = piObj?["installed"] as? Bool ?? false
            let piConf = piObj?["configured"] as? Bool ?? false
            let cliInst = cliObj?["installed"] as? Bool ?? false
            await MainActor.run {
                self.opencode = IntegrationInfo(installed: ocInst, configured: ocConf)
                self.pi = IntegrationInfo(installed: piInst, configured: piConf)
                self.cliInstalled = cliInst
            }
        }
    }

    func configureIntegration(_ target: String) {
        var args = [
            runtimeRoot.appendingPathComponent("flint/cli.py").path,
            "setup", target,
            "--port", "\(port)",
            "--api-key", apiKey,
            "--models-dir", modelsRoot.path,
            "--json",
        ]
        if !extraModelsDir.isEmpty {
            args += ["--models-dir", (extraModelsDir as NSString).expandingTildeInPath]
        }
        let proc = Process()
        proc.executableURL = pythonExecutable
        proc.arguments = args
        proc.currentDirectoryURL = runtimeRoot
        let pipe = Pipe()
        proc.standardOutput = pipe
        proc.standardError = pipe
        do {
            try proc.run()
            proc.waitUntilExit()
            refreshIntegrations()
            if proc.terminationStatus == 0 {
                let label = target == "opencode" ? "OpenCode" : (target == "pi" ? "Pi" : "OpenCode & Pi")
                showToast("Configured \(label)")
            } else {
                showToast("Setup failed")
            }
        } catch {
            showToast("Setup error: \(error.localizedDescription)")
        }
    }

    func installCLI() {
        guard let src = bundledCliPath else {
            showToast("CLI binary not found")
            return
        }
        let fm = FileManager.default
        let localBin = fm.homeDirectoryForCurrentUser.appendingPathComponent(".local/bin", isDirectory: true)
        do {
            try fm.createDirectory(at: localBin, withIntermediateDirectories: true)
            let dst = localBin.appendingPathComponent("flint")
            if fm.fileExists(atPath: dst.path) || (try? fm.attributesOfItem(atPath: dst.path)) != nil {
                try? fm.removeItem(at: dst)
            }
            try fm.createSymbolicLink(at: dst, withDestinationURL: src)
            refreshIntegrations()
            showToast("Installed ~/.local/bin/flint")
        } catch {
            showToast("CLI install failed")
        }
    }

    func launchClientInTerminal(_ client: String) {
        let bin = bundledCliPath?.path ?? "flint"
        let cmd = "\"\(bin)\" \(client) --port \(port)"
        let escaped = cmd.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
        let script = """
        tell application "Terminal"
            activate
            do script "\(escaped)"
        end tell
        """
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        proc.arguments = ["-e", script]
        try? proc.run()
    }

    func copyBaseURL() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(baseURLString, forType: .string)
        showToast("Copied \(baseURLString)")
    }

    func openModelsFolder() {
        try? FileManager.default.createDirectory(at: modelsRoot, withIntermediateDirectories: true)
        NSWorkspace.shared.open(modelsRoot)
    }

    func chooseExtraModelsFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = "Add Folder"
        panel.message = "Select an existing folder containing Qwen4 models"
        NSApp.activate(ignoringOtherApps: true)
        if panel.runModal() == .OK, let url = panel.url {
            extraModelsDir = url.path
            showToast("Added \(url.lastPathComponent)")
        }
    }

    func showToast(_ msg: String) {
        toastMessage = msg
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(2.4))
            await MainActor.run {
                if self?.toastMessage == msg {
                    self?.toastMessage = nil
                }
            }
        }
    }
}
