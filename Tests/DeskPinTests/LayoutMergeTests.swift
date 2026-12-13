import CoreGraphics
import Foundation
import Testing
@testable import DeskPin

@Suite("Per-space snapshots, grouped display, removal, and migration")
struct LayoutMergeTests {
    private let docked = DisplayConfiguration(
        displays: [DisplaysTests.builtIn, DisplaysTests.dell]
    )
    private let laptopOnly = DisplayConfiguration(displays: [DisplaysTests.builtIn])

    @Test func perSpaceSnapshotsKeepSameBundleIDIndependentAcrossSpaces() {
        var library = LayoutLibrary()

        let space1 = Layout(
            savedAt: Date(timeIntervalSince1970: 100),
            displays: docked.displays.map(\.info),
            windows: [
                window("com.google.Chrome", "Google Chrome", index: 0, display: DisplaysTests.dell.info.uuid),
                window("com.coderforart.One-Markdown", "One Markdown", index: 0, display: DisplaysTests.dell.info.uuid),
            ]
        )
        _ = library.merge(space1, spaceIndex: 1, for: docked)

        let space2 = Layout(
            savedAt: Date(timeIntervalSince1970: 200),
            displays: docked.displays.map(\.info),
            windows: [
                window("com.google.Chrome", "Google Chrome", index: 0, display: DisplaysTests.builtIn.info.uuid),
                window("com.microsoft.VSCode", "Code", index: 0, display: DisplaysTests.builtIn.info.uuid),
            ]
        )
        _ = library.merge(space2, spaceIndex: 2, for: docked)

        let saved = library.activeLayout(for: docked)!
        let s1Chrome = saved.windows.filter { $0.bundleID == "com.google.Chrome" && $0.spaceIndex == 1 }
        let s2Chrome = saved.windows.filter { $0.bundleID == "com.google.Chrome" && $0.spaceIndex == 2 }
        #expect(s1Chrome.first?.displayUUID == DisplaysTests.dell.info.uuid)
        #expect(s2Chrome.first?.displayUUID == DisplaysTests.builtIn.info.uuid)

        // Re-saving Space 1 replaces Space 1 only (removes One Markdown if closed) without touching Space 2.
        let space1Updated = Layout(
            savedAt: Date(timeIntervalSince1970: 300),
            displays: docked.displays.map(\.info),
            windows: [
                window("com.google.Chrome", "Google Chrome", index: 0, display: DisplaysTests.dell.info.uuid),
            ]
        )
        _ = library.merge(space1Updated, spaceIndex: 1, for: docked)

        let afterUpdate = library.activeLayout(for: docked)!
        #expect(afterUpdate.windows.filter { $0.spaceIndex == 1 }.map(\.bundleID) == ["com.google.Chrome"])
        #expect(afterUpdate.windows.filter { $0.spaceIndex == 2 }.count == 2)
    }

    @Test func savingWithSpaceIndexMigratesCapturedLegacyAppsAndKeepsOthers() {
        var library = LayoutLibrary()
        let legacy = Layout(
            savedAt: Date(timeIntervalSince1970: 50),
            displays: docked.displays.map(\.info),
            windows: [
                window("com.coderforart.One-Markdown", "One Markdown", index: 0, display: DisplaysTests.dell.info.uuid),
                window("com.microsoft.VSCode", "Code", index: 0, display: DisplaysTests.builtIn.info.uuid),
            ]
        )
        _ = library.store(legacy, for: docked)

        let space1 = Layout(
            savedAt: Date(timeIntervalSince1970: 100),
            displays: docked.displays.map(\.info),
            windows: [
                window("com.coderforart.One-Markdown", "One Markdown", index: 0, display: DisplaysTests.dell.info.uuid),
            ]
        )
        _ = library.merge(space1, spaceIndex: 1, for: docked)

        let windows = library.activeLayout(for: docked)!.windows
        #expect(windows.filter { $0.bundleID == "com.coderforart.One-Markdown" }.map(\.spaceIndex) == [1])
        #expect(windows.filter { $0.bundleID == "com.microsoft.VSCode" }.map(\.spaceIndex) == [nil])
    }

    @Test func fallbackMergeWhenSpaceIndexNilPreservesPerSpaceSnapshots() {
        var library = LayoutLibrary()
        let space1 = Layout(
            savedAt: Date(timeIntervalSince1970: 100),
            displays: docked.displays.map(\.info),
            windows: [
                window("com.google.Chrome", "Google Chrome", index: 0, display: DisplaysTests.dell.info.uuid),
            ]
        )
        _ = library.merge(space1, spaceIndex: 1, for: docked)

        let fallbackSave = Layout(
            savedAt: Date(timeIntervalSince1970: 200),
            displays: docked.displays.map(\.info),
            windows: [
                window("com.google.Chrome", "Google Chrome", index: 0, display: DisplaysTests.builtIn.info.uuid),
            ]
        )
        _ = library.merge(fallbackSave, spaceIndex: nil, for: docked)

        let windows = library.activeLayout(for: docked)?.windows ?? []
        #expect(windows.count == 2)
        #expect(windows.contains { $0.spaceIndex == 1 && $0.displayUUID == DisplaysTests.dell.info.uuid })
        #expect(windows.contains { $0.spaceIndex == nil && $0.displayUUID == DisplaysTests.builtIn.info.uuid })

        // Saving an empty capture on the only space removes the slot rather than storing windows: [].
        _ = library.merge(
            Layout(savedAt: Date(timeIntervalSince1970: 300), displays: docked.displays.map(\.info), windows: []),
            spaceIndex: 1,
            for: docked
        )
        #expect(library.activeLayout(for: docked)?.windows.count == 1)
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
            spaceIndex: 1,
            for: oldConfig
        )

        _ = library.merge(
            Layout(
                savedAt: Date(timeIntervalSince1970: 200),
                displays: docked.displays.map(\.info),
                windows: [
                    window("com.google.Chrome", "Google Chrome", index: 0, display: DisplaysTests.dell.info.uuid),
                ]
            ),
            spaceIndex: 2,
            for: docked
        )

        let merged = library.activeLayout(for: docked)
        #expect(merged?.displays.count == 2)
        let preserved = merged?.windows.first { $0.bundleID == "com.coderforart.One-Markdown" }
        #expect(preserved?.displayUUID == DisplaysTests.dell.info.uuid)

        #expect(library.clearLayout(for: docked) == true)
        #expect(library.activeLayout(for: docked) == nil)
        #expect(library.multiDisplay.isEmpty)
    }

    @Test func removeAppScopedToSpaceAndClearSpace() {
        var library = LayoutLibrary()
        _ = library.merge(
            Layout(
                savedAt: Date(timeIntervalSince1970: 100),
                displays: docked.displays.map(\.info),
                windows: [
                    window("com.google.Chrome", "Google Chrome", index: 0, display: DisplaysTests.dell.info.uuid),
                    window("com.coderforart.One-Markdown", "One Markdown", index: 0, display: DisplaysTests.dell.info.uuid),
                ]
            ),
            spaceIndex: 1,
            for: docked
        )
        _ = library.merge(
            Layout(
                savedAt: Date(timeIntervalSince1970: 200),
                displays: docked.displays.map(\.info),
                windows: [
                    window("com.google.Chrome", "Google Chrome", index: 0, display: DisplaysTests.builtIn.info.uuid),
                ]
            ),
            spaceIndex: 2,
            for: docked
        )

        // Removing Chrome from Space 2 keeps Space 1 Chrome intact.
        #expect(library.removeApp(bundleID: "com.google.Chrome", spaceIndex: 2, for: docked) == true)
        let remaining = library.activeLayout(for: docked)!.windows
        #expect(remaining.count == 2)
        #expect(remaining.allSatisfy { $0.spaceIndex == 1 })

        // Clearing Space 1 removes remaining records and cleans up slot.
        #expect(library.clearSpace(1, for: docked) == true)
        #expect(library.activeLayout(for: docked) == nil)

        // Clear laptop layout.
        _ = library.merge(
            Layout(
                savedAt: Date(timeIntervalSince1970: 300),
                displays: laptopOnly.displays.map(\.info),
                windows: [window("com.apple.Safari", "Safari", index: 0, display: DisplaysTests.builtIn.info.uuid)]
            ),
            spaceIndex: 1,
            for: laptopOnly
        )
        #expect(library.clearLayout(for: laptopOnly) == true)
        #expect(library.laptop == nil)
    }

    @Test func savedAppGroupsOrderBySpaceAndExternalBeforePrimaryOmittingLegacyNil() {
        var library = LayoutLibrary()
        let legacy = Layout(
            savedAt: Date(timeIntervalSince1970: 50),
            displays: docked.displays.map(\.info),
            windows: [
                window("com.apple.Preview", "Preview", index: 0, display: "MISSING-DISPLAY-UUID"),
            ]
        )
        _ = library.store(legacy, for: docked)

        let space2 = Layout(
            savedAt: Date(timeIntervalSince1970: 100),
            displays: docked.displays.map(\.info),
            windows: [
                window("com.microsoft.VSCode", "Code", index: 0, display: DisplaysTests.builtIn.info.uuid),
                window("com.electron.dockerdesktop", "Docker Desktop", index: 0, display: DisplaysTests.dell.info.uuid),
            ]
        )
        _ = library.merge(space2, spaceIndex: 2, for: docked)

        let space1 = Layout(
            savedAt: Date(timeIntervalSince1970: 200),
            displays: docked.displays.map(\.info),
            windows: [
                window("notion.id", "Notion", index: 0, display: DisplaysTests.builtIn.info.uuid),
                window("com.google.Chrome", "Google Chrome", index: 0, display: DisplaysTests.builtIn.info.uuid),
                window("com.google.Chrome", "Google Chrome", index: 1, display: DisplaysTests.dell.info.uuid),
                window("com.coderforart.One-Markdown", "One Markdown", index: 0, display: DisplaysTests.dell.info.uuid),
                window("com.coderforart.One-Markdown", "One Markdown", index: 1, display: DisplaysTests.dell.info.uuid),
            ]
        )
        _ = library.merge(space1, spaceIndex: 1, for: docked)

        let groups = library.savedAppGroups(for: docked)
        #expect(groups.map(\.spaceIndex) == [1, 2])

        // Space 1 sorted: 副屏 (One Markdown) -> 主屏+副屏 (Chrome) -> 主屏 (Notion)
        #expect(groups[0].apps == [
            SavedAppSummary(bundleID: "com.coderforart.One-Markdown", appName: "One Markdown", windowCount: 2, displaySummary: "副屏", spaceIndex: 1),
            SavedAppSummary(bundleID: "com.google.Chrome", appName: "Google Chrome", windowCount: 2, displaySummary: "主屏+副屏", spaceIndex: 1),
            SavedAppSummary(bundleID: "notion.id", appName: "Notion", windowCount: 1, displaySummary: "主屏", spaceIndex: 1),
        ])

        // Space 2 sorted: 副屏 (Docker) -> 主屏 (Code)
        #expect(groups[1].apps == [
            SavedAppSummary(bundleID: "com.electron.dockerdesktop", appName: "Docker Desktop", windowCount: 1, displaySummary: "副屏", spaceIndex: 2),
            SavedAppSummary(bundleID: "com.microsoft.VSCode", appName: "Code", windowCount: 1, displaySummary: "主屏", spaceIndex: 2),
        ])
    }

    @Test func pruneUnattributedRecordsRemovesLegacyNilEntriesAndEmptySlots() {
        var library = LayoutLibrary(
            laptop: Layout(
                savedAt: Date(timeIntervalSince1970: 10),
                displays: [DisplaysTests.builtIn.info],
                windows: [
                    window("com.apple.Safari", "Safari", index: 0, display: DisplaysTests.builtIn.info.uuid),
                ]
            ),
            multiDisplay: [
                docked.fingerprint: Layout(
                    savedAt: Date(timeIntervalSince1970: 20),
                    displays: docked.displays.map(\.info),
                    windows: [
                        window("com.tencent.xinWeChat", "微信", index: 0, display: DisplaysTests.builtIn.info.uuid),
                        WindowRecord(
                            bundleID: "com.google.Chrome",
                            appName: "Google Chrome",
                            title: "Chrome",
                            indexInApp: 0,
                            displayUUID: DisplaysTests.dell.info.uuid,
                            frame: CGRect(x: 0, y: 0, width: 1000, height: 800),
                            spaceIndex: 2
                        ),
                    ]
                ),
            ]
        )

        #expect(library.pruneUnattributedRecords() == true)
        #expect(library.laptop == nil)
        #expect(library.activeLayout(for: docked)?.windows.count == 1)
        #expect(library.activeLayout(for: docked)?.windows.first?.spaceIndex == 2)
        #expect(library.pruneUnattributedRecords() == false)
    }

    @Test func spaceAutoRestoreDefaultsToTrueWhenMissing() throws {
        let json = #"{"version": 2, "shortcutTarget": "connectedDisplays", "multiDisplay": {}}"#
        let decoded = try JSONDecoder().decode(LayoutLibrary.self, from: Data(json.utf8))
        #expect(decoded.autoRestoreOnSpaceChange == true)
    }

    @Test func decodesLegacyV100LayoutsWithoutSpaceIndex() throws {
        let v100JSON = """
        {
          "version": 2,
          "shortcutTarget": "connectedDisplays",
          "autoRestore": true,
          "laptop": {
            "savedAt": 0,
            "displays": [
              {
                "uuid": "BUILT-IN",
                "name": "Built-in Display",
                "vendor": 1,
                "model": 2,
                "isBuiltIn": true,
                "size": [1512, 982]
              }
            ],
            "windows": [
              {
                "bundleID": "com.google.Chrome",
                "appName": "Google Chrome",
                "title": "Tab",
                "indexInApp": 0,
                "displayUUID": "BUILT-IN",
                "frame": [[0, 25], [1200, 900]]
              }
            ]
          },
          "multiDisplay": {}
        }
        """
        let decoded = try JSONDecoder().decode(LayoutLibrary.self, from: Data(v100JSON.utf8))
        #expect(decoded.laptop?.windows.count == 1)
        #expect(decoded.laptop?.windows.first?.spaceIndex == nil)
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
                        WindowRecord(
                            bundleID: "com.coderforart.One-Markdown",
                            appName: "One Markdown",
                            title: "One Markdown",
                            indexInApp: 0,
                            displayUUID: DisplaysTests.dell.info.uuid,
                            frame: CGRect(x: 0, y: 0, width: 1000, height: 800),
                            spaceIndex: 1
                        ),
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

    @Test func appearancePreferenceDefaultsRoundTripsAndFallsBackGracefully() throws {
        let defaultLibrary = LayoutLibrary()
        #expect(defaultLibrary.appearance == .system)

        let encoder = JSONEncoder()
        let decoder = JSONDecoder()

        for appearance in [AppAppearance.light, AppAppearance.dark] {
            var library = LayoutLibrary()
            library.appearance = appearance
            let data = try encoder.encode(library)
            let decoded = try decoder.decode(LayoutLibrary.self, from: data)
            #expect(decoded.appearance == appearance)
        }

        let missingJSON = Data(#"{"version":2,"multiDisplay":{}}"#.utf8)
        let decodedMissing = try decoder.decode(LayoutLibrary.self, from: missingJSON)
        #expect(decodedMissing.appearance == .system)

        let unknownJSON = Data(#"{"version":2,"appearance":"neon","multiDisplay":{}}"#.utf8)
        let decodedUnknown = try decoder.decode(LayoutLibrary.self, from: unknownJSON)
        #expect(decodedUnknown.appearance == .system)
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
