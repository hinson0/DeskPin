import CoreGraphics
import Foundation
import Testing
@testable import DeskPin

@Suite("Incremental layout merge, removal, and migration")
struct LayoutMergeTests {
    private let docked = DisplayConfiguration(
        displays: [DisplaysTests.builtIn, DisplaysTests.dell]
    )
    private let laptopOnly = DisplayConfiguration(displays: [DisplaysTests.builtIn])

    @Test func mergePreservesAppsFromOtherSpacesAndUpdatesVisibleApps() {
        var library = LayoutLibrary()

        // Space 1 save: One Markdown (2 windows) + Notion (built-in).
        let space1 = Layout(
            savedAt: Date(timeIntervalSince1970: 100),
            displays: docked.displays.map(\.info),
            windows: [
                window("com.coderforart.One-Markdown", "One Markdown", index: 0, display: DisplaysTests.dell.info.uuid),
                window("com.coderforart.One-Markdown", "One Markdown", index: 1, display: DisplaysTests.dell.info.uuid),
                window("notion.id", "Notion", index: 0, display: DisplaysTests.builtIn.info.uuid),
            ]
        )
        _ = library.merge(space1, for: docked)

        // Space 2 save: Chrome + updated Notion (moved) — One Markdown is NOT visible on Space 2.
        let space2 = Layout(
            savedAt: Date(timeIntervalSince1970: 200),
            displays: docked.displays.map(\.info),
            windows: [
                window("com.google.Chrome", "Google Chrome", index: 0, display: DisplaysTests.dell.info.uuid),
                window("notion.id", "Notion", index: 0, display: DisplaysTests.dell.info.uuid),
            ]
        )
        _ = library.merge(space2, for: docked)

        let merged = library.activeLayout(for: docked)
        #expect(merged?.savedAt == Date(timeIntervalSince1970: 200))
        #expect(merged?.windows.count == 4)
        #expect(merged?.windows.filter { $0.bundleID == "com.coderforart.One-Markdown" }.count == 2)
        #expect(merged?.windows.filter { $0.bundleID == "com.google.Chrome" }.count == 1)
        #expect(merged?.windows.first { $0.bundleID == "notion.id" }?.displayUUID == DisplaysTests.dell.info.uuid)
    }

    @Test func mergeReplacesWindowCountWhenSameAppShrinks() {
        var library = LayoutLibrary()
        let initial = Layout(
            savedAt: Date(timeIntervalSince1970: 100),
            displays: docked.displays.map(\.info),
            windows: [
                window("com.coderforart.One-Markdown", "One Markdown", index: 0, display: DisplaysTests.dell.info.uuid),
                window("com.coderforart.One-Markdown", "One Markdown", index: 1, display: DisplaysTests.dell.info.uuid),
                window("com.coderforart.One-Markdown", "One Markdown", index: 2, display: DisplaysTests.dell.info.uuid),
            ]
        )
        _ = library.merge(initial, for: docked)

        let updated = Layout(
            savedAt: Date(timeIntervalSince1970: 200),
            displays: docked.displays.map(\.info),
            windows: [
                window("com.coderforart.One-Markdown", "One Markdown", index: 0, display: DisplaysTests.dell.info.uuid),
            ]
        )
        _ = library.merge(updated, for: docked)

        let remaining = library.activeLayout(for: docked)?.windows ?? []
        #expect(remaining.count == 1)
        #expect(remaining.first?.indexInApp == 0)
    }

    @Test func mergeRemapsPreservedWindowDisplayUUIDWhenExternalUUIDChanges() {
        var oldDell = DisplaysTests.dell.info
        oldDell.uuid = "OLD-DELL-UUID"
        let oldConfig = DisplayConfiguration(displays: [
            DisplaysTests.builtIn,
            DisplayGeometry(info: oldDell, axFrame: DisplaysTests.dell.axFrame),
        ])

        var library = LayoutLibrary()
        _ = library.merge(
            Layout(
                savedAt: Date(timeIntervalSince1970: 100),
                displays: oldConfig.displays.map(\.info),
                windows: [
                    window("com.coderforart.One-Markdown", "One Markdown", index: 0, display: oldDell.uuid),
                ]
            ),
            for: oldConfig
        )

        // Now live display has new Dell UUID; save Chrome on Space 2.
        _ = library.merge(
            Layout(
                savedAt: Date(timeIntervalSince1970: 200),
                displays: docked.displays.map(\.info),
                windows: [
                    window("com.google.Chrome", "Google Chrome", index: 0, display: DisplaysTests.dell.info.uuid),
                ]
            ),
            for: docked
        )

        let merged = library.activeLayout(for: docked)
        #expect(merged?.displays.count == 2)
        let preserved = merged?.windows.first { $0.bundleID == "com.coderforart.One-Markdown" }
        #expect(preserved?.displayUUID == DisplaysTests.dell.info.uuid)

        // Clearing or removing the last app after UUID migration must not resurrect oldConfig's key.
        #expect(library.clearLayout(for: docked) == true)
        #expect(library.activeLayout(for: docked) == nil)
        #expect(library.multiDisplay.isEmpty)
    }

    @Test func removeAppAndClearLayout() {
        var library = LayoutLibrary()
        let layout = Layout(
            savedAt: Date(timeIntervalSince1970: 100),
            displays: docked.displays.map(\.info),
            windows: [
                window("com.coderforart.One-Markdown", "One Markdown", index: 0, display: DisplaysTests.dell.info.uuid),
                window("com.google.Chrome", "Google Chrome", index: 0, display: DisplaysTests.dell.info.uuid),
            ]
        )
        _ = library.merge(layout, for: docked)

        #expect(library.removeApp(bundleID: "missing.app", for: docked) == false)
        #expect(library.removeApp(bundleID: "com.google.Chrome", for: docked) == true)
        #expect(library.activeLayout(for: docked)?.windows.count == 1)

        // Removing the last app cleans up the empty slot.
        #expect(library.removeApp(bundleID: "com.coderforart.One-Markdown", for: docked) == true)
        #expect(library.activeLayout(for: docked) == nil)

        // Clear layout when present vs absent.
        _ = library.merge(layout, for: laptopOnly)
        #expect(library.clearLayout(for: laptopOnly) == true)
        #expect(library.laptop == nil)
        #expect(library.clearLayout(for: laptopOnly) == false)
    }

    @Test func savedAppsSummaryGroupsAndLabelsDisplays() {
        var library = LayoutLibrary()
        let layout = Layout(
            savedAt: Date(timeIntervalSince1970: 100),
            displays: docked.displays.map(\.info),
            windows: [
                window("com.coderforart.One-Markdown", "One Markdown", index: 0, display: DisplaysTests.dell.info.uuid),
                window("com.coderforart.One-Markdown", "One Markdown", index: 1, display: DisplaysTests.dell.info.uuid),
                window("com.microsoft.VSCode", "Code", index: 0, display: DisplaysTests.builtIn.info.uuid),
                window("com.google.Chrome", "Google Chrome", index: 0, display: DisplaysTests.builtIn.info.uuid),
                window("com.google.Chrome", "Google Chrome", index: 1, display: DisplaysTests.dell.info.uuid),
            ]
        )
        _ = library.merge(layout, for: docked)

        let summaries = library.savedApps(for: docked)
        #expect(summaries == [
            SavedAppSummary(bundleID: "com.coderforart.One-Markdown", appName: "One Markdown", windowCount: 2, displaySummary: "副屏"),
            SavedAppSummary(bundleID: "com.microsoft.VSCode", appName: "Code", windowCount: 1, displaySummary: "笔记本"),
            SavedAppSummary(bundleID: "com.google.Chrome", appName: "Google Chrome", windowCount: 2, displaySummary: "主屏+副屏"),
        ])
    }

    @Test func spaceAutoRestoreDefaultsToTrueWhenMissing() throws {
        let json = #"{"version": 2, "shortcutTarget": "connectedDisplays", "multiDisplay": {}}"#
        let decoded = try JSONDecoder().decode(LayoutLibrary.self, from: Data(json.utf8))
        #expect(decoded.autoRestoreOnSpaceChange == true)
    }

    @Test func importsUpstreamRealignLibraryOnFirstLoad() throws {
        let base = FileManager.default.temporaryDirectory
            .appendingPathComponent("DeskPinMigration-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: base) }

        let realignURL = base.appendingPathComponent("Realign/layouts.json")
        let deskpinURL = base.appendingPathComponent("DeskPin/layouts.json")

        let sourceStore = LayoutStore(fileURL: realignURL)
        let sourceLibrary = LayoutLibrary(
            multiDisplay: [
                docked.fingerprint: Layout(
                    savedAt: Date(timeIntervalSince1970: 1_786_000_000),
                    displays: docked.displays.map(\.info),
                    windows: [
                        window("com.coderforart.One-Markdown", "One Markdown", index: 0, display: DisplaysTests.dell.info.uuid),
                    ]
                ),
            ],
            autoRestore: true,
            autoRestoreOnSpaceChange: true
        )
        try sourceStore.save(sourceLibrary)

        let deskpinStore = LayoutStore(fileURL: deskpinURL, realignMigrationURL: realignURL)
        let loaded = try deskpinStore.load(builtIn: DisplaysTests.builtIn.info)
        #expect(loaded == sourceLibrary)
        #expect(FileManager.default.fileExists(atPath: deskpinURL.path))
        #expect(FileManager.default.fileExists(atPath: realignURL.path))
    }

    private func window(
        _ bundleID: String,
        _ appName: String,
        index: Int,
        display: String
    ) -> WindowRecord {
        WindowRecord(
            bundleID: bundleID,
            appName: appName,
            title: appName,
            indexInApp: index,
            displayUUID: display,
            frame: CGRect(x: 0, y: 0, width: 1000, height: 800)
        )
    }
}
