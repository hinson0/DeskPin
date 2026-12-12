import Foundation
import Testing
@testable import DeskPin

@Suite("Update version evaluation and safety")
struct UpdateManagerTests {
    @Test func semVerComparisonHandlesPrefixesAndDistinctPrereleases() {
        #expect(SemVer("v1.0.1")! > SemVer("1.0.0")!)
        #expect(SemVer("V1.2.0")! > SemVer("1.1.9")!)
        #expect(SemVer("1.2")! == SemVer("1.2.0")!)
        #expect(SemVer("1.0.0-alpha")! < SemVer("1.0.0-beta")!)
        #expect(SemVer("1.0.0-beta")! < SemVer("1.0.0")!)
        #expect(SemVer("1.0.0-") == nil)
        #expect(SemVer("not-a-version") == nil)
    }

    @Test func evaluatorSelectsNewerNonDraftReleaseAndDeskPinZip() throws {
        let json = """
        {
          "tag_name": "v1.1.0",
          "html_url": "https://github.com/hinson0/DeskPin/releases/tag/v1.1.0",
          "body": "Bug fixes",
          "draft": false,
          "prerelease": false,
          "assets": [
            {
              "name": "checksums.txt",
              "browser_download_url": "https://github.com/hinson0/DeskPin/releases/download/v1.1.0/checksums.txt"
            },
            {
              "name": "DeskPin-v1.1.0.zip",
              "browser_download_url": "https://github.com/hinson0/DeskPin/releases/download/v1.1.0/DeskPin-v1.1.0.zip"
            }
          ]
        }
        """
        let release = try JSONDecoder().decode(GitHubRelease.self, from: Data(json.utf8))
        let update = UpdateEvaluator.evaluate(currentVersion: "1.0.0", release: release)

        #expect(update?.tagName == "v1.1.0")
        #expect(update?.downloadURL.lastPathComponent == "DeskPin-v1.1.0.zip")

        #expect(UpdateEvaluator.evaluate(currentVersion: "1.1.0", release: release) == nil)
        #expect(UpdateEvaluator.evaluate(currentVersion: "1.2.0", release: release) == nil)
    }

    @Test func evaluatorRejectsUntrustedHostsAndNonHttpsURLs() {
        let html = URL(string: "https://github.com/hinson0/DeskPin/releases/tag/v1.2.0")!
        let httpRelease = GitHubRelease(
            tagName: "v1.2.0",
            htmlURL: html,
            body: nil,
            draft: false,
            prerelease: false,
            assets: [
                .init(name: "DeskPin-v1.2.0.zip", browserDownloadURL: URL(string: "http://github.com/hinson0/DeskPin/releases/download/v1.2.0/DeskPin-v1.2.0.zip")!),
            ]
        )
        let evilHostRelease = GitHubRelease(
            tagName: "v1.2.0",
            htmlURL: html,
            body: nil,
            draft: false,
            prerelease: false,
            assets: [
                .init(name: "DeskPin-v1.2.0.zip", browserDownloadURL: URL(string: "https://evil.example.com/DeskPin-v1.2.0.zip")!),
            ]
        )

        #expect(UpdateEvaluator.evaluate(currentVersion: "1.0.0", release: httpRelease) == nil)
        #expect(UpdateEvaluator.evaluate(currentVersion: "1.0.0", release: evilHostRelease) == nil)
        #expect(UpdateEvaluator.isAllowedGitHubURL(URL(string: "https://objects.githubusercontent.com/abc")!))
        #expect(!UpdateEvaluator.isAllowedGitHubURL(URL(string: "https://githubusercontent.com.evil.com/abc")!))
    }

    @Test func evaluatorIgnoresDraftsPrereleasesAndMissingZipAssets() {
        let zipAsset = GitHubRelease.Asset(
            name: "DeskPin-v1.2.0.zip",
            browserDownloadURL: URL(string: "https://github.com/hinson0/DeskPin/releases/download/v1.2.0/DeskPin-v1.2.0.zip")!
        )
        let html = URL(string: "https://github.com/hinson0/DeskPin/releases/tag/v1.2.0")!

        let draft = GitHubRelease(tagName: "v1.2.0", htmlURL: html, body: nil, draft: true, prerelease: false, assets: [zipAsset])
        let prerelease = GitHubRelease(tagName: "v1.2.0", htmlURL: html, body: nil, draft: false, prerelease: true, assets: [zipAsset])
        let noZip = GitHubRelease(
            tagName: "v1.2.0",
            htmlURL: html,
            body: nil,
            draft: false,
            prerelease: false,
            assets: [.init(name: "source.tar.gz", browserDownloadURL: URL(string: "https://github.com/hinson0/DeskPin/archive/v1.2.0.tar.gz")!)]
        )

        #expect(UpdateEvaluator.evaluate(currentVersion: "1.0.0", release: draft) == nil)
        #expect(UpdateEvaluator.evaluate(currentVersion: "1.0.0", release: prerelease) == nil)
        #expect(UpdateEvaluator.evaluate(currentVersion: "1.0.0", release: noZip) == nil)
    }

    @Test func preflightRejectsTranslocatedAndNonAppBundles() {
        let validURL = URL(string: "https://github.com/hinson0/DeskPin/releases/download/v1.1.0/DeskPin.zip")!

        #expect(throws: UpdateManager.UpdateInstallError.translocated) {
            try UpdateManager.preflightInstallCheck(
                targetAppURL: URL(fileURLWithPath: "/private/var/folders/xx/AppTranslocation/UUID/d/DeskPin.app"),
                downloadURL: validURL
            )
        }
        #expect(throws: UpdateManager.UpdateInstallError.notAppBundle) {
            try UpdateManager.preflightInstallCheck(
                targetAppURL: URL(fileURLWithPath: "/usr/local/bin/DeskPin"),
                downloadURL: validURL
            )
        }
        #expect(throws: UpdateManager.UpdateInstallError.untrustedURL) {
            try UpdateManager.preflightInstallCheck(
                targetAppURL: URL(fileURLWithPath: "/Applications/DeskPin.app"),
                downloadURL: URL(string: "https://evil.example.com/DeskPin.zip")!
            )
        }
    }

    @Test func findAppBundleSupportsTopLevelAndNestedFolder() throws {
        let base = FileManager.default.temporaryDirectory
            .appendingPathComponent("DeskPinFindApp-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: base) }

        let nested = base.appendingPathComponent("DeskPin-v1.1.0/DeskPin.app", isDirectory: true)
        try FileManager.default.createDirectory(at: nested, withIntermediateDirectories: true)

        #expect(UpdateManager.findAppBundle(in: base)?.lastPathComponent == "DeskPin.app")
    }

    @Test func windowsForSpaceSelectsExactSpaceAndUnmigratedLegacyOnly() {
        let windows = [
            WindowRecord(bundleID: "chrome", appName: "Chrome", title: "", indexInApp: 0, displayUUID: "D", frame: .zero, spaceIndex: 1),
            WindowRecord(bundleID: "chrome", appName: "Chrome", title: "", indexInApp: 0, displayUUID: "B", frame: .zero, spaceIndex: 2),
            WindowRecord(bundleID: "legacyOnly", appName: "Legacy", title: "", indexInApp: 0, displayUUID: "D", frame: .zero, spaceIndex: nil),
        ]

        let forSpace1 = RestoreEngine.windowsForSpace(from: windows, spaceIndex: 1)
        #expect(forSpace1.map(\.displayUUID) == ["D", "D"])
        #expect(forSpace1.map(\.bundleID) == ["chrome", "legacyOnly"])

        let forSpace2 = RestoreEngine.windowsForSpace(from: windows, spaceIndex: 2)
        #expect(forSpace2.map(\.displayUUID) == ["B", "D"])
        #expect(forSpace2.map(\.bundleID) == ["chrome", "legacyOnly"])
    }

    @Test func remainingWindowsExcludesHandledApps() {
        let windows = [
            WindowRecord(bundleID: "a", appName: "A", title: "", indexInApp: 0, displayUUID: "D", frame: .zero),
            WindowRecord(bundleID: "b", appName: "B", title: "", indexInApp: 0, displayUUID: "D", frame: .zero),
        ]
        let remaining = RestoreEngine.remainingWindows(from: windows, excludingBundleIDs: ["a"])
        #expect(remaining.map(\.bundleID) == ["b"])
    }

    @Test func updateScriptQuotesPathsAndIncludesCleanupTrap() {
        let script = UpdateManager.buildUpdateScript(
            oldPID: 1234,
            targetAppPath: "/Applications/My 'Desk' App/DeskPin.app",
            stagedAppPath: "/Applications/.staging/DeskPin.new.app",
            backupAppPath: "/Applications/.staging/DeskPin.backup.app",
            stagingDirPath: "/Applications/.staging"
        )
        #expect(script.contains("'/Applications/My '\\''Desk'\\'' App/DeskPin.app'"))
        #expect(script.contains("trap cleanup EXIT"))
        #expect(script.contains("set +e"))
    }
}
