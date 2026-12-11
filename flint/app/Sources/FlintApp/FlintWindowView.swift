import AppKit
import SwiftUI
import WebKit

/// Full macOS management window powered by HeroUI v3 inside a native WKWebView.
struct FlintWindowView: View {
    @Bindable var ctrl: FlintController
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        FlintWebView(ctrl: ctrl, snapshot: BridgeSnapshot.from(ctrl))
            .ignoresSafeArea(.all, edges: .top)
            .frame(minWidth: 740, minHeight: 480)
            .background(FlintTheme.canvas(scheme))
            .preferredColorScheme(ctrl.appearance.colorScheme)
            .onAppear {
                ctrl.refreshLocalModels()
                ctrl.refreshIntegrations()
            }
    }
}

// MARK: - Typed JSON Snapshot pushed to HeroUI React UI

private struct BridgeModelEntry: Encodable, Equatable {
    let id: String
    let name: String
    let path: String
    let size: String
    let imported: Bool
    let canDeleteFiles: Bool
}

private struct BridgeCatalogModel: Encodable, Equatable {
    let id: String
    let name: String
    let description: String
    let sizeHint: String
    let downloadSpec: String
    let downloads: Int
}

private struct BridgeDownloadState: Encodable, Equatable {
    let repoId: String
    let downloadedBytes: Int64
    let totalBytes: Int64
    let speedBps: Int64
    let pct: Double
    let phase: String
    let retrying: Bool
    let statusDetail: String
}

private struct BridgePartialDownload: Encodable, Equatable {
    let id: String
    let name: String
    let path: String
    let downloadedBytes: Int64
    let totalBytes: Int64
}

private struct BridgeIntegrationState: Encodable, Equatable {
    let installed: Bool
    let configured: Bool
}

private struct BridgeUpdateState: Encodable, Equatable {
    let currentVersion: String
    let latestVersion: String?
    let releaseURL: String?
    let assetSizeBytes: Int64
    let phase: String
    let downloadPct: Double
    let downloadedBytes: Int64
    let totalBytes: Int64
    let errorMessage: String?
}

private struct BridgeSnapshot: Encodable, Equatable {
    let featuredModelId: String
    let featuredModelName: String
    let featuredModelDescription: String
    let featuredModelSizeHint: String
    let defaultDraftRepo: String
    let activeDraftSizeHint: String
    let activeDraftFamily: String
    let physicalMemoryGB: Int

    let serverStatus: String
    let serverError: String?
    let startupDetail: String
    let selectedModelId: String
    let selectedModelName: String

    let appearance: String
    let visionEnabled: Bool
    let speculativeEnabled: Bool
    let kvFormat: String
    let port: Int
    let maxMemory: String
    let apiKey: String
    let baseURL: String
    let modelsRoot: String
    let extraModelsDir: String

    let liveTps: Double
    let sessionTps: Double
    let prefillTps: Double
    let isGenerating: Bool
    let isPrefilling: Bool
    let tpsHistory: [Double]
    let totalOutputTokens: Int

    let installedModels: [BridgeModelEntry]
    let catalogModels: [BridgeCatalogModel]
    let partialDownloads: [BridgePartialDownload]
    let isLoadingCatalog: Bool
    let draftInstalled: Bool
    let activeDownload: BridgeDownloadState?
    let downloadError: String?

    let opencode: BridgeIntegrationState
    let pi: BridgeIntegrationState
    let t3code: BridgeIntegrationState
    let cliInstalled: Bool
    let update: BridgeUpdateState
    let toastMessage: String?
    let logLines: [String]

    @MainActor
    static func from(_ ctrl: FlintController) -> BridgeSnapshot {
        let status: String
        let err: String?
        switch ctrl.serverState {
        case .stopped:
            status = "stopped"
            err = nil
        case .starting:
            status = "starting"
            err = nil
        case .running:
            status = "running"
            err = nil
        case .error(let msg):
            status = "error"
            err = msg
        }

        let modelsRootPath = ctrl.modelsRoot.path
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let prettyRoot = modelsRootPath.hasPrefix(home)
            ? "~" + modelsRootPath.dropFirst(home.count)
            : modelsRootPath

        let models = ctrl.installedModels.map { m in
            BridgeModelEntry(
                id: m.id,
                name: m.name,
                path: m.path,
                size: ctrl.modelSizes[m.id] ?? "",
                imported: m.imported,
                canDeleteFiles: m.path.hasPrefix(modelsRootPath)
            )
        }

        let catalog = ctrl.catalogModels.map { c in
            BridgeCatalogModel(
                id: c.id,
                name: c.name,
                description: c.description,
                sizeHint: c.sizeHint,
                downloadSpec: c.downloadSpec,
                downloads: c.downloads
            )
        }

        let partials = ctrl.partialDownloads.map { p in
            BridgePartialDownload(
                id: p.id,
                name: p.name,
                path: p.path,
                downloadedBytes: p.downloadedBytes,
                totalBytes: p.totalBytes
            )
        }

        let dl = ctrl.activeDownload.map { d in
            BridgeDownloadState(
                repoId: d.repoId,
                downloadedBytes: d.downloadedBytes,
                totalBytes: d.totalBytes,
                speedBps: d.speedBps,
                pct: d.pct,
                phase: d.phase,
                retrying: d.retrying,
                statusDetail: d.statusDetail
            )
        }

        let activeDraft = ctrl.activeDraftSpec
        return BridgeSnapshot(
            featuredModelId: FlintController.featuredModelId,
            featuredModelName: FlintController.featuredModelName,
            featuredModelDescription: FlintController.featuredModelDescription,
            featuredModelSizeHint: FlintController.featuredModelSizeHint,
            defaultDraftRepo: activeDraft.repo,
            activeDraftSizeHint: activeDraft.sizeHint,
            activeDraftFamily: activeDraft.familyLabel,
            physicalMemoryGB: Int(ProcessInfo.processInfo.physicalMemory / (1024 * 1024 * 1024)),
            serverStatus: status,
            serverError: err,
            startupDetail: ctrl.startupDetail,
            selectedModelId: ctrl.selectedModelId,
            selectedModelName: ctrl.selectedModelDisplayName,
            appearance: ctrl.appearance.rawValue.lowercased(),
            visionEnabled: ctrl.visionEnabled,
            speculativeEnabled: ctrl.speculativeEnabled,
            kvFormat: ctrl.kvFormat,
            port: ctrl.port,
            maxMemory: ctrl.maxMemory,
            apiKey: ctrl.apiKey,
            baseURL: ctrl.baseURLString,
            modelsRoot: prettyRoot,
            extraModelsDir: ctrl.extraModelsDir,
            liveTps: ctrl.liveTps,
            sessionTps: ctrl.sessionTps,
            prefillTps: ctrl.prefillTps,
            isGenerating: ctrl.isGenerating,
            isPrefilling: ctrl.isPrefilling,
            tpsHistory: ctrl.tpsHistory,
            totalOutputTokens: ctrl.totalOutputTokens,
            installedModels: models,
            catalogModels: catalog,
            partialDownloads: partials,
            isLoadingCatalog: ctrl.isLoadingCatalog,
            draftInstalled: ctrl.activeDraftLocalPath != nil,
            activeDownload: dl,
            downloadError: ctrl.downloadError,
            opencode: BridgeIntegrationState(
                installed: ctrl.opencode.installed,
                configured: ctrl.opencode.configured
            ),
            pi: BridgeIntegrationState(
                installed: ctrl.pi.installed,
                configured: ctrl.pi.configured
            ),
            t3code: BridgeIntegrationState(
                installed: ctrl.t3code.installed,
                configured: ctrl.t3code.configured
            ),
            cliInstalled: ctrl.cliInstalled,
            update: BridgeUpdateState(
                currentVersion: ctrl.updateState.currentVersion,
                latestVersion: ctrl.updateState.latestVersion,
                releaseURL: ctrl.updateState.releaseURL,
                assetSizeBytes: ctrl.updateState.assetSizeBytes,
                phase: ctrl.updateState.phase.rawValue,
                downloadPct: ctrl.updateState.downloadPct,
                downloadedBytes: ctrl.updateState.downloadedBytes,
                totalBytes: ctrl.updateState.totalBytes,
                errorMessage: ctrl.updateState.errorMessage
            ),
            toastMessage: ctrl.toastMessage,
            logLines: ctrl.logLines
        )
    }
}

// MARK: - Custom URL Scheme Handler (flint://app/* -> bundled static HeroUI dist)

private final class FlintSchemeHandler: NSObject, WKURLSchemeHandler {
    private let rootDir: URL

    init(rootDir: URL) {
        self.rootDir = rootDir.standardizedFileURL
    }

    func webView(_ webView: WKWebView, start urlSchemeTask: any WKURLSchemeTask) {
        guard let url = urlSchemeTask.request.url else {
            urlSchemeTask.didFailWithError(URLError(.badURL))
            return
        }

        var rel = url.path
        if rel.isEmpty || rel == "/" {
            rel = "/index.html"
        }
        while rel.hasPrefix("/") {
            rel.removeFirst()
        }

        let candidate = rootDir.appendingPathComponent(rel).standardizedFileURL
        guard candidate.path.hasPrefix(rootDir.path),
              let data = try? Data(contentsOf: candidate) else {
            let notFound = HTTPURLResponse(
                url: url,
                statusCode: 404,
                httpVersion: "HTTP/1.1",
                headerFields: ["Content-Type": "text/plain"]
            )!
            urlSchemeTask.didReceive(notFound)
            urlSchemeTask.didReceive(Data("Not found".utf8))
            urlSchemeTask.didFinish()
            return
        }

        let mime = Self.mimeType(for: candidate.pathExtension.lowercased())
        let response = HTTPURLResponse(
            url: url,
            statusCode: 200,
            httpVersion: "HTTP/1.1",
            headerFields: [
                "Content-Type": mime,
                "Content-Length": "\(data.count)",
                "Cache-Control": "no-cache",
            ]
        )!
        urlSchemeTask.didReceive(response)
        urlSchemeTask.didReceive(data)
        urlSchemeTask.didFinish()
    }

    func webView(_ webView: WKWebView, stop urlSchemeTask: any WKURLSchemeTask) {}

    private static func mimeType(for ext: String) -> String {
        switch ext {
        case "html", "htm": return "text/html; charset=utf-8"
        case "js", "mjs": return "application/javascript; charset=utf-8"
        case "css": return "text/css; charset=utf-8"
        case "svg": return "image/svg+xml"
        case "png": return "image/png"
        case "jpg", "jpeg": return "image/jpeg"
        case "woff2": return "font/woff2"
        case "woff": return "font/woff"
        case "json": return "application/json; charset=utf-8"
        default: return "application/octet-stream"
        }
    }
}

// MARK: - NSViewRepresentable WKWebView Bridge

private final class FlintNativeWebView: WKWebView {
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if flags == .command, let key = event.charactersIgnoringModifiers?.lowercased() {
            switch key {
            case "v":
                return NSApp.sendAction(#selector(NSText.paste(_:)), to: nil, from: self)
            case "c":
                return NSApp.sendAction(#selector(NSText.copy(_:)), to: nil, from: self)
            case "x":
                return NSApp.sendAction(#selector(NSText.cut(_:)), to: nil, from: self)
            case "a":
                return NSApp.sendAction(#selector(NSText.selectAll(_:)), to: nil, from: self)
            case "z":
                return NSApp.sendAction(Selector(("undo:")), to: nil, from: self)
            default:
                break
            }
        } else if flags == [.command, .shift],
                  event.charactersIgnoringModifiers?.lowercased() == "z" {
            return NSApp.sendAction(Selector(("redo:")), to: nil, from: self)
        }
        return super.performKeyEquivalent(with: event)
    }

    override func willOpenMenu(_ menu: NSMenu, with event: NSEvent) {
        // Strip browser-only menu items (Reload, Back, Forward) for a crisp native desktop feel.
        let blocked: Set<String> = [
            "WKMenuItemIdentifierReload",
            "WKMenuItemIdentifierGoBack",
            "WKMenuItemIdentifierGoForward",
            "WKMenuItemIdentifierOpenLinkInNewWindow",
            "WKMenuItemIdentifierDownloadLinkedFile",
        ]
        menu.items.removeAll { item in
            if let id = item.identifier?.rawValue, blocked.contains(id) {
                return true
            }
            return false
        }
        super.willOpenMenu(menu, with: event)
    }
}

private struct FlintWebView: NSViewRepresentable {
    let ctrl: FlintController
    let snapshot: BridgeSnapshot

    func makeCoordinator() -> Coordinator {
        Coordinator(ctrl: ctrl)
    }

    func makeNSView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.userContentController.add(context.coordinator, name: "flint")
        config.preferences.setValue(true, forKey: "developerExtrasEnabled")

        if let webuiRoot = ctrl.webuiRoot {
            config.setURLSchemeHandler(FlintSchemeHandler(rootDir: webuiRoot), forURLScheme: "flint")
        }

        let webView = FlintNativeWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = context.coordinator
        webView.setValue(false, forKey: "drawsBackground")
        webView.allowsBackForwardNavigationGestures = false
        context.coordinator.webView = webView
        context.coordinator.latestSnapshot = snapshot

        if ctrl.webuiRoot != nil, let url = URL(string: "flint://app/index.html") {
            webView.load(URLRequest(url: url))
        } else {
            webView.loadHTMLString(
                "<html><body style='background:#0b0b0d;color:#a1a1aa;font-family:-apple-system;padding:32px'>Flint UI bundle missing. Rebuild with build_dmg.sh.</body></html>",
                baseURL: nil
            )
        }

        return webView
    }

    func updateNSView(_ webView: WKWebView, context: Context) {
        context.coordinator.ctrl = ctrl
        context.coordinator.latestSnapshot = snapshot
        context.coordinator.pushSnapshotIfNeeded()

        if let window = webView.window {
            if !window.styleMask.contains(.fullSizeContentView) {
                window.styleMask.insert(.fullSizeContentView)
            }
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            window.titlebarSeparatorStyle = .none
            window.toolbar = nil
            window.isMovableByWindowBackground = false
        }
    }

    @MainActor
    final class Coordinator: NSObject, WKScriptMessageHandler, WKNavigationDelegate {
        var ctrl: FlintController
        weak var webView: WKWebView?
        var latestSnapshot: BridgeSnapshot?
        private var lastPushedJSON: String?
        private var isReady = false

        init(ctrl: FlintController) {
            self.ctrl = ctrl
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            isReady = true
            lastPushedJSON = nil
            pushSnapshotIfNeeded()
        }

        func pushSnapshotIfNeeded() {
            guard isReady, let webView, let snap = latestSnapshot else { return }
            let encoder = JSONEncoder()
            guard let data = try? encoder.encode(snap),
                  let json = String(data: data, encoding: .utf8) else { return }
            if json == lastPushedJSON { return }
            lastPushedJSON = json
            let js = "window.__FLINT_STATE__ && window.__FLINT_STATE__(\(json));"
            webView.evaluateJavaScript(js, completionHandler: nil)
        }

        func userContentController(
            _ userContentController: WKUserContentController,
            didReceive message: WKScriptMessage
        ) {
            guard message.name == "flint",
                  let body = message.body as? [String: Any],
                  let type = body["type"] as? String else {
                return
            }

            switch type {
            case "ready":
                isReady = true
                lastPushedJSON = nil
                pushSnapshotIfNeeded()

            case "startWindowDrag":
                if let window = webView?.window, let event = NSApp.currentEvent {
                    window.performDrag(with: event)
                }

            case "toggleServer":
                ctrl.toggleServer()

            case "selectModel":
                if let id = body["id"] as? String {
                    ctrl.selectModel(id)
                }

            case "downloadModel":
                if let input = body["input"] as? String {
                    ctrl.downloadModel(input)
                }

            case "pauseDownload":
                ctrl.pauseDownload()

            case "resumeDownload":
                if let id = body["id"] as? String {
                    ctrl.resumeDownload(id)
                }

            case "discardDownload":
                if let id = body["id"] as? String {
                    ctrl.discardPartialDownload(id)
                }

            case "cancelDownload":
                ctrl.cancelDownload()

            case "clearDownloadError":
                ctrl.downloadError = nil

            case "importLocal":
                ctrl.importLocalModel()

            case "removeModel":
                if let id = body["id"] as? String,
                   let entry = ctrl.modelEntry(for: id) {
                    let deleteFiles = body["deleteFiles"] as? Bool ?? false
                    ctrl.removeModel(entry, deleteFiles: deleteFiles)
                }

            case "revealInFinder":
                if let path = body["path"] as? String {
                    ctrl.revealInFinder(path)
                }

            case "openModelsFolder":
                ctrl.openModelsFolder()

            case "clearExtraModelsDir":
                ctrl.extraModelsDir = ""
                ctrl.showToast("Unlinked folder")

            case "refresh":
                ctrl.refreshLocalModels()
                ctrl.refreshCatalog()
                ctrl.refreshIntegrations()

            case "refreshCatalog":
                ctrl.refreshCatalog()

            case "configureIntegration":
                if let target = body["target"] as? String {
                    ctrl.configureIntegration(target)
                }

            case "launchClient":
                if let client = body["client"] as? String {
                    ctrl.launchClientInTerminal(client)
                }

            case "installCLI":
                ctrl.installCLI()

            case "copyText":
                if let text = body["text"] as? String {
                    ctrl.copyText(text, label: body["label"] as? String)
                }

            case "clearLogs":
                ctrl.clearLogs()

            case "setAppearance":
                if let raw = body["value"] as? String {
                    switch raw.lowercased() {
                    case "dark": ctrl.appearance = .dark
                    case "light": ctrl.appearance = .light
                    default: ctrl.appearance = .system
                    }
                }

            case "setVision":
                if let v = body["value"] as? Bool {
                    ctrl.visionEnabled = v
                }

            case "setSpeculative":
                if let v = body["value"] as? Bool {
                    ctrl.speculativeEnabled = v
                }

            case "setKvFormat":
                if let raw = body["value"] as? String, raw == "int8" || raw == "nvfp4" {
                    ctrl.kvFormat = raw
                }

            case "setPort":
                if let v = (body["value"] as? NSNumber)?.intValue, v >= 1024, v <= 65535 {
                    ctrl.port = v
                }

            case "setMaxMemory":
                if let v = body["value"] as? String, !v.isEmpty {
                    ctrl.maxMemory = v
                }

            case "setApiKey":
                if let v = body["value"] as? String, !v.isEmpty {
                    ctrl.apiKey = v
                }

            case "checkForUpdates":
                ctrl.checkForUpdates(userInitiated: true)

            case "installUpdate":
                ctrl.installUpdate()

            case "openReleaseNotes":
                ctrl.openReleaseNotes()

            default:
                break
            }

            // Push updated state immediately so toggles and tabs feel zero-latency
            latestSnapshot = BridgeSnapshot.from(ctrl)
            pushSnapshotIfNeeded()
        }
    }
}
