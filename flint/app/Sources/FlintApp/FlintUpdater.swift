import AppKit
import CryptoKit
import Foundation

enum UpdatePhase: String, Encodable, Equatable {
    case idle
    case checking
    case upToDate
    case available
    case downloading
    case installing
    case error
}

struct UpdateState: Equatable, Encodable {
    var currentVersion: String
    var latestVersion: String? = nil
    var releaseNotes: String = ""
    var releaseURL: String? = nil
    var downloadURL: String? = nil
    var expectedSha256: String? = nil
    var assetSizeBytes: Int64 = 0
    var phase: UpdatePhase = .idle
    var downloadPct: Double = 0.0
    var downloadedBytes: Int64 = 0
    var totalBytes: Int64 = 0
    var errorMessage: String? = nil

    var hasAvailableUpdate: Bool {
        phase == .available || phase == .downloading || phase == .installing
    }
}

/// Self-contained GitHub Releases OTA updater: checks latest release, downloads
/// signed & notarized DMG with live progress, verifies SHA-256 + Apple Developer ID
/// code signature, stages with `ditto`, and performs an atomic swap + relaunch.
enum FlintUpdater {
    static let repoSlug = "latentmode/flint"
    static let expectedTeamID = "XVXDN6C6W5"
    static let latestReleaseEndpoint = "https://api.github.com/repos/\(repoSlug)/releases/latest"

    static func resolveCurrentVersion(runtimeRoot: URL) -> String {
        if let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String,
           !v.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return v.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        let releaseJSON = runtimeRoot.appendingPathComponent("release.json")
        if let data = try? Data(contentsOf: releaseJSON),
           let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let v = obj["version"] as? String, !v.isEmpty {
            return v
        }
        return "0.0.0"
    }

    /// Semver comparison (`"0.6.5"` > `"0.6.4"`, `"v0.10.0"` > `"0.9.9"`, `"0.6.5"` > `"0.6.5-dev"`).
    static func isVersion(_ candidate: String, newerThan current: String) -> Bool {
        func parse(_ raw: String) -> (nums: [Int], hasPrerelease: Bool) {
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
                .trimmingCharacters(in: CharacterSet(charactersIn: "vV"))
            let parts = trimmed.split(separator: "-", maxSplits: 1)
            let core = String(parts.first ?? "")
            let nums = core.split(separator: ".").map { Int($0) ?? 0 }
            return (nums, parts.count > 1)
        }
        let a = parse(candidate)
        let b = parse(current)
        let count = max(a.nums.count, b.nums.count)
        for i in 0..<count {
            let av = i < a.nums.count ? a.nums[i] : 0
            let bv = i < b.nums.count ? b.nums[i] : 0
            if av != bv { return av > bv }
        }
        // Same numeric triple: stable release is newer than a pre-release (-dev / -rc)
        return !a.hasPrerelease && b.hasPrerelease
    }

    /// Extract a 64-hex SHA-256 digest from release notes if present.
    static func extractSha256(from text: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: "\\b([a-fA-F0-9]{64})\\b") else {
            return nil
        }
        let ns = text as NSString
        guard let match = regex.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)),
              match.numberOfRanges >= 2 else {
            return nil
        }
        return ns.substring(with: match.range(at: 1)).lowercased()
    }

    struct ReleaseInfo {
        let version: String
        let notes: String
        let htmlURL: String
        let dmgURL: String
        let dmgName: String
        let dmgSize: Int64
        let sha256: String?
    }

    static func fetchLatestRelease() async throws -> ReleaseInfo {
        guard let url = URL(string: latestReleaseEndpoint) else {
            throw UpdaterError.message("Invalid update URL")
        }
        var req = URLRequest(url: url)
        req.timeoutInterval = 12
        req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        req.setValue("Flint-macOS", forHTTPHeaderField: "User-Agent")

        let (data, resp) = try await URLSession.shared.data(for: req)
        guard let http = resp as? HTTPURLResponse else {
            throw UpdaterError.message("Unexpected network response")
        }
        guard http.statusCode == 200 else {
            throw UpdaterError.message("GitHub returned HTTP \(http.statusCode)")
        }
        guard let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tag = obj["tag_name"] as? String else {
            throw UpdaterError.message("Invalid release metadata")
        }
        let version = tag.trimmingCharacters(in: CharacterSet(charactersIn: "vV"))
        let notes = (obj["body"] as? String) ?? ""
        let htmlURL = (obj["html_url"] as? String) ?? "https://github.com/\(repoSlug)/releases/tag/\(tag)"
        let assets = (obj["assets"] as? [[String: Any]]) ?? []

        // Prefer arm64 DMG asset
        let dmgAsset = assets.first { a in
            let name = (a["name"] as? String)?.lowercased() ?? ""
            return name.hasSuffix(".dmg") && name.contains("arm64")
        } ?? assets.first { a in
            ((a["name"] as? String)?.lowercased() ?? "").hasSuffix(".dmg")
        }

        guard let asset = dmgAsset,
              let dlURL = asset["browser_download_url"] as? String,
              let name = asset["name"] as? String else {
            throw UpdaterError.message("Release v\(version) has no macOS DMG asset yet")
        }
        let size = (asset["size"] as? NSNumber)?.int64Value ?? 0
        let sha = extractSha256(from: notes)
        return ReleaseInfo(
            version: version,
            notes: notes,
            htmlURL: htmlURL,
            dmgURL: dlURL,
            dmgName: name,
            dmgSize: size,
            sha256: sha
        )
    }

    static func sha256Hex(of fileURL: URL) throws -> String {
        let fh = try FileHandle(forReadingFrom: fileURL)
        defer { try? fh.close() }
        var hasher = SHA256()
        while true {
            let chunk = try fh.read(upToCount: 1_048_576) ?? Data()
            if chunk.isEmpty { break }
            hasher.update(data: chunk)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    @discardableResult
    static func runTool(_ executable: String, _ args: [String]) throws -> (status: Int32, output: String) {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: executable)
        proc.arguments = args
        let pipe = Pipe()
        proc.standardOutput = pipe
        proc.standardError = pipe
        try proc.run()
        let outData = pipe.fileHandleForReading.readDataToEndOfFile()
        proc.waitUntilExit()
        let out = String(data: outData, encoding: .utf8) ?? ""
        return (proc.terminationStatus, out)
    }

    /// Verify code signature & Developer ID Team ID on the downloaded Flint.app bundle.
    static func verifySignedApp(_ appURL: URL, requireDeveloperTeam: Bool) throws {
        let verify = try runTool("/usr/bin/codesign", ["--verify", "--deep", "--strict", appURL.path])
        guard verify.status == 0 else {
            throw UpdaterError.message("Downloaded app failed code signature check")
        }
        if requireDeveloperTeam {
            let info = try runTool("/usr/bin/codesign", ["-dvv", appURL.path])
            guard info.output.contains("TeamIdentifier=\(expectedTeamID)") else {
                throw UpdaterError.message("Downloaded app Team ID mismatch — aborting update")
            }
        }
    }

    /// Returns true if the currently running bundle is itself signed with our Developer ID Team ID.
    static func currentBundleHasDeveloperTeam() -> Bool {
        let bundleURL = Bundle.main.bundleURL
        guard bundleURL.pathExtension == "app" else { return false }
        guard let info = try? runTool("/usr/bin/codesign", ["-dvv", bundleURL.path]) else { return false }
        return info.output.contains("TeamIdentifier=\(expectedTeamID)")
    }

    /// Mount DMG, verify app signature, copy to `<parent>/Flint.app.new` via `ditto`, and unmount.
    /// Returns the staged `.new` URL, or `nil` if the current app isn't a writable `.app` bundle (caller should open DMG in Finder).
    static func stageUpdate(from dmgURL: URL, expectedSha256: String?) throws -> (appTarget: URL, stagedNew: URL)? {
        if let expected = expectedSha256?.lowercased(), !expected.isEmpty {
            let actual = try sha256Hex(of: dmgURL)
            guard actual == expected else {
                throw UpdaterError.message("Checksum mismatch on downloaded DMG")
            }
        }

        let fm = FileManager.default
        let mountDir = fm.temporaryDirectory.appendingPathComponent("flint-update-mount-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: mountDir, withIntermediateDirectories: true)

        let attach = try runTool("/usr/bin/hdiutil", [
            "attach", "-nobrowse", "-readonly", "-noautoopen",
            "-mountpoint", mountDir.path, dmgURL.path,
        ])
        guard attach.status == 0 else {
            try? fm.removeItem(at: mountDir)
            throw UpdaterError.message("Could not mount downloaded DMG")
        }

        defer {
            _ = try? runTool("/usr/bin/hdiutil", ["detach", mountDir.path, "-quiet"])
            try? fm.removeItem(at: mountDir)
        }

        let mountedApp = mountDir.appendingPathComponent("Flint.app", isDirectory: true)
        guard fm.fileExists(atPath: mountedApp.path) else {
            throw UpdaterError.message("Flint.app not found inside DMG")
        }

        let requireTeam = currentBundleHasDeveloperTeam()
        try verifySignedApp(mountedApp, requireDeveloperTeam: requireTeam)

        let currentApp = Bundle.main.bundleURL
        guard currentApp.pathExtension == "app" else {
            return nil
        }
        let parentDir = currentApp.deletingLastPathComponent()
        guard fm.isWritableFile(atPath: parentDir.path) else {
            return nil
        }

        let stagedNew = parentDir.appendingPathComponent("Flint.app.new", isDirectory: true)
        if fm.fileExists(atPath: stagedNew.path) {
            try? fm.removeItem(at: stagedNew)
        }
        let copyRes = try runTool("/usr/bin/ditto", [mountedApp.path, stagedNew.path])
        guard copyRes.status == 0 else {
            try? fm.removeItem(at: stagedNew)
            throw UpdaterError.message("Failed to stage updated Flint.app")
        }
        return (appTarget: currentApp, stagedNew: stagedNew)
    }

    /// Spawn a detached shell script that waits for this PID to exit, swaps the bundle, and relaunches Flint.
    static func launchSwapAndRelaunch(appTarget: URL, stagedNew: URL, dmgURL: URL) throws {
        let pid = ProcessInfo.processInfo.processIdentifier
        let script = """
        OLD_PID="$1"
        APP_PATH="$2"
        NEW_PATH="$3"
        DMG_PATH="$4"
        BACKUP_PATH="${APP_PATH}.old"
        i=0
        while kill -0 "$OLD_PID" 2>/dev/null && [ $i -lt 50 ]; do
          sleep 0.2
          i=$((i + 1))
        done
        rm -rf "$BACKUP_PATH"
        if mv "$APP_PATH" "$BACKUP_PATH"; then
          if mv "$NEW_PATH" "$APP_PATH"; then
            rm -rf "$BACKUP_PATH"
          else
            mv "$BACKUP_PATH" "$APP_PATH"
          fi
        fi
        rm -f "$DMG_PATH"
        open -n "$APP_PATH"
        """
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/bin/sh")
        proc.arguments = ["-c", script, "flint-ota", "\(pid)", appTarget.path, stagedNew.path, dmgURL.path]
        proc.standardInput = FileHandle.nullDevice
        proc.standardOutput = FileHandle.nullDevice
        proc.standardError = FileHandle.nullDevice
        try proc.run()
    }

    enum UpdaterError: LocalizedError {
        case message(String)
        var errorDescription: String? {
            switch self {
            case .message(let m): return m
            }
        }
    }
}

/// Bridges URLSessionDownloadDelegate callbacks into async progress updates.
final class UpdateDownloadDelegate: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    private let onProgress: @Sendable (Int64, Int64) -> Void
    private var continuation: CheckedContinuation<URL, Error>?
    private let destinationURL: URL

    init(destinationURL: URL, onProgress: @escaping @Sendable (Int64, Int64) -> Void) {
        self.destinationURL = destinationURL
        self.onProgress = onProgress
    }

    func download(from url: URL) async throws -> URL {
        try await withCheckedThrowingContinuation { cont in
            self.continuation = cont
            let cfg = URLSessionConfiguration.ephemeral
            cfg.timeoutIntervalForRequest = 30
            cfg.timeoutIntervalForResource = 900
            let session = URLSession(configuration: cfg, delegate: self, delegateQueue: nil)
            let task = session.downloadTask(with: url)
            task.resume()
            session.finishTasksAndInvalidate()
        }
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        onProgress(totalBytesWritten, totalBytesExpectedToWrite)
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didFinishDownloadingTo location: URL
    ) {
        do {
            let fm = FileManager.default
            try fm.createDirectory(at: destinationURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            if fm.fileExists(atPath: destinationURL.path) {
                try fm.removeItem(at: destinationURL)
            }
            try fm.moveItem(at: location, to: destinationURL)
            continuation?.resume(returning: destinationURL)
            continuation = nil
        } catch {
            continuation?.resume(throwing: error)
            continuation = nil
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if let error {
            continuation?.resume(throwing: error)
            continuation = nil
        }
    }
}
