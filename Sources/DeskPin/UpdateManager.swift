import AppKit
import Foundation
import Security

struct SemVer: Comparable, Equatable, Sendable, CustomStringConvertible {
    var major: Int
    var minor: Int
    var patch: Int
    var prerelease: String?

    init?(_ raw: String) {
        var trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("v") || trimmed.hasPrefix("V") {
            trimmed.removeFirst()
        }
        guard !trimmed.isEmpty else { return nil }

        let withoutBuild = trimmed.split(separator: "+", maxSplits: 1).first.map(String.init) ?? trimmed
        let parts = withoutBuild.split(
            separator: "-",
            maxSplits: 1,
            omittingEmptySubsequences: false
        )
        let core = String(parts[0])
        let prereleaseTag = parts.count > 1 ? String(parts[1]) : nil
        if let prereleaseTag, prereleaseTag.isEmpty {
            return nil
        }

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
        prerelease = prereleaseTag
    }

    var description: String {
        if let prerelease {
            return "\(major).\(minor).\(patch)-\(prerelease)"
        }
        return "\(major).\(minor).\(patch)"
    }

    static func < (lhs: SemVer, rhs: SemVer) -> Bool {
        if lhs.major != rhs.major { return lhs.major < rhs.major }
        if lhs.minor != rhs.minor { return lhs.minor < rhs.minor }
        if lhs.patch != rhs.patch { return lhs.patch < rhs.patch }

        switch (lhs.prerelease, rhs.prerelease) {
        case (nil, nil):
            return false
        case (_?, nil):
            return true
        case (nil, _?):
            return false
        case (let lPre?, let rPre?):
            return lPre.compare(rPre, options: .numeric) == .orderedAscending
        }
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
    private static let allowedExactHosts: Set<String> = [
        "github.com",
        "api.github.com",
        "objects.githubusercontent.com",
        "release-assets.githubusercontent.com",
    ]

    static func isAllowedGitHubURL(_ url: URL) -> Bool {
        guard url.scheme?.lowercased() == "https",
              let host = url.host?.lowercased() else {
            return false
        }
        return allowedExactHosts.contains(host) || host.hasSuffix(".githubusercontent.com")
    }

    static func evaluate(currentVersion: String, release: GitHubRelease) -> AvailableUpdate? {
        guard !release.draft && !release.prerelease,
              isAllowedGitHubURL(release.htmlURL),
              let current = SemVer(currentVersion),
              let remote = SemVer(release.tagName),
              remote > current,
              let asset = selectZipAsset(from: release.assets),
              isAllowedGitHubURL(asset.browserDownloadURL) else {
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
        let zipAssets = assets.filter {
            $0.name.lowercased().hasSuffix(".zip") && isAllowedGitHubURL($0.browserDownloadURL)
        }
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
    nonisolated static let expectedBundleID = "com.hinson.DeskPin"

    private static let lastCheckKey = "DeskPinLastUpdateCheckTimestamp"
    private static let checkInterval: TimeInterval = 24 * 60 * 60

    private(set) var state: State = .idle
    var onStateChange: (@MainActor () -> Void)?

    private var activeCheckTask: Task<Void, Never>?

    var currentVersionString: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
    }

    func checkOnLaunchIfNeeded() {
        switch state {
        case .checking, .downloading, .installing:
            return
        default:
            break
        }
        guard activeCheckTask == nil else { return }

        let lastCheck = UserDefaults.standard.double(forKey: Self.lastCheckKey)
        let elapsed = Date().timeIntervalSince1970 - lastCheck
        guard lastCheck == 0 || elapsed >= Self.checkInterval else { return }

        activeCheckTask = Task { [weak self] in
            await self?.performCheck(silent: true)
            self?.activeCheckTask = nil
        }
    }

    func checkManually() {
        switch state {
        case .checking, .downloading, .installing:
            return
        default:
            break
        }
        activeCheckTask?.cancel()
        setState(.checking)
        activeCheckTask = Task { [weak self] in
            await self?.performCheck(silent: false)
            self?.activeCheckTask = nil
        }
    }

    func installAvailableUpdate() {
        guard case .available(let update) = state else { return }
        setState(.downloading)
        Task { [weak self] in
            await self?.performInstall(update)
        }
    }

    func openReleasePage() {
        guard case .available(let update) = state,
              UpdateEvaluator.isAllowedGitHubURL(update.releasePageURL) else {
            return
        }
        NSWorkspace.shared.open(update.releasePageURL)
    }

    private func performCheck(silent: Bool) async {
        var request = URLRequest(url: Self.latestReleaseURL)
        request.timeoutInterval = 12
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("DeskPin/\(currentVersionString)", forHTTPHeaderField: "User-Agent")

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard !Task.isCancelled else { return }
            guard let http = response as? HTTPURLResponse else {
                if !silent { setState(.failed("响应格式异常")) }
                return
            }
            if http.statusCode == 404 {
                UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: Self.lastCheckKey)
                setState(silent ? .idle : .upToDate)
                return
            }
            guard (200..<300).contains(http.statusCode) else {
                if !silent { setState(.failed("GitHub API 返回 HTTP \(http.statusCode)")) }
                return
            }

            let release = try JSONDecoder().decode(GitHubRelease.self, from: data)
            UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: Self.lastCheckKey)
            if let update = UpdateEvaluator.evaluate(
                currentVersion: currentVersionString,
                release: release
            ) {
                setState(.available(update))
            } else {
                setState(silent ? .idle : .upToDate)
            }
        } catch is CancellationError {
            return
        } catch {
            if !silent {
                setState(.failed("网络请求失败：\(error.localizedDescription)"))
            }
        }
    }

    private func performInstall(_ update: AvailableUpdate) async {
        let targetAppURL = Bundle.main.bundleURL
        let fileManager = FileManager.default

        do {
            try Self.preflightInstallCheck(
                targetAppURL: targetAppURL,
                downloadURL: update.downloadURL,
                fileManager: fileManager
            )
        } catch {
            setState(.failed(error.localizedDescription))
            return
        }

        let parentDir = targetAppURL.deletingLastPathComponent()
        let tempUnpackRoot = fileManager.temporaryDirectory
            .appendingPathComponent("DeskPinDownload-\(UUID().uuidString)", isDirectory: true)
        let sameVolumeStaging = parentDir
            .appendingPathComponent(".deskpin-update-\(UUID().uuidString)", isDirectory: true)

        do {
            var request = URLRequest(url: update.downloadURL)
            request.timeoutInterval = 60
            request.setValue("DeskPin/\(currentVersionString)", forHTTPHeaderField: "User-Agent")

            let (downloadedURL, response) = try await URLSession.shared.download(for: request)
            guard let http = response as? HTTPURLResponse,
                  (200..<300).contains(http.statusCode),
                  let finalURL = response.url,
                  UpdateEvaluator.isAllowedGitHubURL(finalURL) else {
                throw UpdateInstallError.downloadFailed
            }

            setState(.installing)
            try fileManager.createDirectory(at: tempUnpackRoot, withIntermediateDirectories: true)
            let zipURL = tempUnpackRoot.appendingPathComponent("update.zip", isDirectory: false)
            try fileManager.moveItem(at: downloadedURL, to: zipURL)

            let unpackDir = tempUnpackRoot.appendingPathComponent("unpacked", isDirectory: true)
            try fileManager.createDirectory(at: unpackDir, withIntermediateDirectories: true)
            try await Self.runCommandAsync("/usr/bin/ditto", arguments: ["-xk", zipURL.path, unpackDir.path])

            guard let unpackedAppURL = Self.findAppBundle(in: unpackDir) else {
                throw UpdateInstallError.appNotFound
            }
            try await Self.validateAppBundle(at: unpackedAppURL, runningAppURL: targetAppURL)

            try fileManager.createDirectory(at: sameVolumeStaging, withIntermediateDirectories: true)
            let stagedAppURL = sameVolumeStaging.appendingPathComponent("DeskPin.new.app", isDirectory: true)
            try await Self.runCommandAsync("/usr/bin/ditto", arguments: [unpackedAppURL.path, stagedAppURL.path])
            try? fileManager.removeItem(at: tempUnpackRoot)

            let scriptURL = sameVolumeStaging.appendingPathComponent("apply-update.sh", isDirectory: false)
            let backupURL = sameVolumeStaging.appendingPathComponent("DeskPin.backup.app", isDirectory: true)
            let script = Self.buildUpdateScript(
                oldPID: ProcessInfo.processInfo.processIdentifier,
                targetAppPath: targetAppURL.path,
                stagedAppPath: stagedAppURL.path,
                backupAppPath: backupURL.path,
                stagingDirPath: sameVolumeStaging.path
            )
            try script.write(to: scriptURL, atomically: true, encoding: .utf8)
            try fileManager.setAttributes([.posixPermissions: 0o700], ofItemAtPath: scriptURL.path)

            let launcher = Process()
            launcher.executableURL = URL(fileURLWithPath: "/bin/sh")
            launcher.arguments = [scriptURL.path]
            try launcher.run()

            NSApp.terminate(nil)
        } catch {
            try? fileManager.removeItem(at: tempUnpackRoot)
            try? fileManager.removeItem(at: sameVolumeStaging)
            setState(.failed(error.localizedDescription))
        }
    }

    private func setState(_ newState: State) {
        state = newState
        onStateChange?()
    }

    nonisolated static func preflightInstallCheck(
        targetAppURL: URL,
        downloadURL: URL,
        fileManager: FileManager = .default
    ) throws {
        guard UpdateEvaluator.isAllowedGitHubURL(downloadURL) else {
            throw UpdateInstallError.untrustedURL
        }
        guard targetAppURL.pathExtension.lowercased() == "app" else {
            throw UpdateInstallError.notAppBundle
        }
        if targetAppURL.path.contains("/AppTranslocation/") {
            throw UpdateInstallError.translocated
        }
        let parentDir = targetAppURL.deletingLastPathComponent()
        guard fileManager.isWritableFile(atPath: parentDir.path),
              fileManager.isWritableFile(atPath: targetAppURL.path) else {
            throw UpdateInstallError.notWritable
        }
    }

    nonisolated static func findAppBundle(in directory: URL) -> URL? {
        let fileManager = FileManager.default
        let direct = directory.appendingPathComponent("DeskPin.app", isDirectory: true)
        if fileManager.fileExists(atPath: direct.path) {
            return direct
        }
        guard let items = try? fileManager.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else {
            return nil
        }
        if let topLevelApp = items.first(where: { $0.pathExtension.lowercased() == "app" }) {
            return topLevelApp
        }
        for sub in items {
            let isDir = (try? sub.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
            guard isDir,
                  let nested = try? fileManager.contentsOfDirectory(
                    at: sub,
                    includingPropertiesForKeys: nil,
                    options: [.skipsHiddenFiles]
                  ) else {
                continue
            }
            if let nestedDeskPin = nested.first(where: { $0.lastPathComponent == "DeskPin.app" }) {
                return nestedDeskPin
            }
            if let nestedAnyApp = nested.first(where: { $0.pathExtension.lowercased() == "app" }) {
                return nestedAnyApp
            }
        }
        return nil
    }

    nonisolated static func validateAppBundle(
        at appURL: URL,
        runningAppURL: URL? = nil
    ) async throws {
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
              plist["CFBundleIdentifier"] as? String == expectedBundleID else {
            throw UpdateInstallError.invalidBundle
        }

        try await runCommandAsync(
            "/usr/bin/codesign",
            arguments: ["--verify", "--deep", "--strict", appURL.path]
        )

        // If the running bundle carries an Apple-issued Team ID, enforce that
        // the candidate carries the exact same Team ID. (Local self-signed
        // deskpin-dev / ad-hoc builds have no Apple Team ID so users can still
        // upgrade to GitHub Release builds.)
        if let runningAppURL,
           let runningTeam = teamIdentifier(at: runningAppURL),
           teamIdentifier(at: appURL) != runningTeam {
            throw UpdateInstallError.signingTeamMismatch
        }
    }

    nonisolated static func teamIdentifier(at appURL: URL) -> String? {
        var staticCode: SecStaticCode?
        guard SecStaticCodeCreateWithPath(appURL as CFURL, [], &staticCode) == errSecSuccess,
              let staticCode else {
            return nil
        }
        var infoCF: CFDictionary?
        guard SecCodeCopySigningInformation(
            staticCode,
            SecCSFlags(rawValue: kSecCSSigningInformation),
            &infoCF
        ) == errSecSuccess,
              let info = infoCF as? [String: Any] else {
            return nil
        }
        return info[kSecCodeInfoTeamIdentifier as String] as? String
    }

    nonisolated static func buildUpdateScript(
        oldPID: Int32,
        targetAppPath: String,
        stagedAppPath: String,
        backupAppPath: String,
        stagingDirPath: String
    ) -> String {
        """
        #!/bin/sh
        set -eu
        OLD_PID="\(oldPID)"
        TARGET=\(shellQuote(targetAppPath))
        NEW_APP=\(shellQuote(stagedAppPath))
        BACKUP=\(shellQuote(backupAppPath))
        STAGING=\(shellQuote(stagingDirPath))

        cleanup() {
          rm -rf "$STAGING"
        }
        trap cleanup EXIT

        ATTEMPTS=0
        while kill -0 "$OLD_PID" 2>/dev/null; do
          sleep 0.2
          ATTEMPTS=$((ATTEMPTS + 1))
          if [ "$ATTEMPTS" -ge 75 ]; then
            exit 1
          fi
        done

        xattr -dr com.apple.quarantine "$NEW_APP" 2>/dev/null || true

        if [ -e "$TARGET" ]; then
          mv "$TARGET" "$BACKUP"
        fi

        if ! mv "$NEW_APP" "$TARGET"; then
          set +e
          if [ -e "$BACKUP" ] && [ ! -e "$TARGET" ]; then
            mv "$BACKUP" "$TARGET"
          fi
          exit 1
        fi

        open "$TARGET"
        """
    }

    nonisolated static func shellQuote(_ path: String) -> String {
        "'" + path.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    nonisolated private static func runCommandAsync(
        _ executable: String,
        arguments: [String]
    ) async throws {
        try await withCheckedThrowingContinuation { continuation in
            let process = Process()
            process.executableURL = URL(fileURLWithPath: executable)
            process.arguments = arguments
            process.terminationHandler = { finished in
                if finished.terminationStatus == 0 {
                    continuation.resume()
                } else {
                    continuation.resume(throwing: UpdateInstallError.verificationFailed(executable))
                }
            }
            do {
                try process.run()
            } catch {
                continuation.resume(throwing: error)
            }
        }
    }

    enum UpdateInstallError: LocalizedError, Equatable {
        case untrustedURL
        case notAppBundle
        case translocated
        case notWritable
        case downloadFailed
        case appNotFound
        case invalidBundle
        case signingTeamMismatch
        case verificationFailed(String)

        var errorDescription: String? {
            switch self {
            case .untrustedURL:
                "更新链接未通过安全域名校验"
            case .notAppBundle:
                "当前非 .app 方式运行，请前往 GitHub 手动下载"
            case .translocated:
                "请先将 DeskPin.app 移入「应用程序」目录后再更新"
            case .notWritable:
                "当前所在目录没有写入权限，无法应用内替换"
            case .downloadFailed:
                "下载更新包失败"
            case .appNotFound:
                "更新包内未找到 DeskPin.app"
            case .invalidBundle:
                "更新包校验未通过（Bundle ID 不匹配）"
            case .signingTeamMismatch:
                "更新包开发者签名团队与当前版本不一致"
            case .verificationFailed(let cmd):
                "安装包校验失败（\(URL(fileURLWithPath: cmd).lastPathComponent)）"
            }
        }
    }
}
