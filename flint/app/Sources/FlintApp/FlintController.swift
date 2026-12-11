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
    let id: String            // e.g. "brainnxdomain/Hemmingway-1.5-Unlocked-Core"
    let name: String          // e.g. "Hemmingway-1.5-Unlocked"
    let description: String   // concise 1-liner shown in UI
    let sizeHint: String      // e.g. "16.8 GB" or ""
    let downloadSpec: String  // "owner/repo" or "owner/repo:file.gguf"
    let downloads: Int
}

struct DraftSpec: Equatable {
    let repo: String          // e.g. "incoai/Qwen3.8-27B-DFlash2"
    let sizeHint: String      // e.g. "3.9 GB"
    let familyLabel: String   // e.g. "Qwen3.8-27B / Hemmingway"
}

struct DownloadProgress: Equatable {
    let repoId: String
    var downloadedBytes: Int64 = 0
    var totalBytes: Int64 = 0
    var speedBps: Int64 = 0
    var pct: Double = 0.0
    var phase: String = "Resolving…"
    var retrying: Bool = false
    var statusDetail: String = ""
}

struct PartialDownloadEntry: Identifiable, Hashable, Encodable {
    let id: String            // e.g. "latentmode/Qwen4-35B-A3B-Q4X-min"
    let name: String          // e.g. "Qwen4-35B-A3B-Q4X-min"
    let path: String          // absolute path to partial dir under ~/.flint/models
    let downloadedBytes: Int64
    let totalBytes: Int64     // 0 if unknown (legacy incomplete folder)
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
    static let featuredModelDescription = "Fast 4-bit coding & general workhorse with vision — best on 36 GB+ Macs."
    static let featuredModelSizeHint = "34.4 GB"
    static let defaultDraftRepo = "incoai/Qwen4-35B-A3B-DFlash2"

    static let hemmingwayModelId = "brainnxdomain/Hemmingway-1.5-Unlocked-Core"
    static let hemmingwayDownloadSpec = "brainnxdomain/Hemmingway-1.5-Unlocked-Core:Hemmingway-1.5-Unlocked-Core-MTP-Q4_K_M.gguf"

    static let curatedNonLatentCatalog: [CatalogModelEntry] = [
        CatalogModelEntry(
            id: hemmingwayModelId,
            name: "Hemmingway-1.5-Unlocked",
            description: "Uncensored 27B literary writer — #1 local prose on EQ-Bench, near-zero AI slop.",
            sizeHint: "16.8 GB",
            downloadSpec: hemmingwayDownloadSpec,
            downloads: 0
        ),
    ]

    static let knownDraftRepos: Set<String> = [
        "latentmode/Hemmingway-1.5-Unlocked-DFlash2",
        "incoai/Qwen4-35B-A3B-DFlash2",
        "RadixArk/Qwen4-35B-A3B-Dflash2",
        "incoai/Qwen3.8-27B-DFlash2",
        "incoai/Qwen3.6-35B-A3B-DFlash2",
        "incoai/Ornith-1.5-122B-DFlash2",
        "incoai/Qwen3.8-Flash-Next-DFlash2",
        "incoai/Inkling-2-Mini-DFlash2",
        "incoai/Flint-DFlash2",
    ]

    static func isDraftRepo(_ id: String) -> Bool {
        let lower = id.lowercased()
        if lower.contains("dflash") { return true }
        return knownDraftRepos.contains { $0.lowercased() == lower }
    }

    static func descriptionForModel(_ id: String) -> String {
        switch id {
        case "latentmode/Qwen4-35B-A3B-Q4X-min":
            return featuredModelDescription
        case "latentmode/Qwen4-35B-A3B-Q4X-min-heretic":
            return "Uncensored 4-bit Qwen 4 — full coding & vision smarts with refusals removed."
        case "latentmode/Qwen4-35B-A3B-Q4X-min-heretic-heavy":
            return "Heavily decensored 4-bit Qwen 4 — near-zero refusals with vision intact."
        case "latentmode/Qwen4-35B-A3B-oQ3e-mtp-coherent":
            return "Compact 3-bit Qwen 4 tuned for 24–32 GB Macs with coherent long context."
        case "latentmode/Qwen4-35B-A3B-oQ3e-mtp-coherent-heretic":
            return "Uncensored compact 3-bit Qwen 4 for 24–32 GB Macs."
        case hemmingwayModelId:
            return "Uncensored 27B literary writer — #1 local prose on EQ-Bench, near-zero AI slop."
        default:
            let low = id.lowercased()
            if low.contains("heretic") && low.contains("qwen4") {
                return "Uncensored Qwen 4 checkpoint tuned for Apple Silicon."
            }
            if low.contains("qwen4") {
                return "Qwen 4 35B-A3B MoE checkpoint optimized for Apple Silicon."
            }
            if low.contains("hemmingway") || low.contains("hemingway") {
                return "27B creative writing & literature specialist built on Qwen 3.8."
            }
            return ""
        }
    }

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
    var kvFormat: String {
        didSet { UserDefaults.standard.set(kvFormat, forKey: "flint.kvFormat") }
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
    var isPrefilling: Bool = false
    var tpsHistory: [Double] = []
    var totalOutputTokens: Int = 0
    var startupDetail: String = ""

    // Models
    var installedModels: [LocalModelEntry] = []
    var catalogModels: [CatalogModelEntry] = [
        CatalogModelEntry(
            id: "latentmode/Qwen4-35B-A3B-Q4X-min",
            name: "Qwen4-35B-A3B-Q4X-min",
            description: "Fast 4-bit coding & general workhorse with vision — best on 36 GB+ Macs.",
            sizeHint: "34.4 GB",
            downloadSpec: "latentmode/Qwen4-35B-A3B-Q4X-min",
            downloads: 0
        ),
        CatalogModelEntry(
            id: "latentmode/Qwen4-35B-A3B-Q4X-min-heretic",
            name: "Qwen4-35B-A3B-Q4X-min-heretic",
            description: "Uncensored 4-bit Qwen 4 — full coding & vision smarts with refusals removed.",
            sizeHint: "34.4 GB",
            downloadSpec: "latentmode/Qwen4-35B-A3B-Q4X-min-heretic",
            downloads: 0
        ),
        CatalogModelEntry(
            id: "latentmode/Qwen4-35B-A3B-oQ3e-mtp-coherent",
            name: "Qwen4-35B-A3B-oQ3e-mtp-coherent",
            description: "Compact 3-bit Qwen 4 tuned for 24–32 GB Macs with coherent long context.",
            sizeHint: "31.3 GB",
            downloadSpec: "latentmode/Qwen4-35B-A3B-oQ3e-mtp-coherent",
            downloads: 0
        ),
        CatalogModelEntry(
            id: "latentmode/Qwen4-35B-A3B-oQ3e-mtp-coherent-heretic",
            name: "Qwen4-35B-A3B-oQ3e-mtp-coherent-heretic",
            description: "Uncensored compact 3-bit Qwen 4 for 24–32 GB Macs.",
            sizeHint: "31.3 GB",
            downloadSpec: "latentmode/Qwen4-35B-A3B-oQ3e-mtp-coherent-heretic",
            downloads: 0
        ),
        CatalogModelEntry(
            id: "brainnxdomain/Hemmingway-1.5-Unlocked-Core",
            name: "Hemmingway-1.5-Unlocked",
            description: "Uncensored 27B literary writer — #1 local prose on EQ-Bench, near-zero AI slop.",
            sizeHint: "16.8 GB",
            downloadSpec: "brainnxdomain/Hemmingway-1.5-Unlocked-Core:Hemmingway-1.5-Unlocked-Core-MTP-Q4_K_M.gguf",
            downloads: 0
        ),
    ]
    var isLoadingCatalog: Bool = false
    var modelSizes: [String: String] = [:]
    var installedDraftPaths: [String: URL] = [:]
    /// Start the server as soon as this speculative drafter finishes downloading.
    private var pendingStartDraftRepo: String? = nil
    private var importedModels: [LocalModelEntry] = []

    // Downloads
    var activeDownload: DownloadProgress? = nil
    var partialDownloads: [PartialDownloadEntry] = []
    var downloadError: String? = nil

    // Integrations
    var opencode = IntegrationInfo()
    var pi = IntegrationInfo()
    var t3code = IntegrationInfo()
    var cliInstalled: Bool = false
    var toastMessage: String? = nil

    // Logs
    var logLines: [String] = []

    // OTA Updates
    var updateState: UpdateState = UpdateState(currentVersion: "0.0.0")
    private var updateCheckTimerTask: Task<Void, Never>?

    private var serverProcess: Process?
    private var downloadProcess: Process?
    private var downloadBuffer: String = ""
    private var pausingDownload: Bool = false
    private var discardingRepoId: String? = nil
    private var pollTask: Task<Void, Never>?
    private var prevDecodeTokens: Double = 0
    private var prevDecodeWallMs: Double = 0
    private var prevPrefillRows: Double = 0

    init() {
        let d = UserDefaults.standard
        self.selectedModelId = d.string(forKey: "flint.selectedModelId") ?? Self.featuredModelId
        self.appearance = FlintAppearance(rawValue: d.string(forKey: "flint.appearance") ?? "") ?? .dark
        self.visionEnabled = d.object(forKey: "flint.visionEnabled") == nil ? true : d.bool(forKey: "flint.visionEnabled")
        self.speculativeEnabled = d.object(forKey: "flint.speculativeEnabled") == nil ? true : d.bool(forKey: "flint.speculativeEnabled")
        let gb = Int(ProcessInfo.processInfo.physicalMemory / (1024 * 1024 * 1024))
        self.kvFormat = d.string(forKey: "flint.kvFormat") ?? (gb <= 32 ? "nvfp4" : "int8")
        let savedPort = d.integer(forKey: "flint.port")
        self.port = savedPort > 0 ? savedPort : 8000
        self.apiKey = d.string(forKey: "flint.apiKey") ?? "1234"
        self.extraModelsDir = d.string(forKey: "flint.extraModelsDir") ?? ""

        if let savedMem = d.string(forKey: "flint.maxMemory"), !savedMem.isEmpty {
            self.maxMemory = savedMem
        } else {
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

        self.updateState = UpdateState(
            currentVersion: FlintUpdater.resolveCurrentVersion(runtimeRoot: self.runtimeRoot)
        )
        schedulePeriodicUpdateChecks()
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
        // Preserve optional ':file_or_pattern' suffix for single-file GGUF downloads
        var fileSuffix: String? = nil
        if let colon = s.firstIndex(of: ":") {
            let after = String(s[s.index(after: colon)...]).trimmingCharacters(in: .whitespacesAndNewlines)
            if !after.isEmpty {
                fileSuffix = after
            }
            s = String(s[..<colon])
        }
        let parts = s.split(separator: "/").map(String.init)
        guard parts.count >= 2, !parts[0].isEmpty, !parts[1].isEmpty else { return nil }
        // Strip query string or fragment if pasted from browser
        let repo = parts[1].split(whereSeparator: { $0 == "?" || $0 == "#" }).first.map(String.init) ?? parts[1]
        let base = "\(parts[0])/\(repo)"
        if let suffix = fileSuffix {
            return "\(base):\(suffix)"
        }
        return base
    }

    static func repoIdFromSpec(_ spec: String) -> String {
        if let colon = spec.firstIndex(of: ":") {
            return String(spec[..<colon])
        }
        return spec
    }

    private enum ModelDirStatus {
        case complete
        case partial(repoId: String?, totalBytes: Int64)
        case notModel
    }

    private static let weightExtensions: Set<String> = ["safetensors", "gguf", "bin", "npz", "mlx"]

    private static func hasIncompleteCacheFiles(in dir: URL) -> Bool {
        let fm = FileManager.default
        let dlCache = dir
            .appendingPathComponent(".cache", isDirectory: true)
            .appendingPathComponent("huggingface", isDirectory: true)
            .appendingPathComponent("download", isDirectory: true)
        guard fm.fileExists(atPath: dlCache.path),
              let en = fm.enumerator(at: dlCache, includingPropertiesForKeys: nil) else {
            return false
        }
        for case let f as URL in en {
            if f.lastPathComponent.hasSuffix(".incomplete") {
                return true
            }
        }
        return false
    }

    private static func inspectModelDirectory(_ dir: URL) -> ModelDirStatus {
        let fm = FileManager.default
        let downloadingMarker = dir.appendingPathComponent(".flint-downloading.json")
        if fm.fileExists(atPath: downloadingMarker.path) {
            var repo: String? = nil
            var totalBytes: Int64 = 0
            if let data = try? Data(contentsOf: downloadingMarker),
               let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                repo = obj["repo"] as? String
                totalBytes = (obj["total_bytes"] as? NSNumber)?.int64Value ?? 0
            }
            return .partial(repoId: repo, totalBytes: totalBytes)
        }

        let completeMarker = dir.appendingPathComponent(".flint-complete.json")
        if fm.fileExists(atPath: completeMarker.path) {
            return .complete
        }

        let hasConfig = fm.fileExists(atPath: dir.appendingPathComponent("config.json").path)
        let hasIncomplete = hasIncompleteCacheFiles(in: dir)
        if hasIncomplete {
            return .partial(repoId: nil, totalBytes: 0)
        }
        if let entries = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.fileSizeKey], options: [.skipsHiddenFiles]) {
            if entries.contains(where: { $0.pathExtension.lowercased() == "aria2" }) {
                return .partial(repoId: nil, totalBytes: 0)
            }
            if !hasConfig {
                // Accept single-file or split GGUF model folders without config.json
                for f in entries where f.pathExtension.lowercased() == "gguf" {
                    let size = (try? f.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
                    if size > 0 {
                        return .complete
                    }
                }
                return .notModel
            }
        } else if !hasConfig {
            return .notModel
        }

        // If a sharded safetensors index exists, verify every referenced shard is present and non-empty.
        let indexURL = dir.appendingPathComponent("model.safetensors.index.json")
        if fm.fileExists(atPath: indexURL.path) {
            guard let data = try? Data(contentsOf: indexURL),
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let weightMap = obj["weight_map"] as? [String: String],
                  !weightMap.isEmpty else {
                return .partial(repoId: nil, totalBytes: 0)
            }
            for shard in Set(weightMap.values) {
                let shardURL = dir.appendingPathComponent(shard)
                let size = (try? shardURL.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
                if size <= 0 {
                    return .partial(repoId: nil, totalBytes: 0)
                }
            }
            return .complete
        }

        // Unsharded folder: require at least one non-empty model weight file.
        if let en = fm.enumerator(at: dir, includingPropertiesForKeys: [.fileSizeKey], options: [.skipsHiddenFiles]) {
            for case let f as URL in en {
                if weightExtensions.contains(f.pathExtension.lowercased()) {
                    let size = (try? f.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
                    if size > 0 {
                        return .complete
                    }
                }
            }
        }
        return .partial(repoId: nil, totalBytes: 0)
    }

    private static func registerDraft(_ id: String, url: URL, into drafts: inout [String: URL]) {
        let lower = id.lowercased()
        // Canonicalize known drafter names so auto-lookup finds them reliably
        if (lower.contains("hemmingway") || lower.contains("hemingway")) && lower.contains("dflash") {
            drafts["latentmode/Hemmingway-1.5-Unlocked-DFlash2"] = url
            return
        }
        if lower == "incoai/qwen4-35b-a3b-dflash2" {
            drafts["incoai/Qwen4-35B-A3B-DFlash2"] = url
            return
        }
        if lower.contains("qwen4") && lower.contains("dflash") {
            if drafts["incoai/Qwen4-35B-A3B-DFlash2"] == nil {
                drafts["incoai/Qwen4-35B-A3B-DFlash2"] = url
            }
            return
        }
        if lower.contains("qwen3.8-27b") && lower.contains("dflash") {
            drafts["incoai/Qwen3.8-27B-DFlash2"] = url
            return
        }
        if lower.contains("qwen3.6-35b") && lower.contains("dflash") {
            drafts["incoai/Qwen3.6-35B-A3B-DFlash2"] = url
            return
        }
        if lower.contains("ornith") && lower.contains("dflash") {
            drafts["incoai/Ornith-1.5-122B-DFlash2"] = url
            return
        }
        if lower.contains("flash-next") && lower.contains("dflash") {
            drafts["incoai/Qwen3.8-Flash-Next-DFlash2"] = url
            return
        }
        if lower.contains("inkling-2-mini") && lower.contains("dflash") {
            drafts["incoai/Inkling-2-Mini-DFlash2"] = url
            return
        }
        if lower.contains("flint-dflash") {
            drafts["incoai/Flint-DFlash2"] = url
            return
        }
        drafts[id] = url
    }

    func refreshLocalModels() {
        let fm = FileManager.default
        var map: [String: LocalModelEntry] = [:]
        var partialRaw: [String: (name: String, path: String, totalBytes: Int64)] = [:]
        var drafts: [String: URL] = [:]
        let modelsRootPath = modelsRoot.path

        let omlxDraft = fm.homeDirectoryForCurrentUser.appendingPathComponent(".omlx/dflash/RadixArk--Qwen4-35B-A3B-Dflash2")
        if case .complete = Self.inspectModelDirectory(omlxDraft) {
            Self.registerDraft("RadixArk/Qwen4-35B-A3B-Dflash2", url: omlxDraft, into: &drafts)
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

                let isDir = (try? entry.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
                if !isDir {
                    if entry.pathExtension.lowercased() == "gguf" {
                        let stem = entry.deletingPathExtension().lastPathComponent
                        let id = "local/\(stem)"
                        if map[id] == nil {
                            map[id] = LocalModelEntry(id: id, name: stem, path: entry.path, imported: false)
                        }
                    }
                    continue
                }

                switch Self.inspectModelDirectory(entry) {
                case .complete:
                    let id = canonicalId(forFlatName: name)
                    if Self.isDraftRepo(id) || name.lowercased().contains("dflash") {
                        Self.registerDraft(id, url: entry, into: &drafts)
                    } else if map[id] == nil {
                        let displayName = catalogModels.first(where: { $0.id == id })?.name ?? name
                        map[id] = LocalModelEntry(id: id, name: displayName, path: entry.path, imported: false)
                    }
                case .partial(let repo, let totalBytes):
                    if entry.path.hasPrefix(modelsRootPath) {
                        let id = repo ?? canonicalId(forFlatName: name)
                        let displayName = catalogModels.first(where: { $0.id == id })?.name
                            ?? (id.split(separator: "/").last.map(String.init) ?? name)
                        partialRaw[id] = (name: displayName, path: entry.path, totalBytes: totalBytes)
                    }
                case .notModel:
                    guard let subs = try? fm.contentsOfDirectory(at: entry, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles]) else {
                        continue
                    }
                    for sub in subs {
                        let subIsDir = (try? sub.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
                        guard subIsDir else { continue }
                        let defaultRepoId = "\(name)/\(sub.lastPathComponent)"
                        switch Self.inspectModelDirectory(sub) {
                        case .complete:
                            if Self.isDraftRepo(defaultRepoId) {
                                Self.registerDraft(defaultRepoId, url: sub, into: &drafts)
                            } else if map[defaultRepoId] == nil {
                                let displayName = catalogModels.first(where: { $0.id == defaultRepoId })?.name ?? sub.lastPathComponent
                                map[defaultRepoId] = LocalModelEntry(id: defaultRepoId, name: displayName, path: sub.path, imported: false)
                            }
                        case .partial(let repo, let totalBytes):
                            if sub.path.hasPrefix(modelsRootPath) {
                                let id = repo ?? defaultRepoId
                                let displayName = catalogModels.first(where: { $0.id == id })?.name
                                    ?? (id.split(separator: "/").last.map(String.init) ?? sub.lastPathComponent)
                                partialRaw[id] = (name: displayName, path: sub.path, totalBytes: totalBytes)
                            }
                        case .notModel:
                            break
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
        installedDraftPaths = drafts
        // Keep selectedModelId pointed at a real installed model so Active state & Start server always stay in sync
        if !serverState.isActive, !sorted.isEmpty, !sorted.contains(where: { $0.id == selectedModelId }) {
            selectedModelId = sorted[0].id
        }

        // Preserve known byte counts immediately for partial downloads to prevent UI flicker
        let prevBytes = Dictionary(uniqueKeysWithValues: partialDownloads.map { ($0.id, $0.downloadedBytes) })
        let initialPartials = partialRaw.map { id, info in
            PartialDownloadEntry(
                id: id,
                name: info.name,
                path: info.path,
                downloadedBytes: prevBytes[id] ?? 0,
                totalBytes: info.totalBytes
            )
        }.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        partialDownloads = initialPartials

        let snapshot = sorted
        let partialSnapshot = initialPartials
        Task.detached(priority: .utility) {
            var sizes: [String: String] = [:]
            for m in snapshot {
                let bytes = Self.pathSize(URL(fileURLWithPath: m.path))
                if bytes > 0 {
                    sizes[m.id] = Self.formatBytes(bytes)
                }
            }
            var measuredPartials: [PartialDownloadEntry] = []
            for p in partialSnapshot {
                let bytes = Self.downloadedDirBytes(URL(fileURLWithPath: p.path))
                measuredPartials.append(
                    PartialDownloadEntry(
                        id: p.id,
                        name: p.name,
                        path: p.path,
                        downloadedBytes: bytes,
                        totalBytes: p.totalBytes
                    )
                )
            }
            let finalSizes = sizes
            let finalPartials = measuredPartials
            await MainActor.run {
                self.modelSizes = finalSizes
                // Only update partial entries that still exist in partialDownloads
                let currentIds = Set(self.partialDownloads.map(\.id))
                let filtered = finalPartials.filter { currentIds.contains($0.id) }
                if filtered.count == self.partialDownloads.count {
                    self.partialDownloads = filtered
                }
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
            if case .complete = Self.inspectModelDirectory(url) {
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
                "latentmode/Qwen4-35B-A3B-Q4X-min-heretic-heavy": "34.4 GB",
                "latentmode/Qwen4-35B-A3B-oQ3e-mtp-coherent": "31.3 GB",
                "latentmode/Qwen4-35B-A3B-oQ3e-mtp-coherent-heretic": "31.3 GB",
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
                    if Self.isDraftRepo(id) { continue }
                    let name = id.split(separator: "/").last.map(String.init) ?? id
                    let downloads = (item["downloads"] as? NSNumber)?.intValue ?? 0
                    let sizeHint = fallbackSizes[id] ?? ""
                    parsed.append(
                        CatalogModelEntry(
                            id: id,
                            name: name,
                            description: Self.descriptionForModel(id),
                            sizeHint: sizeHint,
                            downloadSpec: id,
                            downloads: downloads
                        )
                    )
                }
                guard !parsed.isEmpty else { return }
                for curated in Self.curatedNonLatentCatalog where !parsed.contains(where: { $0.id == curated.id }) {
                    parsed.append(curated)
                }
                let priority: [String: Int] = [
                    "latentmode/Qwen4-35B-A3B-Q4X-min": 0,
                    "latentmode/Qwen4-35B-A3B-Q4X-min-heretic": 1,
                    "latentmode/Qwen4-35B-A3B-oQ3e-mtp-coherent": 2,
                    "latentmode/Qwen4-35B-A3B-oQ3e-mtp-coherent-heretic": 3,
                    "brainnxdomain/Hemmingway-1.5-Unlocked-Core": 4,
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

    nonisolated private static func downloadedDirBytes(_ url: URL) -> Int64 {
        let fm = FileManager.default
        guard fm.fileExists(atPath: url.path) else { return 0 }
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .fileSizeKey, .fileAllocatedSizeKey]
        guard let en = fm.enumerator(at: url, includingPropertiesForKeys: Array(keys)) else {
            return 0
        }
        let cachePrefix = url.appendingPathComponent(".cache", isDirectory: true).path
        var total: Int64 = 0
        for case let f as URL in en {
            let fn = f.lastPathComponent
            if fn.hasPrefix(".flint-") || fn == ".DS_Store" { continue }
            guard let vals = try? f.resourceValues(forKeys: keys), vals.isRegularFile == true else { continue }
            let sz = Int64(vals.fileSize ?? 0)
            if f.path.hasPrefix(cachePrefix) {
                if fn.hasSuffix(".incomplete") {
                    let alloc = Int64(vals.fileAllocatedSize ?? vals.fileSize ?? 0)
                    total += min(sz, alloc > 0 ? alloc : sz)
                }
            } else {
                total += sz
            }
        }
        return total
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

    private static func readGGUFHeader(atPath path: String) -> (arch: String, embeddingLength: Int, expertCount: Int)? {
        let fm = FileManager.default
        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: path, isDirectory: &isDir) else { return nil }
        let ggufURL: URL
        if isDir.boolValue {
            let dirURL = URL(fileURLWithPath: path, isDirectory: true)
            guard let entries = try? fm.contentsOfDirectory(
                at: dirURL,
                includingPropertiesForKeys: [.fileSizeKey],
                options: [.skipsHiddenFiles]
            ) else { return nil }
            // Pick the largest non-auxiliary .gguf (skip mmproj & imatrix files)
            let candidates = entries.filter { u in
                let name = u.lastPathComponent.lowercased()
                return u.pathExtension.lowercased() == "gguf"
                    && !name.contains("mmproj")
                    && !name.contains("imatrix")
            }.sorted { a, b in
                let sa = (try? a.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
                let sb = (try? b.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
                return sa > sb
            }
            guard let first = candidates.first else { return nil }
            ggufURL = first
        } else {
            let u = URL(fileURLWithPath: path)
            guard u.pathExtension.lowercased() == "gguf" else { return nil }
            ggufURL = u
        }

        guard let fh = try? FileHandle(forReadingFrom: ggufURL) else { return nil }
        defer { try? fh.close() }
        guard let data = try? fh.read(upToCount: 262_144), data.count >= 24 else { return nil }

        // Magic "GGUF"
        if data[0] != 0x47 || data[1] != 0x47 || data[2] != 0x55 || data[3] != 0x46 {
            return nil
        }

        var pos = 4
        func readU32() -> UInt32? {
            guard pos + 4 <= data.count else { return nil }
            var v: UInt32 = 0
            _ = withUnsafeMutableBytes(of: &v) { data.copyBytes(to: $0, from: pos..<(pos + 4)) }
            pos += 4
            return UInt32(littleEndian: v)
        }
        func readU64() -> UInt64? {
            guard pos + 8 <= data.count else { return nil }
            var v: UInt64 = 0
            _ = withUnsafeMutableBytes(of: &v) { data.copyBytes(to: $0, from: pos..<(pos + 8)) }
            pos += 8
            return UInt64(littleEndian: v)
        }
        func readStr() -> String? {
            guard let len64 = readU64(), len64 <= 65_536 else { return nil }
            let len = Int(len64)
            guard pos + len <= data.count else { return nil }
            let s = String(decoding: data[pos..<(pos + len)], as: UTF8.self)
            pos += len
            return s
        }
        func scalarSize(_ t: UInt32) -> Int? {
            switch t {
            case 0, 1, 7: return 1
            case 2, 3: return 2
            case 4, 5, 6: return 4
            case 10, 11, 12: return 8
            default: return nil
            }
        }
        func skipValue(_ t: UInt32) -> Bool {
            if let sz = scalarSize(t) {
                guard pos + sz <= data.count else { return false }
                pos += sz
                return true
            }
            if t == 8 {
                guard let len64 = readU64(), len64 <= UInt64(data.count - pos) else { return false }
                pos += Int(len64)
                return true
            }
            if t == 9 {
                guard let elemType = readU32(), let count = readU64(), count <= 2048 else { return false }
                if let sz = scalarSize(elemType) {
                    let total = Int(count) * sz
                    guard pos + total <= data.count else { return false }
                    pos += total
                    return true
                }
                for _ in 0..<Int(count) {
                    if !skipValue(elemType) { return false }
                }
                return true
            }
            return false
        }

        guard let _ = readU32(), let _ = readU64(), let kvCount = readU64() else { return nil }

        var arch: String = ""
        var embeddingLength = 0
        var expertCount = 0

        for _ in 0..<min(Int(kvCount), 256) {
            guard let key = readStr(), let vtype = readU32() else { break }
            if key == "general.architecture", vtype == 8 {
                if let s = readStr() { arch = s.lowercased() } else { break }
            } else if key.hasSuffix(".embedding_length") {
                if vtype == 4 || vtype == 5, let v = readU32() {
                    embeddingLength = Int(v)
                } else if vtype == 10 || vtype == 11, let v = readU64() {
                    embeddingLength = Int(v)
                } else if !skipValue(vtype) {
                    break
                }
            } else if key.hasSuffix(".expert_count") {
                if vtype == 4 || vtype == 5, let v = readU32() {
                    expertCount = Int(v)
                } else if vtype == 10 || vtype == 11, let v = readU64() {
                    expertCount = Int(v)
                } else if !skipValue(vtype) {
                    break
                }
            } else {
                if !skipValue(vtype) { break }
            }
        }

        guard !arch.isEmpty else { return nil }
        return (arch: arch, embeddingLength: embeddingLength, expertCount: expertCount)
    }

    /// Auto-select the matching DFlash2 drafter for a model's architecture family.
    func requiredDraft(for modelId: String) -> DraftSpec? {
        // 0. Dedicated distilled drafters for specific models take priority over generic family drafters
        let hint = (modelId + " " + (modelEntry(for: modelId)?.path ?? "")).lowercased()
        if hint.contains("hemmingway") || hint.contains("hemingway") {
            return DraftSpec(
                repo: "latentmode/Hemmingway-1.5-Unlocked-DFlash2",
                sizeHint: "3.9 GB",
                familyLabel: "Hemmingway-1.5"
            )
        }

        // 1. Inspect config.json or GGUF header metadata on disk when available (exact family detection)
        if let entry = modelEntry(for: modelId) {
            let cfgURL = URL(fileURLWithPath: entry.path).appendingPathComponent("config.json")
            if let data = try? Data(contentsOf: cfgURL),
               let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                let text = (obj["text_config"] as? [String: Any]) ?? obj
                let mt = ((text["model_type"] as? String) ?? (obj["model_type"] as? String) ?? "").lowercased()
                let hidden = (text["hidden_size"] as? NSNumber)?.intValue ?? 0
                if mt.contains("qwen4") {
                    if hidden >= 3072 {
                        return DraftSpec(repo: "incoai/Qwen3.8-Flash-Next-DFlash2", sizeHint: "1.0 GB", familyLabel: "Qwen3.8-Flash-Next")
                    }
                    return DraftSpec(repo: "incoai/Qwen4-35B-A3B-DFlash2", sizeHint: "790 MB", familyLabel: "Qwen4-35B-A3B")
                }
                if mt.contains("inkling2") {
                    return DraftSpec(repo: "incoai/Inkling-2-Mini-DFlash2", sizeHint: "1.0 GB", familyLabel: "Inkling-2-Mini")
                }
                if mt == "flint" {
                    return DraftSpec(repo: "incoai/Flint-DFlash2", sizeHint: "1.0 GB", familyLabel: "Flint")
                }
                if mt.contains("qwen3_5") || mt.contains("qwen3_6") || mt.contains("qwen3_8") {
                    let experts = (text["num_experts"] as? NSNumber)?.intValue
                        ?? (text["num_local_experts"] as? NSNumber)?.intValue ?? 0
                    if experts <= 0 {
                        return DraftSpec(repo: "incoai/Qwen3.8-27B-DFlash2", sizeHint: "3.9 GB", familyLabel: "Qwen3.8-27B")
                    }
                    if hidden >= 3072 {
                        return DraftSpec(repo: "incoai/Ornith-1.5-122B-DFlash2", sizeHint: "2.0 GB", familyLabel: "Qwen3.5-122B")
                    }
                    return DraftSpec(repo: "incoai/Qwen3.6-35B-A3B-DFlash2", sizeHint: "1.0 GB", familyLabel: "Qwen3.6-35B-A3B")
                }
            }

            if let gguf = Self.readGGUFHeader(atPath: entry.path) {
                switch gguf.arch {
                case "qwen35":
                    return DraftSpec(repo: "incoai/Qwen3.8-27B-DFlash2", sizeHint: "3.9 GB", familyLabel: "Qwen3.8-27B")
                case "qwen35moe":
                    if gguf.embeddingLength >= 3072 {
                        return DraftSpec(repo: "incoai/Ornith-1.5-122B-DFlash2", sizeHint: "2.0 GB", familyLabel: "Qwen3.5-122B")
                    }
                    return DraftSpec(repo: "incoai/Qwen3.6-35B-A3B-DFlash2", sizeHint: "1.0 GB", familyLabel: "Qwen3.6-35B-A3B")
                case "qwen4exp":
                    if gguf.embeddingLength >= 3072 {
                        return DraftSpec(repo: "incoai/Qwen3.8-Flash-Next-DFlash2", sizeHint: "1.0 GB", familyLabel: "Qwen3.8-Flash-Next")
                    }
                    return DraftSpec(repo: "incoai/Qwen4-35B-A3B-DFlash2", sizeHint: "790 MB", familyLabel: "Qwen4-35B-A3B")
                case "inkling2", "inkling2_loop":
                    return DraftSpec(repo: "incoai/Inkling-2-Mini-DFlash2", sizeHint: "1.0 GB", familyLabel: "Inkling-2-Mini")
                case "flint":
                    return DraftSpec(repo: "incoai/Flint-DFlash2", sizeHint: "1.0 GB", familyLabel: "Flint")
                default:
                    break
                }
            }
        }

        // 2. Fallback to repo/filename heuristics (covers GGUF models & pre-download UI state)
        if hint.contains("qwen4") {
            return DraftSpec(repo: "incoai/Qwen4-35B-A3B-DFlash2", sizeHint: "790 MB", familyLabel: "Qwen4-35B-A3B")
        }
        if hint.contains("qwen3.8-27b") || hint.contains("qwen3_8-27b") || hint.contains("qwen3.6-27b") {
            return DraftSpec(repo: "incoai/Qwen3.8-27B-DFlash2", sizeHint: "3.9 GB", familyLabel: "Qwen3.8-27B")
        }
        if hint.contains("qwen3.6-35b") {
            return DraftSpec(repo: "incoai/Qwen3.6-35B-A3B-DFlash2", sizeHint: "1.0 GB", familyLabel: "Qwen3.6-35B-A3B")
        }
        if hint.contains("flash-next") {
            return DraftSpec(repo: "incoai/Qwen3.8-Flash-Next-DFlash2", sizeHint: "1.0 GB", familyLabel: "Qwen3.8-Flash-Next")
        }
        if hint.contains("ornith") || hint.contains("122b") {
            return DraftSpec(repo: "incoai/Ornith-1.5-122B-DFlash2", sizeHint: "2.0 GB", familyLabel: "Qwen3.5-122B")
        }
        if hint.contains("inkling-2-mini") || hint.contains("inkling2-mini") {
            return DraftSpec(repo: "incoai/Inkling-2-Mini-DFlash2", sizeHint: "1.0 GB", familyLabel: "Inkling-2-Mini")
        }
        return nil
    }

    var activeDraftSpec: DraftSpec {
        requiredDraft(for: selectedModelId)
            ?? DraftSpec(repo: Self.defaultDraftRepo, sizeHint: "790 MB", familyLabel: "Qwen4-35B-A3B")
    }

    func localDraftPath(for draftRepo: String) -> URL? {
        installedDraftPaths[draftRepo]
    }

    var activeDraftLocalPath: URL? {
        guard let spec = requiredDraft(for: selectedModelId) else { return nil }
        return localDraftPath(for: spec.repo)
    }

    /// Every supported Splash/Flint model family loads offline with its matching DFlash2 drafter.
    private func missingDraft(for modelId: String) -> DraftSpec? {
        guard modelEntry(for: modelId) != nil,
              let spec = requiredDraft(for: modelId),
              localDraftPath(for: spec.repo) == nil else {
            return nil
        }
        return spec
    }

    /// Fetch the model's matching drafter, then start the server once it lands.
    private func downloadDraftThenStart(_ spec: DraftSpec) {
        if activeDownload?.repoId == spec.repo {
            pendingStartDraftRepo = spec.repo
            showToast("Server starts once \(spec.familyLabel) drafter finishes downloading")
        } else if activeDownload == nil {
            pendingStartDraftRepo = spec.repo
            downloadModel(spec.repo)
            showToast("Downloading \(spec.familyLabel) drafter (\(spec.sizeHint)) — server starts when it's done")
        } else {
            serverState = .error(
                "This model needs the speculative drafter (\(spec.repo)). "
                    + "Finish or pause the current download, then start again."
            )
        }
    }

    func startServer() {
        guard !serverState.isActive else { return }
        if let needed = missingDraft(for: selectedModelId) {
            downloadDraftThenStart(needed)
            return
        }
        logLines.removeAll()
        liveTps = 0
        sessionTps = 0
        prefillTps = 0
        isGenerating = false
        isPrefilling = false
        tpsHistory.removeAll()
        prevDecodeTokens = 0
        prevDecodeWallMs = 0
        prevPrefillRows = 0
        startupDetail = "Loading weights…"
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

        let matchedDraft = requiredDraft(for: selectedModelId)
        if let entry = modelEntry(for: selectedModelId) {
            args += ["--model-dir", entry.path, "--offline"]
            if let spec = matchedDraft, let dpath = localDraftPath(for: spec.repo) {
                args += ["--draft-model", dpath.path]
            }
        } else if let spec = matchedDraft {
            if let dpath = localDraftPath(for: spec.repo) {
                args += ["--draft-model", dpath.path]
            } else {
                args += ["--draft-model", spec.repo]
            }
        }
        if !visionEnabled {
            args += ["--language-only"]
        }
        if kvFormat == "nvfp4" && selectedModelId.localizedCaseInsensitiveContains("Qwen4") {
            args += ["--kv-format", "nvfp4"]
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
                        self.startupDetail = ""
                        self.serverState = .running
                    } else if case .starting = self.serverState {
                        if let range = line.range(of: "Warming up · ") {
                            self.startupDetail = String(line[range.lowerBound...]).trimmingCharacters(in: .whitespaces)
                        } else if line.contains("Setting up the Neural Engine") {
                            self.startupDetail = "Calibrating Neural Engine…"
                        } else if line.contains("Weights loaded") {
                            self.startupDetail = "Weights loaded — warming up…"
                        } else if line.contains("Loading ·") {
                            self.startupDetail = "Loading weights…"
                        }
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
                self.isPrefilling = false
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
        startupDetail = ""
        isGenerating = false
        isPrefilling = false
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
                    let scheduler = obj["scheduler"] as? [String: Any]
                    let decToks = (metrics?["decode_output_tokens"] as? NSNumber)?.doubleValue ?? 0
                    let decWall = (metrics?["decode_wall_ms"] as? NSNumber)?.doubleValue ?? 0
                    let avgTps = (metrics?["decode_tokens_per_second"] as? NSNumber)?.doubleValue ?? 0
                    let preTps = (metrics?["prefill_tokens_per_second"] as? NSNumber)?.doubleValue ?? 0
                    let schedPrefilling = (scheduler?["prefilling"] as? NSNumber)?.intValue ?? 0
                    let schedDecoding = (scheduler?["decoding"] as? NSNumber)?.intValue ?? 0
                    let prefillRows = (scheduler?["prefill_rows"] as? NSNumber)?.doubleValue ?? 0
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
                        let dPrefill = prefillRows - self.prevPrefillRows
                        self.prevDecodeTokens = decToks
                        self.prevDecodeWallMs = decWall
                        self.prevPrefillRows = prefillRows

                        if dTok > 0 && dMs > 0 {
                            let inst = (dTok * 1000.0) / dMs
                            self.isGenerating = true
                            self.isPrefilling = false
                            self.liveTps = inst
                            self.tpsHistory.append(inst)
                            if self.tpsHistory.count > 24 {
                                self.tpsHistory.removeFirst(self.tpsHistory.count - 24)
                            }
                        } else if schedPrefilling > 0 || dPrefill > 0 {
                            self.isPrefilling = true
                            self.isGenerating = false
                        } else {
                            self.isPrefilling = false
                            self.isGenerating = schedDecoding > 0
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

    // MARK: - Fast Model Downloads (Hugging Face CLI / hf_xet)

    func downloadModel(_ rawInput: String) {
        guard let parsed = Self.parseHuggingFaceInput(rawInput) else {
            downloadError = "Enter a Hugging Face URL or owner/repo"
            return
        }
        guard activeDownload == nil else { return }
        // If caller passed a curated catalog ID without a ':file' selector, use its curated downloadSpec
        let repoId = Self.repoIdFromSpec(parsed)
        let downloadSpec: String
        if parsed.contains(":") {
            downloadSpec = parsed
        } else if let cat = catalogModels.first(where: { $0.id == repoId }) {
            downloadSpec = cat.downloadSpec
        } else {
            downloadSpec = parsed
        }

        downloadError = nil
        pausingDownload = false
        discardingRepoId = nil

        if let existing = partialDownloads.first(where: { $0.id == repoId }) {
            let pct = existing.totalBytes > 0
                ? min(99.9, (100.0 * Double(existing.downloadedBytes) / Double(existing.totalBytes)))
                : 0.0
            activeDownload = DownloadProgress(
                repoId: repoId,
                downloadedBytes: existing.downloadedBytes,
                totalBytes: existing.totalBytes,
                speedBps: 0,
                pct: pct,
                phase: "Resuming…"
            )
        } else {
            activeDownload = DownloadProgress(repoId: repoId)
        }

        let proc = Process()
        proc.executableURL = pythonExecutable
        proc.arguments = [
            "-u", runtimeRoot.appendingPathComponent("flint/download.py").path,
            downloadSpec, "--json", "--workers", "8",
        ]
        proc.currentDirectoryURL = runtimeRoot
        var env = ProcessInfo.processInfo.environment
        // No HF_XET_HIGH_PERFORMANCE: its ~100 parallel range requests split the
        // bandwidth so thin that no file reaches disk for many minutes.
        env.removeValue(forKey: "HF_XET_HIGH_PERFORMANCE")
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

        let expectedRepo = repoId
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
                let completedRepo = self.activeDownload?.repoId ?? expectedRepo
                let wasPause = self.pausingDownload
                let wasDiscard = (self.discardingRepoId == completedRepo)
                self.pausingDownload = false
                self.discardingRepoId = nil
                self.activeDownload = nil

                let isDraft = Self.isDraftRepo(completedRepo)
                let startAfterDraft = (self.pendingStartDraftRepo == completedRepo)
                if startAfterDraft {
                    self.pendingStartDraftRepo = nil
                }

                if wasDiscard {
                    self.removePartialDirectory(for: completedRepo)
                    self.refreshLocalModels()
                    self.showToast("Download cancelled")
                    return
                }

                self.refreshLocalModels()

                if wasPause {
                    self.showToast("Download paused — resume anytime")
                } else if p.terminationStatus == 0 {
                    let shortName = self.catalogModels.first(where: { $0.id == completedRepo })?.name
                        ?? (completedRepo.split(separator: "/").last.map(String.init) ?? completedRepo)
                    if !isDraft {
                        self.selectedModelId = completedRepo
                        if let needed = self.missingDraft(for: completedRepo) {
                            // The model needs its family's DFlash2 drafter: fetch it automatically.
                            self.downloadModel(needed.repo)
                            self.showToast("Downloaded \(shortName) — now fetching \(needed.familyLabel) drafter (\(needed.sizeHint))")
                        } else {
                            self.showToast("Downloaded \(shortName) — ready to start")
                        }
                    } else if startAfterDraft {
                        self.showToast("Downloaded \(shortName) — starting server")
                        self.startServer()
                    } else {
                        self.showToast("Downloaded \(shortName)")
                    }
                } else if p.terminationStatus != 130 && p.terminationReason != .uncaughtSignal {
                    if self.downloadError == nil {
                        self.downloadError = errText ?? "Download interrupted — click Resume to continue"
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

    func pauseDownload() {
        guard activeDownload != nil || downloadProcess != nil else { return }
        pausingDownload = true
        discardingRepoId = nil
        if let proc = downloadProcess, proc.isRunning {
            proc.terminate()
        } else {
            activeDownload = nil
            refreshLocalModels()
            showToast("Download paused")
        }
    }

    func cancelDownload() {
        guard let repo = activeDownload?.repoId else {
            downloadProcess?.terminate()
            downloadProcess = nil
            activeDownload = nil
            return
        }
        pausingDownload = false
        discardingRepoId = repo
        if let proc = downloadProcess, proc.isRunning {
            proc.terminate()
        } else {
            activeDownload = nil
            removePartialDirectory(for: repo)
            refreshLocalModels()
            showToast("Download cancelled")
        }
    }

    func resumeDownload(_ repoId: String) {
        downloadModel(repoId)
    }

    func discardPartialDownload(_ repoId: String) {
        if activeDownload?.repoId == repoId {
            cancelDownload()
            return
        }
        if let entry = partialDownloads.first(where: { $0.id == repoId }) {
            let url = URL(fileURLWithPath: entry.path)
            if url.path.hasPrefix(modelsRoot.path) {
                try? FileManager.default.removeItem(at: url)
                cleanEmptyParentOrgDir(of: url)
            }
        } else {
            removePartialDirectory(for: repoId)
        }
        refreshLocalModels()
        showToast("Removed partial download")
    }

    private func removePartialDirectory(for repoId: String) {
        let parts = repoId.split(separator: "/").map(String.init)
        guard parts.count == 2 else { return }
        let target = modelsRoot
            .appendingPathComponent(parts[0], isDirectory: true)
            .appendingPathComponent(parts[1], isDirectory: true)
        if target.path.hasPrefix(modelsRoot.path) && FileManager.default.fileExists(atPath: target.path) {
            try? FileManager.default.removeItem(at: target)
            cleanEmptyParentOrgDir(of: target)
        }
    }

    private func cleanEmptyParentOrgDir(of modelDir: URL) {
        let parent = modelDir.deletingLastPathComponent()
        guard parent.path != modelsRoot.path, parent.path.hasPrefix(modelsRoot.path) else { return }
        let remaining = (try? FileManager.default.contentsOfDirectory(atPath: parent.path)) ?? []
        if remaining.filter({ !$0.hasPrefix(".") }).isEmpty {
            try? FileManager.default.removeItem(at: parent)
        }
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
            dl.retrying = false
            dl.statusDetail = ""
            activeDownload = dl
        case "start":
            dl.phase = "Downloading"
            dl.retrying = false
            dl.statusDetail = ""
            if let cur = (obj["downloaded_bytes"] as? NSNumber)?.int64Value {
                dl.downloadedBytes = cur
            }
            dl.totalBytes = (obj["total_bytes"] as? NSNumber)?.int64Value ?? dl.totalBytes
            if let pct = (obj["pct"] as? NSNumber)?.doubleValue {
                dl.pct = pct
            }
            activeDownload = dl
        case "progress":
            dl.phase = "Downloading"
            dl.retrying = false
            dl.statusDetail = ""
            dl.downloadedBytes = (obj["downloaded_bytes"] as? NSNumber)?.int64Value ?? 0
            dl.totalBytes = (obj["total_bytes"] as? NSNumber)?.int64Value ?? dl.totalBytes
            dl.speedBps = (obj["speed_bps"] as? NSNumber)?.int64Value ?? 0
            dl.pct = (obj["pct"] as? NSNumber)?.doubleValue ?? 0.0
            activeDownload = dl
        case "retrying":
            dl.phase = "Retrying…"
            dl.retrying = true
            dl.speedBps = 0
            if let cur = (obj["downloaded_bytes"] as? NSNumber)?.int64Value {
                dl.downloadedBytes = cur
            }
            if let tot = (obj["total_bytes"] as? NSNumber)?.int64Value, tot > 0 {
                dl.totalBytes = tot
            }
            if let pct = (obj["pct"] as? NSNumber)?.doubleValue {
                dl.pct = pct
            }
            dl.statusDetail = (obj["message"] as? String) ?? "Connection interrupted — retrying…"
            activeDownload = dl
        case "done":
            dl.retrying = false
            dl.statusDetail = ""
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

    // MARK: - OTA App Updates

    private func schedulePeriodicUpdateChecks() {
        updateCheckTimerTask?.cancel()
        updateCheckTimerTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(3))
            while !Task.isCancelled {
                self?.checkForUpdates(userInitiated: false)
                try? await Task.sleep(for: .seconds(6 * 60 * 60))
            }
        }
    }

    func checkForUpdates(userInitiated: Bool) {
        guard updateState.phase != .checking,
              updateState.phase != .downloading,
              updateState.phase != .installing else { return }
        if userInitiated {
            updateState.phase = .checking
            updateState.errorMessage = nil
        }
        let current = updateState.currentVersion
        Task { [weak self] in
            do {
                let info = try await FlintUpdater.fetchLatestRelease()
                await MainActor.run { [weak self] in
                    guard let self else { return }
                    if FlintUpdater.isVersion(info.version, newerThan: current) {
                        self.updateState.latestVersion = info.version
                        self.updateState.releaseNotes = info.notes
                        self.updateState.releaseURL = info.htmlURL
                        self.updateState.downloadURL = info.dmgURL
                        self.updateState.expectedSha256 = info.sha256
                        self.updateState.assetSizeBytes = info.dmgSize
                        self.updateState.phase = .available
                        self.updateState.errorMessage = nil
                        if userInitiated {
                            self.showToast("Flint v\(info.version) is available")
                        }
                    } else {
                        self.updateState.latestVersion = info.version
                        self.updateState.releaseURL = info.htmlURL
                        self.updateState.phase = .upToDate
                        self.updateState.errorMessage = nil
                        if userInitiated {
                            self.showToast("Flint v\(current) is up to date")
                        }
                    }
                }
            } catch {
                await MainActor.run { [weak self] in
                    guard let self else { return }
                    if userInitiated {
                        self.updateState.phase = .error
                        self.updateState.errorMessage = error.localizedDescription
                        self.showToast("Update check failed")
                    }
                }
            }
        }
    }

    func installUpdate() {
        guard updateState.phase == .available || updateState.phase == .error,
              let urlStr = updateState.downloadURL,
              let url = URL(string: urlStr),
              let latest = updateState.latestVersion else { return }

        let expectedSha = updateState.expectedSha256
        let expectedSize = updateState.assetSizeBytes
        updateState.phase = .downloading
        updateState.downloadPct = 0
        updateState.downloadedBytes = 0
        updateState.totalBytes = expectedSize
        updateState.errorMessage = nil

        let cacheDir = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Caches/dev.latentmode.flint/updates", isDirectory: true)
        let dmgDest = cacheDir.appendingPathComponent("Flint-\(latest)-arm64.dmg")

        Task { [weak self] in
            do {
                let delegate = UpdateDownloadDelegate(destinationURL: dmgDest) { [weak self] written, total in
                    let denom = total > 0 ? total : expectedSize
                    let pct = denom > 0 ? min(99.5, (100.0 * Double(written)) / Double(denom)) : 0.0
                    Task { @MainActor [weak self] in
                        guard let self, self.updateState.phase == .downloading else { return }
                        self.updateState.downloadedBytes = written
                        self.updateState.totalBytes = denom
                        self.updateState.downloadPct = pct
                    }
                }
                let downloadedDMG = try await delegate.download(from: url)

                await MainActor.run { [weak self] in
                    guard let self else { return }
                    self.updateState.downloadPct = 100.0
                    self.updateState.phase = .installing
                }

                let staged = try await Task.detached(priority: .userInitiated) {
                    try FlintUpdater.stageUpdate(from: downloadedDMG, expectedSha256: expectedSha)
                }.value

                await MainActor.run { [weak self] in
                    guard let self else { return }
                    if let staged {
                        self.stopServer()
                        self.pauseDownload()
                        do {
                            try FlintUpdater.launchSwapAndRelaunch(
                                appTarget: staged.appTarget,
                                stagedNew: staged.stagedNew,
                                dmgURL: downloadedDMG
                            )
                            NSApplication.shared.terminate(nil)
                        } catch {
                            self.updateState.phase = .error
                            self.updateState.errorMessage = error.localizedDescription
                        }
                    } else {
                        // Not running from a writable .app bundle: open verified DMG in Finder
                        self.updateState.phase = .available
                        NSWorkspace.shared.open(downloadedDMG)
                        self.showToast("Opened Flint v\(latest) DMG — drag to Applications")
                    }
                }
            } catch {
                await MainActor.run { [weak self] in
                    guard let self else { return }
                    self.updateState.phase = .error
                    self.updateState.errorMessage = error.localizedDescription
                    self.showToast("Update failed")
                }
            }
        }
    }

    func openReleaseNotes() {
        if let raw = updateState.releaseURL, let url = URL(string: raw) {
            NSWorkspace.shared.open(url)
        } else if let url = URL(string: "https://github.com/\(FlintUpdater.repoSlug)/releases") {
            NSWorkspace.shared.open(url)
        }
    }
}
