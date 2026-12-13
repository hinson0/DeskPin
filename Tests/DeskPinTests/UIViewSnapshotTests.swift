import AppKit
import CoreGraphics
import Foundation
import SwiftUI
import Testing
@testable import DeskPin

@Suite("DeskPin UI view model and snapshots")
struct UIViewSnapshotTests {
    @MainActor
    @Test func viewModelGroupsExternalBeforeBuiltInAndIncludesCurrentSpace() {
        let builtIn = DisplayInfo(
            uuid: "BUILTIN-UUID",
            name: "Built-in Retina Display",
            vendor: 1552,
            model: 41038,
            isBuiltIn: true,
            size: CGSize(width: 1512, height: 982)
        )
        let external = DisplayInfo(
            uuid: "EXT-UUID",
            name: "24E10W1G5",
            vendor: 1507,
            model: 9232,
            isBuiltIn: false,
            size: CGSize(width: 1920, height: 1080)
        )
        let config = DisplayConfiguration(displays: [
            DisplayGeometry(info: builtIn, axFrame: CGRect(origin: .zero, size: builtIn.size)),
            DisplayGeometry(info: external, axFrame: CGRect(x: 0, y: -1080, width: 1920, height: 1080)),
        ])

        let layout = Layout(
            savedAt: Date(timeIntervalSince1970: 1_797_129_517),
            displays: [builtIn, external],
            windows: [
                WindowRecord(
                    bundleID: "com.google.Chrome",
                    appName: "Google Chrome",
                    title: "GitLab",
                    indexInApp: 0,
                    displayUUID: external.uuid,
                    frame: CGRect(x: 0, y: 0, width: 1920, height: 1080),
                    spaceIndex: 2
                ),
                WindowRecord(
                    bundleID: "com.openai.codex",
                    appName: "ChatGPT",
                    title: "ChatGPT",
                    indexInApp: 0,
                    displayUUID: external.uuid,
                    frame: CGRect(x: 60, y: 40, width: 1800, height: 980),
                    spaceIndex: 2
                ),
                WindowRecord(
                    bundleID: "com.electron.dockerdesktop",
                    appName: "Docker Desktop",
                    title: "Containers",
                    indexInApp: 0,
                    displayUUID: external.uuid,
                    frame: CGRect(x: 325, y: 53, width: 1270, height: 720),
                    spaceIndex: 2
                ),
                WindowRecord(
                    bundleID: "com.google.antigravity",
                    appName: "Antigravity",
                    title: "DeskPin",
                    indexInApp: 0,
                    displayUUID: builtIn.uuid,
                    frame: CGRect(x: 0, y: 33, width: 1512, height: 859),
                    spaceIndex: 2
                ),
                WindowRecord(
                    bundleID: "com.microsoft.VSCode",
                    appName: "Code",
                    title: "ops3",
                    indexInApp: 0,
                    displayUUID: builtIn.uuid,
                    frame: CGRect(x: 0, y: 33, width: 1512, height: 859),
                    spaceIndex: 2
                ),
                WindowRecord(
                    bundleID: "com.superlogical.rex",
                    appName: "Rex",
                    title: "zsh",
                    indexInApp: 0,
                    displayUUID: builtIn.uuid,
                    frame: CGRect(x: 0, y: 33, width: 1512, height: 859),
                    spaceIndex: 2
                ),
                WindowRecord(
                    bundleID: "com.navicat.NavicatPremiumLite",
                    appName: "Navicat Premium Lite",
                    title: "Navicat",
                    indexInApp: 0,
                    displayUUID: builtIn.uuid,
                    frame: CGRect(x: 0, y: 33, width: 1512, height: 859),
                    spaceIndex: 2
                ),
            ]
        )

        let library = LayoutLibrary(
            shortcutTarget: .connectedDisplays,
            multiDisplay: [config.fingerprint: layout],
            autoRestore: true,
            autoRestoreOnSpaceChange: true
        )

        let vm = DeskPinViewModel()
        vm.applySnapshot(
            trusted: true,
            configuration: config,
            library: library,
            loadError: nil,
            currentSpaceIndex: 1,
            loginItemEnabled: true,
            updateState: .upToDate,
            currentVersion: "1.1.0",
            preferCurrentSpace: true
        )

        #expect(vm.availableSpaceIndices == [1, 2])
        #expect(vm.selectedTab == .space(1))
        #expect(vm.savedAppCount(in: 1) == 0)
        #expect(vm.savedAppCount(in: 2) == 7)

        let sections = vm.appSections(for: 2)
        #expect(sections.count == 2)
        #expect(sections[0].bucket == .external)
        #expect(sections[0].apps.count == 3)
        #expect(sections[1].bucket == .builtIn)
        #expect(sections[1].apps.count == 4)

        if let outDir = ProcessInfo.processInfo.environment["DESKPIN_CAPTURE_REVIEW_DIR"],
           !outDir.isEmpty {
            let dirURL = URL(fileURLWithPath: outDir, isDirectory: true)
            try? FileManager.default.createDirectory(at: dirURL, withIntermediateDirectories: true)

            // 1. Light mode: Space 2 populated + highlighted app
            vm.selectedTab = .space(2)
            vm.highlightedBundleID = "com.google.antigravity"
            renderSnapshot(viewModel: vm, appearance: .aqua, to: dirURL.appendingPathComponent("desktop.png"))

            // 2. Dark mode: Space 2 populated
            renderSnapshot(viewModel: vm, appearance: .darkAqua, to: dirURL.appendingPathComponent("desktop-dark.png"))

            // 3. Empty state: Space 1 (current space, not yet saved)
            vm.selectedTab = .space(1)
            vm.highlightedBundleID = nil
            renderSnapshot(viewModel: vm, appearance: .aqua, to: dirURL.appendingPathComponent("empty-space.png"))

            // 4. Settings view
            vm.selectedTab = .settings
            renderSnapshot(viewModel: vm, appearance: .aqua, to: dirURL.appendingPathComponent("settings.png"))
        }
    }

    @MainActor
    @Test func mainWindowControllerLocksSizeAcrossTabSwitchesAndAppliesAppearance() {
        let vm = DeskPinViewModel()
        vm.applySnapshot(
            trusted: true,
            configuration: DisplayConfiguration(displays: []),
            library: LayoutLibrary(),
            loadError: nil,
            currentSpaceIndex: 1,
            loginItemEnabled: false,
            updateState: .idle,
            currentVersion: "1.1.0",
            preferCurrentSpace: true
        )

        let controller = MainWindowController(viewModel: vm, onDidBecomeKey: {})
        guard let window = controller.window else {
            Issue.record("MainWindowController did not create an NSWindow")
            return
        }
        let hostingController = window.contentViewController as? NSHostingController<DeskPinMainView>
        #expect(hostingController?.sizingOptions == [])

        window.layoutIfNeeded()
        let initialSize = window.frame.size
        #expect(window.contentView?.frame.size == NSSize(width: 860, height: 568))

        for tab in [
            DeskPinViewModel.MainTab.space(1),
            .space(2),
            .settings,
            .space(1),
        ] {
            vm.selectedTab = tab
            window.layoutIfNeeded()
            #expect(window.frame.size == initialSize)
        }

        controller.applyAppearance(.light)
        #expect(window.appearance?.name == .aqua)

        controller.applyAppearance(.dark)
        #expect(window.appearance?.name == .darkAqua)

        controller.applyAppearance(.system)
        #expect(window.appearance == nil)
    }

    @MainActor
    private func renderSnapshot(
        viewModel: DeskPinViewModel,
        appearance: NSAppearance.Name,
        to url: URL
    ) {
        let size = NSSize(width: 860, height: 568)
        let hosting = NSHostingView(rootView: DeskPinMainView(viewModel: viewModel))
        hosting.appearance = NSAppearance(named: appearance)
        hosting.frame = NSRect(origin: .zero, size: size)
        hosting.layoutSubtreeIfNeeded()

        guard let rep = hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds) else {
            return
        }
        NSAppearance(named: appearance)?.performAsCurrentDrawingAppearance {
            hosting.cacheDisplay(in: hosting.bounds, to: rep)
        }
        guard let png = rep.representation(using: .png, properties: [:]) else { return }
        try? png.write(to: url)
    }
}
