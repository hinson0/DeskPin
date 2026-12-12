import Foundation
import Testing
@testable import DeskPin

@Suite("Update version evaluation")
struct UpdateManagerTests {
    @Test func semVerComparisonHandlesPrefixesAndPrereleases() {
        #expect(SemVer("v1.0.1")! > SemVer("1.0.0")!)
        #expect(SemVer("V1.2.0")! > SemVer("1.1.9")!)
        #expect(SemVer("1.2")! == SemVer("1.2.0")!)
        #expect(SemVer("1.0.0-beta.1")! < SemVer("1.0.0")!)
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

        // Same or older version returns nil.
        #expect(UpdateEvaluator.evaluate(currentVersion: "1.1.0", release: release) == nil)
        #expect(UpdateEvaluator.evaluate(currentVersion: "1.2.0", release: release) == nil)
    }

    @Test func evaluatorIgnoresDraftsPrereleasesAndMissingZipAssets() {
        let zipAsset = GitHubRelease.Asset(
            name: "DeskPin-v1.2.0.zip",
            browserDownloadURL: URL(string: "https://example.com/DeskPin-v1.2.0.zip")!
        )
        let html = URL(string: "https://example.com/release")!

        let draft = GitHubRelease(
            tagName: "v1.2.0",
            htmlURL: html,
            body: nil,
            draft: true,
            prerelease: false,
            assets: [zipAsset]
        )
        let prerelease = GitHubRelease(
            tagName: "v1.2.0",
            htmlURL: html,
            body: nil,
            draft: false,
            prerelease: true,
            assets: [zipAsset]
        )
        let noZip = GitHubRelease(
            tagName: "v1.2.0",
            htmlURL: html,
            body: nil,
            draft: false,
            prerelease: false,
            assets: [
                .init(name: "source.tar.gz", browserDownloadURL: URL(string: "https://example.com/src.tar.gz")!),
            ]
        )

        #expect(UpdateEvaluator.evaluate(currentVersion: "1.0.0", release: draft) == nil)
        #expect(UpdateEvaluator.evaluate(currentVersion: "1.0.0", release: prerelease) == nil)
        #expect(UpdateEvaluator.evaluate(currentVersion: "1.0.0", release: noZip) == nil)
    }
}
