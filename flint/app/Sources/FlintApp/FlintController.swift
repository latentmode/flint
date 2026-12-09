import AppKit
import Foundation
import Observation
import UniformTypeIdentifiers

struct LocalModelEntry: Identifiable, Hashable, Codable {
    let id: String            // e.g. "latentmode/Qwen4-35B-A3B-Q4X-min" or "local/MyModel"
    let name: String          // clean display name
    let path: String          // absolute path to model dir or .gguf file
    let imported: Bool        // true if manually added via Import Local
}

struct CatalogModelEntry: Identifiable, Hashable, Encodable {
    let id: String            // e.g. "latentmode/Qwen4-35B-A3B-Q4X-min-heretic"
    let name: String          // e.g. "Qwen4-35B-A3B-Q4X-min-heretic"
    let sizeHint: String      // e.g. "34.4 GB" or ""
    let downloads: Int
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
        case .starting: return "Starting"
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
    // Single curated LatentMode model featured in the UI
    static let featuredModelId = "latentmode/Qwen4-35B-A3B-Q4X-min"
    static let featuredModelName = "Qwen4-35B-A3B-Q4X-min"
    static let featuredModelSizeHint = "34.4 GB"
    static let defaultDraftRepo = "RadixArk/Qwen4-35B-A3B-Dflash2"

    // Server & preferences
    var serverState: ServerState = .stopped
    var selectedModelId: String {
        didSet { UserDefaults.standard.set(selectedModelId, forKey: "flint.selectedModelId") }
    }
    var appearance: FlintAppearance {
        didSet { UserDefaults.standard.set(appearance.rawValue, forKey: "flint.appearance") }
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

    // Live telemetry from /status
    var liveTps: Double = 0.0
    var sessionTps: Double = 0.0
    var prefillTps: Double = 0.0
    var isGenerating: Bool = false
    var tpsHistory: [Double] = []
    var totalOutputTokens: Int = 0

    // Models
    var installedModels: [LocalModelEntry] = []
    var catalogModels: [CatalogModelEntry] = [
        CatalogModelEntry(id: "latentmode/Qwen4-35B-A3B-Q4X-min", name: "Qwen4-35B-A3B-Q4X-min", sizeHint: "34.4 GB", downloads: 0),
        CatalogModelEntry(id: "latentmode/Qwen4-35B-A3B-Q4X-min-heretic", name: "Qwen4-35B-A3B-Q4X-min-heretic", sizeHint: "34.4 GB", downloads: 0),
        CatalogModelEntry(id: "latentmode/Qwen4-35B-A3B-oQ3e-mtp-coherent", name: "Qwen4-35B-A3B-oQ3e-mtp-coherent", sizeHint: "24.2 GB", downloads: 0),
        CatalogModelEntry(id: "latentmode/Qwen4-35B-A3B-oQ3e-mtp-coherent-heretic", name: "Qwen4-35B-A3B-oQ3e-mtp-coherent-heretic", sizeHint: "24.2 GB", downloads: 0),
    ]
    var isLoadingCatalog: Bool = false
    var modelSizes: [String: String] = [:]
    var draftLocalPath: URL? = nil
    private var importedModels: [LocalModelEntry] = []

    // Downloads
    var activeDownload: DownloadProgress? = nil
    var downloadError: String? = nil

    // Integrations
    var opencode = IntegrationInfo()
    var pi = IntegrationInfo()
    var t3code = IntegrationInfo()
    var cliInstalled: Bool = false
    var toastMessage: String? = nil

    // Logs
    var logLines: [String] = []

    private var serverProcess: Process?
    private var downloadProcess: Process?
    private var downloadBuffer: String = ""
    private var pollTask: Task<Void, Never>?
    private var prevDecodeTokens: Double = 0
    private var prevDecodeWallMs: Double = 0

    init() {
        let d = UserDefaults.standard
        self.selectedModelId = d.string(forKey: "flint.selectedModelId") ?? Self.featuredModelId
        self.appearance = FlintAppearance(rawValue: d.string(forKey: "flint.appearance") ?? "") ?? .dark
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

        if let raw = d.data(forKey: "flint.importedModels"),
           let decoded = try? JSONDecoder().decode([LocalModelEntry].self, from: raw) {
            self.importedModels = decoded
        }

        refreshLocalModels()
        refreshCatalog()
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
        if let res = Bundle.main.resourceURL {
            let bundled = res.appendingPathComponent("runtime", isDirectory: true)
            if FileManager.default.fileExists(atPath: bundled.appendingPathComponent("flint/cli.py").path) {
                return bundled
            }
        }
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
            if FileManager.default.isExecutableFile(atPath: bin.path) { return bin }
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

    var webuiRoot: URL? {
        let fm = FileManager.default
        if let res = Bundle.main.resourceURL {
            let bundled = res.appendingPathComponent("webui", isDirectory: true)
            if fm.fileExists(atPath: bundled.appendingPathComponent("index.html").path) {
                return bundled
            }
        }
        let dev = runtimeRoot.appendingPathComponent("flint/webui/dist", isDirectory: true)
        if fm.fileExists(atPath: dev.appendingPathComponent("index.html").path) {
            return dev
        }
        return nil
    }

    var baseURLString: String { "http://127.0.0.1:\(port)/v1" }

    var selectedModelDisplayName: String {
        if let m = installedModels.first(where: { $0.id == selectedModelId }) {
            return m.name
        }
        return selectedModelId.split(separator: "/").last.map(String.init) ?? selectedModelId
    }

    var isFeaturedInstalled: Bool {
        installedModels.contains { $0.id == Self.featuredModelId }
    }

    func modelEntry(for id: String) -> LocalModelEntry? {
        installedModels.first { $0.id == id }
    }

    // MARK: - Model Discovery & Import

    static func parseHuggingFaceInput(_ raw: String) -> String? {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { return nil }
        for prefix in ["https://huggingface.co/", "http://huggingface.co/", "huggingface.co/", "hf.co/"] {
            if s.lowercased().hasPrefix(prefix) {
                s = String(s.dropFirst(prefix.count))
                break
            }
        }
        let parts = s.split(separator: "/").map(String.init)
        guard parts.count >= 2, !parts[0].isEmpty, !parts[1].isEmpty else { return nil }
        // Strip query string or fragment if pasted from browser
        let repo = parts[1].split(whereSeparator: { $0 == "?" || $0 == "#" }).first.map(String.init) ?? parts[1]
        return "\(parts[0])/\(repo)"
    }

    func refreshLocalModels() {
        let fm = FileManager.default
        var map: [String: LocalModelEntry] = [:]
        var draft: URL? = nil

        let omlxDraft = fm.homeDirectoryForCurrentUser.appendingPathComponent(".omlx/dflash/RadixArk--Qwen4-35B-A3B-Dflash2")
        if fm.fileExists(atPath: omlxDraft.appendingPathComponent("config.json").path) {
            draft = omlxDraft
        }

        // 1. Scan ~/.flint/models + optional extraModelsDir
        var roots: [URL] = [modelsRoot]
        if !extraModelsDir.isEmpty {
            roots.append(URL(fileURLWithPath: (extraModelsDir as NSString).expandingTildeInPath, isDirectory: true))
        }

        for root in roots where fm.fileExists(atPath: root.path) {
            guard let top = try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles]) else {
                continue
            }
            for entry in top {
                let name = entry.lastPathComponent
                if name.hasPrefix("_") || name.hasPrefix(".") { continue }
                if fm.fileExists(atPath: entry.appendingPathComponent("config.json").path) {
                    let id = canonicalId(forFlatName: name)
                    if id.lowercased().contains("dflash") {
                        if draft == nil { draft = entry }
                    } else if map[id] == nil {
                        map[id] = LocalModelEntry(id: id, name: name, path: entry.path, imported: false)
                    }
                } else if entry.pathExtension.lowercased() == "gguf" {
                    let stem = entry.deletingPathExtension().lastPathComponent
                    let id = "local/\(stem)"
                    if map[id] == nil {
                        map[id] = LocalModelEntry(id: id, name: stem, path: entry.path, imported: false)
                    }
                } else {
                    guard let subs = try? fm.contentsOfDirectory(at: entry, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles]) else {
                        continue
                    }
                    for sub in subs where fm.fileExists(atPath: sub.appendingPathComponent("config.json").path) {
                        let repoId = "\(name)/\(sub.lastPathComponent)"
                        if repoId == Self.defaultDraftRepo || repoId.lowercased().contains("dflash") {
                            draft = sub
                        } else if map[repoId] == nil {
                            map[repoId] = LocalModelEntry(id: repoId, name: sub.lastPathComponent, path: sub.path, imported: false)
                        }
                    }
                }
            }
        }

        // 2. Include manually imported local models / GGUF files
        for imp in importedModels where fm.fileExists(atPath: imp.path) {
            if map[imp.id] == nil {
                map[imp.id] = imp
            }
        }

        // Order: featured model first, then alphabetical
        let sorted = map.values.sorted { a, b in
            if a.id == Self.featuredModelId { return true }
            if b.id == Self.featuredModelId { return false }
            return a.name.localizedCaseInsensitiveCompare(b.name) == .orderedAscending
        }
        installedModels = sorted
        draftLocalPath = draft

        // If selected model isn't installed yet but another is, keep selectedModelId (user might want to download featured)
        let snapshot = sorted
        Task.detached(priority: .utility) {
            var sizes: [String: String] = [:]
            for m in snapshot {
                let bytes = Self.pathSize(URL(fileURLWithPath: m.path))
                if bytes > 0 {
                    sizes[m.id] = Self.formatBytes(bytes)
                }
            }
            await MainActor.run {
                self.modelSizes = sizes
            }
        }
    }

    func importLocalModel() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = "Import"
        panel.message = "Choose a model folder (containing config.json or safetensors) or a .gguf file"
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let url = panel.url else { return }

        let fm = FileManager.default
        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: url.path, isDirectory: &isDir) else { return }

        if isDir.boolValue {
            if fm.fileExists(atPath: url.appendingPathComponent("config.json").path) {
                let name = url.lastPathComponent
                let id = canonicalId(forFlatName: name)
                let entry = LocalModelEntry(id: id, name: name, path: url.path, imported: true)
                importedModels.removeAll { $0.id == id }
                importedModels.append(entry)
                saveImportedModels()
                refreshLocalModels()
                selectedModelId = id
                showToast("Imported \(name)")
            } else {
                // Treat as a parent folder containing multiple models
                extraModelsDir = url.path
                showToast("Linked folder \(url.lastPathComponent)")
            }
        } else if url.pathExtension.lowercased() == "gguf" {
            let stem = url.deletingPathExtension().lastPathComponent
            let id = "local/\(stem)"
            let entry = LocalModelEntry(id: id, name: stem, path: url.path, imported: true)
            importedModels.removeAll { $0.id == id }
            importedModels.append(entry)
            saveImportedModels()
            refreshLocalModels()
            selectedModelId = id
            showToast("Imported \(stem)")
        } else {
            showToast("Select a model folder or .gguf file")
        }
    }

    func removeModel(_ model: LocalModelEntry, deleteFiles: Bool = false) {
        if serverState.isActive && selectedModelId == model.id {
            stopServer()
        }
        importedModels.removeAll { $0.id == model.id }
        saveImportedModels()
        if deleteFiles && model.path.hasPrefix(modelsRoot.path) {
            try? FileManager.default.removeItem(atPath: model.path)
        }
        refreshLocalModels()
        showToast("Removed \(model.name)")
    }

    private func saveImportedModels() {
        if let data = try? JSONEncoder().encode(importedModels) {
            UserDefaults.standard.set(data, forKey: "flint.importedModels")
        }
    }

    func refreshCatalog() {
        guard !isLoadingCatalog else { return }
        isLoadingCatalog = true
        let fallbackSizes: [String: String] = [
            "latentmode/Qwen4-35B-A3B-Q4X-min": "34.4 GB",
            "latentmode/Qwen4-35B-A3B-Q4X-min-heretic": "34.4 GB",
            "latentmode/Qwen4-35B-A3B-oQ3e-mtp-coherent": "24.2 GB",
            "latentmode/Qwen4-35B-A3B-oQ3e-mtp-coherent-heretic": "24.2 GB",
        ]
        Task { [weak self] in
            defer {
                Task { @MainActor [weak self] in
                    self?.isLoadingCatalog = false
                }
            }
            guard let url = URL(string: "https://huggingface.co/api/models?author=latentmode&sort=lastModified&direction=-1") else {
                return
            }
            var req = URLRequest(url: url)
            req.timeoutInterval = 8
            guard let (data, resp) = try? await URLSession.shared.data(for: req),
                  let http = resp as? HTTPURLResponse, http.statusCode == 200,
                  let arr = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
                return
            }
            var parsed: [CatalogModelEntry] = []
            for item in arr {
                guard let id = item["id"] as? String, !id.isEmpty else { continue }
                if (item["private"] as? Bool) == true { continue }
                let name = id.split(separator: "/").last.map(String.init) ?? id
                let downloads = (item["downloads"] as? NSNumber)?.intValue ?? 0
                let sizeHint = fallbackSizes[id] ?? ""
                parsed.append(CatalogModelEntry(id: id, name: name, sizeHint: sizeHint, downloads: downloads))
            }
            guard !parsed.isEmpty else { return }
            let priority: [String: Int] = [
                "latentmode/Qwen4-35B-A3B-Q4X-min": 0,
                "latentmode/Qwen4-35B-A3B-Q4X-min-heretic": 1,
                "latentmode/Qwen4-35B-A3B-oQ3e-mtp-coherent": 2,
                "latentmode/Qwen4-35B-A3B-oQ3e-mtp-coherent-heretic": 3,
            ]
            parsed.sort { a, b in
                let pa = priority[a.id] ?? 100
                let pb = priority[b.id] ?? 100
                if pa != pb { return pa < pb }
                return a.name.localizedCaseInsensitiveCompare(b.name) == .orderedAscending
            }
            let finalList = parsed
            await MainActor.run { [weak self] in
                guard let self else { return }
                self.catalogModels = finalList
                self.refreshLocalModels()
            }
        }
    }

    private func canonicalId(forFlatName name: String) -> String {
        if let match = catalogModels.first(where: { $0.name == name }) {
            return match.id
        }
        switch name {
        case "Qwen4-35B-A3B-Q4X-min": return Self.featuredModelId
        case "Qwen4-35B-A3B-Q4X-min-heretic": return "latentmode/Qwen4-35B-A3B-Q4X-min-heretic"
        case "Qwen4-35B-A3B-oQ3e-mtp-coherent": return "latentmode/Qwen4-35B-A3B-oQ3e-mtp-coherent"
        case "Qwen4-35B-A3B-oQ3e-mtp-coherent-heretic": return "latentmode/Qwen4-35B-A3B-oQ3e-mtp-coherent-heretic"
        default: return "local/\(name)"
        }
    }

    nonisolated private static func pathSize(_ url: URL) -> Int64 {
        let fm = FileManager.default
        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: url.path, isDirectory: &isDir) else { return 0 }
        if !isDir.boolValue {
            return Int64((try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
        }
        guard let en = fm.enumerator(at: url, includingPropertiesForKeys: [.fileSizeKey], options: [.skipsHiddenFiles]) else {
            return 0
        }
        var total: Int64 = 0
        for case let f as URL in en {
            if let sz = try? f.resourceValues(forKeys: [.fileSizeKey]).fileSize {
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

    // MARK: - Server Lifecycle & Model Switching

    func selectModel(_ id: String) {
        guard id != selectedModelId else { return }
        let wasRunning = serverState.isActive
        selectedModelId = id
        if wasRunning {
            stopServer()
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .milliseconds(700))
                self?.startServer()
            }
        }
    }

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
        liveTps = 0
        sessionTps = 0
        prefillTps = 0
        isGenerating = false
        tpsHistory.removeAll()
        prevDecodeTokens = 0
        prevDecodeWallMs = 0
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

        if let entry = modelEntry(for: selectedModelId) {
            args += ["--model-dir", entry.path, "--offline"]
            if speculativeEnabled, let dpath = draftLocalPath {
                args += ["--draft-model", dpath.path]
            }
        } else if speculativeEnabled {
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
        env["PYTHONDONTWRITEBYTECODE"] = "1"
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
                self.pollTask?.cancel()
                self.serverProcess = nil
                self.isGenerating = false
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
            startStatusPolling()
        } catch {
            self.serverState = .error(error.localizedDescription)
        }
    }

    func stopServer() {
        pollTask?.cancel()
        pollTask = nil
        serverState = .stopped
        isGenerating = false
        liveTps = 0
        guard let proc = serverProcess else { return }
        serverProcess = nil
        if proc.isRunning {
            proc.terminate()
            DispatchQueue.global().asyncAfter(deadline: .now() + 5.0) {
                if proc.isRunning { kill(proc.processIdentifier, SIGKILL) }
            }
        }
    }

    private func startStatusPolling() {
        pollTask?.cancel()
        let statusURL = URL(string: "http://127.0.0.1:\(port)/status")!
        let key = apiKey
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                var req = URLRequest(url: statusURL)
                req.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
                req.timeoutInterval = 1.5
                if let (data, resp) = try? await URLSession.shared.data(for: req),
                   let http = resp as? HTTPURLResponse, http.statusCode == 200,
                   let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                    let metrics = obj["metrics"] as? [String: Any]
                    let decToks = (metrics?["decode_output_tokens"] as? NSNumber)?.doubleValue ?? 0
                    let decWall = (metrics?["decode_wall_ms"] as? NSNumber)?.doubleValue ?? 0
                    let avgTps = (metrics?["decode_tokens_per_second"] as? NSNumber)?.doubleValue ?? 0
                    let preTps = (metrics?["prefill_tokens_per_second"] as? NSNumber)?.doubleValue ?? 0
                    await MainActor.run { [weak self] in
                        guard let self else { return }
                        if case .starting = self.serverState {
                            self.serverState = .running
                        }
                        self.sessionTps = avgTps
                        self.prefillTps = preTps
                        self.totalOutputTokens = Int(decToks)

                        let dTok = decToks - self.prevDecodeTokens
                        let dMs = decWall - self.prevDecodeWallMs
                        self.prevDecodeTokens = decToks
                        self.prevDecodeWallMs = decWall

                        if dTok > 0 && dMs > 0 {
                            let inst = (dTok * 1000.0) / dMs
                            self.isGenerating = true
                            self.liveTps = inst
                            self.tpsHistory.append(inst)
                            if self.tpsHistory.count > 24 {
                                self.tpsHistory.removeFirst(self.tpsHistory.count - 24)
                            }
                        } else {
                            self.isGenerating = false
                            if avgTps > 0 && self.liveTps == 0 {
                                self.liveTps = avgTps
                            }
                        }
                    }
                }
                try? await Task.sleep(for: .milliseconds(900))
            }
        }
    }

    private func probeExistingServer() {
        let url = URL(string: "http://127.0.0.1:\(port)/status")!
        let key = apiKey
        Task { [weak self] in
            var req = URLRequest(url: url)
            req.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
            req.timeoutInterval = 1.2
            if let (_, resp) = try? await URLSession.shared.data(for: req),
               let http = resp as? HTTPURLResponse, http.statusCode == 200 {
                await MainActor.run {
                    guard let self else { return }
                    if self.serverState == .stopped {
                        self.serverState = .running
                        self.startStatusPolling()
                    }
                }
            }
        }
    }

    private func appendLog(_ line: String) {
        logLines.append(line)
        if logLines.count > 300 {
            logLines.removeFirst(logLines.count - 300)
        }
    }

    // MARK: - Fast Model Downloads (hf_xet)

    func downloadModel(_ rawInput: String) {
        guard let repoId = Self.parseHuggingFaceInput(rawInput) else {
            downloadError = "Enter a Hugging Face URL or owner/repo"
            return
        }
        guard activeDownload == nil else { return }
        downloadError = nil
        activeDownload = DownloadProgress(repoId: repoId)

        let proc = Process()
        proc.executableURL = pythonExecutable
        proc.arguments = [
            "-u", runtimeRoot.appendingPathComponent("flint/download.py").path,
            repoId, "--json", "--workers", "8",
        ]
        proc.currentDirectoryURL = runtimeRoot
        var env = ProcessInfo.processInfo.environment
        env["HF_XET_HIGH_PERFORMANCE"] = "1"
        env["HF_HUB_DISABLE_PROGRESS_BARS"] = "1"
        env["HF_XET_DISABLE_PROGRESS_BARS"] = "1"
        env["TQDM_DISABLE"] = "1"
        env["PYTHONUNBUFFERED"] = "1"
        env["PYTHONDONTWRITEBYTECODE"] = "1"
        env["FLINT_MODELS_DIR"] = modelsRoot.path
        proc.environment = env

        let outPipe = Pipe()
        let errPipe = Pipe()
        proc.standardOutput = outPipe
        proc.standardError = errPipe

        downloadBuffer = ""
        outPipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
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
            outPipe.fileHandleForReading.readabilityHandler = nil
            let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
            let errText = String(data: errData, encoding: .utf8)?
                .split(whereSeparator: \.isNewline)
                .map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) }
                .last(where: { !$0.isEmpty })
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.downloadProcess = nil
                let completedRepo = self.activeDownload?.repoId
                self.activeDownload = nil
                self.refreshLocalModels()
                if p.terminationStatus == 0, let repo = completedRepo {
                    let shortName = repo.split(separator: "/").last.map(String.init) ?? repo
                    if repo != Self.defaultDraftRepo {
                        self.selectedModelId = repo
                        self.showToast("Downloaded \(shortName) — ready to start")
                    } else {
                        self.showToast("Downloaded \(shortName)")
                    }
                } else if p.terminationStatus != 130 && p.terminationReason != .uncaughtSignal {
                    if self.downloadError == nil {
                        self.downloadError = errText ?? "Download failed (exit \(p.terminationStatus))"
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

    private func handleDownloadLine(_ rawLine: String) {
        guard let braceIdx = rawLine.firstIndex(of: "{") else { return }
        let line = String(rawLine[braceIdx...])
        guard let data = line.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let event = obj["event"] as? String else {
            return
        }
        guard var dl = activeDownload else {
            if event == "error" {
                downloadError = obj["message"] as? String ?? "Download failed"
            }
            return
        }
        switch event {
        case "resolving":
            dl.phase = "Resolving…"
            activeDownload = dl
        case "start":
            dl.phase = "Downloading"
            dl.totalBytes = (obj["total_bytes"] as? NSNumber)?.int64Value ?? 0
            activeDownload = dl
        case "progress":
            dl.phase = "Downloading"
            dl.downloadedBytes = (obj["downloaded_bytes"] as? NSNumber)?.int64Value ?? 0
            dl.totalBytes = (obj["total_bytes"] as? NSNumber)?.int64Value ?? dl.totalBytes
            dl.speedBps = (obj["speed_bps"] as? NSNumber)?.int64Value ?? 0
            dl.pct = (obj["pct"] as? NSNumber)?.doubleValue ?? 0.0
            activeDownload = dl
        case "done":
            dl.pct = 100.0
            dl.phase = "Complete"
            activeDownload = dl
        case "error":
            downloadError = obj["message"] as? String ?? "Download failed"
        default:
            break
        }
    }

    // MARK: - Integrations

    func refreshIntegrations() {
        let py = pythonExecutable
        let cli = runtimeRoot.appendingPathComponent("flint/cli.py").path
        let root = runtimeRoot
        Task.detached(priority: .utility) {
            let proc = Process()
            proc.executableURL = py
            proc.arguments = [cli, "setup", "status", "--json"]
            proc.currentDirectoryURL = root
            var env = ProcessInfo.processInfo.environment
            env["PYTHONDONTWRITEBYTECODE"] = "1"
            proc.environment = env
            let pipe = Pipe()
            proc.standardOutput = pipe
            proc.standardError = FileHandle.nullDevice
            guard (try? proc.run()) != nil else { return }
            proc.waitUntilExit()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return }
            let oc = obj["opencode"] as? [String: Any]
            let piObj = obj["pi"] as? [String: Any]
            let t3Obj = obj["t3code"] as? [String: Any]
            let cliObj = obj["cli"] as? [String: Any]
            let ocInst = oc?["installed"] as? Bool ?? false
            let ocConf = oc?["configured"] as? Bool ?? false
            let piInst = piObj?["installed"] as? Bool ?? false
            let piConf = piObj?["configured"] as? Bool ?? false
            let t3Inst = t3Obj?["installed"] as? Bool ?? false
            let t3Conf = t3Obj?["configured"] as? Bool ?? false
            let cliInst = cliObj?["installed"] as? Bool ?? false
            await MainActor.run {
                self.opencode = IntegrationInfo(installed: ocInst, configured: ocConf)
                self.pi = IntegrationInfo(installed: piInst, configured: piConf)
                self.t3code = IntegrationInfo(installed: t3Inst, configured: t3Conf)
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
        var env = ProcessInfo.processInfo.environment
        env["PYTHONDONTWRITEBYTECODE"] = "1"
        proc.environment = env
        let pipe = Pipe()
        proc.standardOutput = pipe
        proc.standardError = pipe
        do {
            try proc.run()
            proc.waitUntilExit()
            refreshIntegrations()
            if proc.terminationStatus == 0 {
                let label: String
                switch target {
                case "opencode": label = "OpenCode"
                case "pi": label = "Pi"
                case "t3code": label = "T3 Code"
                default: label = "Agents"
                }
                showToast("Connected \(label)")
            } else {
                showToast("Setup failed")
            }
        } catch {
            showToast("Setup failed")
        }
    }

    func installCLI() {
        guard let src = bundledCliPath else { return }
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
        if client == "t3code" {
            let appDirs = [
                URL(fileURLWithPath: "/Applications", isDirectory: true),
                FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications", isDirectory: true),
            ]
            for dir in appDirs {
                if let entries = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) {
                    if let app = entries.first(where: {
                        $0.pathExtension == "app" &&
                        ($0.lastPathComponent.lowercased().contains("t3 code") || $0.lastPathComponent.lowercased() == "t3code.app")
                    }) {
                        NSWorkspace.shared.open(app)
                        return
                    }
                }
            }
            if let url = URL(string: "https://t3.codes") {
                NSWorkspace.shared.open(url)
            }
            return
        }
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
        copyText(baseURLString, label: "Copied endpoint")
    }

    func copyText(_ text: String, label: String? = nil) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        showToast(label ?? "Copied")
    }

    func clearLogs() {
        logLines.removeAll()
    }

    func revealInFinder(_ path: String) {
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
    }

    func openModelsFolder() {
        try? FileManager.default.createDirectory(at: modelsRoot, withIntermediateDirectories: true)
        NSWorkspace.shared.open(modelsRoot)
    }

    func showToast(_ msg: String) {
        toastMessage = msg
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(2.2))
            await MainActor.run {
                if self?.toastMessage == msg { self?.toastMessage = nil }
            }
        }
    }
}
