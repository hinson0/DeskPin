import AppKit
import Foundation

struct SemVer: Comparable, Equatable, Sendable, CustomStringConvertible {
    var major: Int
    var minor: Int
    var patch: Int
    var isPrerelease: Bool

    init?(_ raw: String) {
        var trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("v") || trimmed.hasPrefix("V") {
            trimmed.removeFirst()
        }
        guard !trimmed.isEmpty else { return nil }

        // Strip build metadata (+...) before checking prerelease (-...).
        let withoutBuild = trimmed.split(separator: "+", maxSplits: 1).first.map(String.init) ?? trimmed
        let parts = withoutBuild.split(separator: "-", maxSplits: 1)
        let core = String(parts[0])
        let isPre = parts.count > 1

        let numbers = core.split(separator: ".", omittingEmptySubsequences: false)
        guard !numbers.isEmpty, numbers.count <= 3 else { return nil }
        var parsed: [Int] = []
        for token in numbers {
            guard let value = Int(token), value >= 0 else { return nil }
            parsed.append(value)
        }
        major = parsed[0]
        minor = parsed.count > 1 ? parsed[1] : 0
        patch = parsed.count > 2 ? parsed[2] : 0
        isPrerelease = isPre
    }

    var description: String {
        "\(major).\(minor).\(patch)"
    }

    static func < (lhs: SemVer, rhs: SemVer) -> Bool {
        if lhs.major != rhs.major { return lhs.major < rhs.major }
        if lhs.minor != rhs.minor { return lhs.minor < rhs.minor }
        if lhs.patch != rhs.patch { return lhs.patch < rhs.patch }
        return lhs.isPrerelease && !rhs.isPrerelease
    }
}

struct GitHubRelease: Decodable, Equatable, Sendable {
    struct Asset: Decodable, Equatable, Sendable {
        var name: String
        var browserDownloadURL: URL

        enum CodingKeys: String, CodingKey {
            case name
            case browserDownloadURL = "browser_download_url"
        }
    }

    var tagName: String
    var htmlURL: URL
    var body: String?
    var draft: Bool
    var prerelease: Bool
    var assets: [Asset]

    enum CodingKeys: String, CodingKey {
        case tagName = "tag_name"
        case htmlURL = "html_url"
        case body
        case draft
        case prerelease
        case assets
    }
}

struct AvailableUpdate: Equatable, Sendable {
    var version: SemVer
    var tagName: String
    var downloadURL: URL
    var releasePageURL: URL
    var notes: String
}

enum UpdateEvaluator {
    static func evaluate(currentVersion: String, release: GitHubRelease) -> AvailableUpdate? {
        guard !release.draft && !release.prerelease,
              let current = SemVer(currentVersion),
              let remote = SemVer(release.tagName),
              remote > current,
              let asset = selectZipAsset(from: release.assets) else {
            return nil
        }
        return AvailableUpdate(
            version: remote,
            tagName: release.tagName,
            downloadURL: asset.browserDownloadURL,
            releasePageURL: release.htmlURL,
            notes: release.body ?? ""
        )
    }

    static func selectZipAsset(from assets: [GitHubRelease.Asset]) -> GitHubRelease.Asset? {
        let zipAssets = assets.filter { $0.name.lowercased().hasSuffix(".zip") }
        return zipAssets.first { $0.name.lowercased().contains("deskpin") } ?? zipAssets.first
    }
}

@MainActor
final class UpdateManager {
    enum State: Equatable {
        case idle
        case checking
        case upToDate
        case available(AvailableUpdate)
        case downloading
        case installing
        case failed(String)
    }

    static let latestReleaseURL = URL(
        string: "https://api.github.com/repos/hinson0/DeskPin/releases/latest"
    )!
    static let expectedBundleID = "com.hinson.DeskPin"

    private static let lastCheckKey = "DeskPinLastUpdateCheckTimestamp"
    private static let checkInterval: TimeInterval = 24 * 60 * 60

    private(set) var state: State = .idle
    var onStateChange: (@MainActor () -> Void)?

    var currentVersionString: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
    }

    func checkOnLaunchIfNeeded() {
        let lastCheck = UserDefaults.standard.double(forKey: Self.lastCheckKey)
        let elapsed = Date().timeIntervalSince1970 - lastCheck
        guard lastCheck == 0 || elapsed >= Self.checkInterval else { return }
        UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: Self.lastCheckKey)
        Task { [weak self] in
            await self?.performCheck(silent: true)
        }
    }

    func checkManually() {
        switch state {
        case .checking, .downloading, .installing:
            return
        default:
            break
        }
        UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: Self.lastCheckKey)
        Task { [weak self] in
            await self?.performCheck(silent: false)
        }
    }

    func installAvailableUpdate() {
        guard case .available(let update) = state else { return }
        Task { [weak self] in
            await self?.performInstall(update)
        }
    }

    func openReleasePage() {
        guard case .available(let update) = state else { return }
        NSWorkspace.shared.open(update.releasePageURL)
    }

    private func performCheck(silent: Bool) async {
        if !silent {
            setState(.checking)
        }

        var request = URLRequest(url: Self.latestReleaseURL)
        request.timeoutInterval = 12
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("DeskPin/\(currentVersionString)", forHTTPHeaderField: "User-Agent")

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                if !silent { setState(.failed("响应格式异常")) }
                return
            }
            if http.statusCode == 404 {
                setState(silent ? .idle : .upToDate)
                return
            }
            guard (200..<300).contains(http.statusCode) else {
                if !silent { setState(.failed("GitHub API 返回 HTTP \(http.statusCode)")) }
                return
            }

            let release = try JSONDecoder().decode(GitHubRelease.self, from: data)
            if let update = UpdateEvaluator.evaluate(
                currentVersion: currentVersionString,
                release: release
            ) {
                setState(.available(update))
            } else {
                setState(silent ? .idle : .upToDate)
            }
        } catch {
            if !silent {
                setState(.failed("网络请求失败：\(error.localizedDescription)"))
            }
        }
    }

    private func performInstall(_ update: AvailableUpdate) async {
        let targetAppURL = Bundle.main.bundleURL
        guard targetAppURL.pathExtension.lowercased() == "app" else {
            setState(.failed("当前非 .app 方式运行，请前往 GitHub 手动下载"))
            return
        }

        let fileManager = FileManager.default
        let stagingDir = fileManager.temporaryDirectory
            .appendingPathComponent("DeskPinUpdate-\(UUID().uuidString)", isDirectory: true)

        do {
            setState(.downloading)
            var request = URLRequest(url: update.downloadURL)
            request.timeoutInterval = 60
            request.setValue("DeskPin/\(currentVersionString)", forHTTPHeaderField: "User-Agent")

            let (downloadedURL, response) = try await URLSession.shared.download(for: request)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                throw UpdateInstallError.downloadFailed
            }

            setState(.installing)
            try fileManager.createDirectory(at: stagingDir, withIntermediateDirectories: true)
            let zipURL = stagingDir.appendingPathComponent("update.zip", isDirectory: false)
            try fileManager.moveItem(at: downloadedURL, to: zipURL)

            let unpackDir = stagingDir.appendingPathComponent("unpacked", isDirectory: true)
            try fileManager.createDirectory(at: unpackDir, withIntermediateDirectories: true)
            try runCommand("/usr/bin/ditto", arguments: ["-xk", zipURL.path, unpackDir.path])

            guard let newAppURL = findAppBundle(in: unpackDir) else {
                throw UpdateInstallError.appNotFound
            }
            try validateAppBundle(at: newAppURL)

            let scriptURL = stagingDir.appendingPathComponent("apply-update.sh", isDirectory: false)
            let backupURL = stagingDir.appendingPathComponent("DeskPin.backup.app", isDirectory: true)
            let pid = ProcessInfo.processInfo.processIdentifier
            let script = """
            #!/bin/sh
            set -e
            OLD_PID="\(pid)"
            TARGET=\(shellQuote(targetAppURL.path))
            NEW_APP=\(shellQuote(newAppURL.path))
            BACKUP=\(shellQuote(backupURL.path))
            STAGING=\(shellQuote(stagingDir.path))

            ATTEMPTS=0
            while kill -0 "$OLD_PID" 2>/dev/null; do
              sleep 0.2
              ATTEMPTS=$((ATTEMPTS + 1))
              if [ "$ATTEMPTS" -ge 50 ]; then
                break
              fi
            done

            xattr -dr com.apple.quarantine "$NEW_APP" 2>/dev/null || true

            if [ -e "$TARGET" ]; then
              mv "$TARGET" "$BACKUP"
            fi

            if ! ditto "$NEW_APP" "$TARGET"; then
              rm -rf "$TARGET"
              if [ -e "$BACKUP" ]; then
                mv "$BACKUP" "$TARGET"
              fi
              exit 1
            fi

            rm -rf "$BACKUP" "$STAGING"
            open "$TARGET"
            """
            try script.write(to: scriptURL, atomically: true, encoding: .utf8)
            try fileManager.setAttributes([.posixPermissions: 0o700], ofItemAtPath: scriptURL.path)

            let launcher = Process()
            launcher.executableURL = URL(fileURLWithPath: "/bin/sh")
            launcher.arguments = [scriptURL.path]
            try launcher.run()

            NSApp.terminate(nil)
        } catch {
            try? fileManager.removeItem(at: stagingDir)
            setState(.failed(error.localizedDescription))
        }
    }

    private func setState(_ newState: State) {
        state = newState
        onStateChange?()
    }

    private func findAppBundle(in directory: URL) -> URL? {
        let fileManager = FileManager.default
        let direct = directory.appendingPathComponent("DeskPin.app", isDirectory: true)
        if fileManager.fileExists(atPath: direct.path) {
            return direct
        }
        guard let items = try? fileManager.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        ) else {
            return nil
        }
        return items.first { $0.pathExtension.lowercased() == "app" }
    }

    private func validateAppBundle(at appURL: URL) throws {
        let plistURL = appURL
            .appendingPathComponent("Contents", isDirectory: true)
            .appendingPathComponent("Info.plist", isDirectory: false)
        let executableURL = appURL
            .appendingPathComponent("Contents", isDirectory: true)
            .appendingPathComponent("MacOS", isDirectory: true)
            .appendingPathComponent("DeskPin", isDirectory: false)

        guard FileManager.default.isExecutableFile(atPath: executableURL.path),
              let plistData = try? Data(contentsOf: plistURL),
              let plist = try? PropertyListSerialization.propertyList(
                from: plistData,
                options: [],
                format: nil
              ) as? [String: Any],
              plist["CFBundleIdentifier"] as? String == Self.expectedBundleID else {
            throw UpdateInstallError.invalidBundle
        }

        try runCommand("/usr/bin/codesign", arguments: ["--verify", "--deep", "--strict", appURL.path])
    }

    private func runCommand(_ executable: String, arguments: [String]) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            throw UpdateInstallError.verificationFailed(executable)
        }
    }

    private func shellQuote(_ path: String) -> String {
        "'" + path.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    private enum UpdateInstallError: LocalizedError {
        case downloadFailed
        case appNotFound
        case invalidBundle
        case verificationFailed(String)

        var errorDescription: String? {
            switch self {
            case .downloadFailed:
                "下载更新包失败"
            case .appNotFound:
                "更新包内未找到 DeskPin.app"
            case .invalidBundle:
                "更新包校验未通过（Bundle ID 不匹配）"
            case .verificationFailed(let cmd):
                "安装包校验失败（\(URL(fileURLWithPath: cmd).lastPathComponent)）"
            }
        }
    }
}
