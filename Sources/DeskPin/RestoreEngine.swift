import AppKit
import Foundation

struct LiveWindowDescriptor: Equatable, Hashable, Sendable {
    var bundleID: String
    var appName: String
    var indexInApp: Int
}

struct WindowMatch: Equatable, Sendable {
    var saved: WindowRecord
    var live: LiveWindowDescriptor
}

struct MatchingResult: Equatable, Sendable {
    var matches: [WindowMatch]
    var unmatchedSaved: [WindowRecord]
    var unmatchedLive: [LiveWindowDescriptor]
}

struct RestoreReport: Equatable, Sendable, CustomStringConvertible {
    var restored = 0
    var skipped = 0
    var failed = 0
    var reasons: [String] = []
    /// Which layout was selected; nil when none was.
    var target: Target? = nil
    /// Bundle IDs of saved apps whose windows on the active Space completed restore.
    var handledBundleIDs: Set<String> = []
    /// Desktop Space indices present in the selected layout.
    var savedSpaceIndices: Set<Int> = []
    /// Running regular apps that still have unmigrated (`spaceIndex == nil`) records
    /// (or all active saved apps when Space detection is unavailable).
    var activeLegacyBundleIDs: Set<String> = []

    enum Target: Equatable, Sendable, CustomStringConvertible {
        case laptop
        case multiDisplay

        var description: String {
            switch self {
            case .laptop: "主屏布局"
            case .multiDisplay: "多屏布局"
            }
        }
    }

    /// A layout was selected and its windows were attempted.
    var applied: Bool { target != nil }

    var summary: String {
        let counts = "已恢复 \(restored) 个，跳过 \(skipped) 个，失败 \(failed) 个"
        return target.map { "\(counts)（\($0)）" } ?? counts
    }

    var description: String {
        ([summary] + reasons.map { "- \($0)" }).joined(separator: "\n")
    }
}

enum RestoreTarget: Equatable, Sendable {
    case laptop
    case multiDisplay
    /// Multi-display layout for the current display set, else laptop.
    case connectedDisplays
    /// Automatic restore after the display set changes: the laptop layout when
    /// only the built-in is connected, else the multi-display layout for the
    /// connected displays. Never falls through to the laptop layout while
    /// docked, so docking to an unsaved set does nothing.
    case displayChange
}

extension RestoreTarget {
    init(_ shortcut: ShortcutTarget) {
        switch shortcut {
        case .connectedDisplays: self = .connectedDisplays
        case .laptop: self = .laptop
        case .multiDisplay: self = .multiDisplay
        }
    }
}

/// Outcome of choosing a layout for a restore target. Pure; no AX or NSScreen.
enum RestoreSelection: Equatable, Sendable {
    case laptop(Layout)
    case multiDisplay(key: String, layout: Layout)
    case noLaptopLayout
    case noExternalDisplays
    case noMatchingLayout
}

enum RestoreEngine {
    static func select(
        target: RestoreTarget,
        library: LayoutLibrary,
        configuration: DisplayConfiguration
    ) -> RestoreSelection {
        let laptop: RestoreSelection = library.laptop.map { .laptop($0) } ?? .noLaptopLayout
        func multi() -> RestoreSelection? {
            guard let key = DisplayConfiguration.matchingKey(
                for: configuration,
                in: library.multiDisplay
            ), let layout = library.multiDisplay[key] else { return nil }
            return .multiDisplay(key: key, layout: layout)
        }

        switch target {
        case .laptop:
            return laptop
        case .multiDisplay:
            guard !configuration.isLaptopOnly else { return .noExternalDisplays }
            return multi() ?? .noMatchingLayout
        case .connectedDisplays:
            guard !configuration.isLaptopOnly else { return laptop }
            return multi() ?? laptop
        case .displayChange:
            guard !configuration.isLaptopOnly else { return laptop }
            return multi() ?? .noMatchingLayout
        }
    }

    /// Whether `target` selects a layout at all. The automatic path uses this
    /// to stay silent when nothing applies.
    static func hasLayout(
        for target: RestoreTarget,
        library: LayoutLibrary,
        configuration: DisplayConfiguration
    ) -> Bool {
        switch select(target: target, library: library, configuration: configuration) {
        case .laptop, .multiDisplay:
            return true
        case .noLaptopLayout, .noExternalDisplays, .noMatchingLayout:
            return false
        }
    }

    /// Selects saved windows applicable to `spaceIndex`:
    /// - When `spaceIndex` is known: exact `spaceIndex` records (ignoring `excludingBundleIDs`
    ///   so shared `bundleID`s still restore independently on each Space), plus any
    /// Filters saved windows for the target Space location:
    /// - `.desktop(spaceIndex)`: exact Space records plus unmigrated legacy (`nil`) fallback.
    /// - `.fullscreen`: legacy (`nil`) records only, never mixing numbered Space snapshots.
    /// - `.unavailable`: one canonical snapshot per `bundleID` (`nil` if present, else lowest `spaceIndex`).
    static func windowsForSpace(
        from windows: [WindowRecord],
        spaceLocation: SpaceDetector.SpaceLocation,
        excludingBundleIDs: Set<String> = []
    ) -> [WindowRecord] {
        switch spaceLocation {
        case .desktop(let spaceIndex):
            let exact = windows.filter { $0.spaceIndex == spaceIndex }
            let exactBundleIDs = Set(exact.map(\.bundleID))
            let legacyFallback = windows.filter {
                $0.spaceIndex == nil
                    && !exactBundleIDs.contains($0.bundleID)
                    && !excludingBundleIDs.contains($0.bundleID)
            }
            return exact + legacyFallback

        case .fullscreen:
            return windows.filter {
                $0.spaceIndex == nil && !excludingBundleIDs.contains($0.bundleID)
            }

        case .unavailable:
            let remaining = remainingWindows(from: windows, excludingBundleIDs: excludingBundleIDs)
            var result: [WindowRecord] = []
            for bundleID in orderedUnique(remaining.map(\.bundleID)) {
                let appRecords = remaining.filter { $0.bundleID == bundleID }
                let canonicalSpace: Int? = appRecords.contains(where: { $0.spaceIndex == nil })
                    ? nil
                    : appRecords.compactMap(\.spaceIndex).min()
                result.append(contentsOf: appRecords.filter { $0.spaceIndex == canonicalSpace })
            }
            return result
        }
    }

    /// Convenience wrapper preserved for Space-index callers/tests.
    static func windowsForSpace(
        from windows: [WindowRecord],
        spaceIndex: Int?,
        excludingBundleIDs: Set<String> = []
    ) -> [WindowRecord] {
        windowsForSpace(
            from: windows,
            spaceLocation: spaceIndex.map(SpaceDetector.SpaceLocation.desktop) ?? .unavailable,
            excludingBundleIDs: excludingBundleIDs
        )
    }

    /// Filters `windows` to exclude already-handled apps.
    static func remainingWindows(
        from windows: [WindowRecord],
        excludingBundleIDs: Set<String>
    ) -> [WindowRecord] {
        guard !excludingBundleIDs.isEmpty else { return windows }
        return windows.filter { !excludingBundleIDs.contains($0.bundleID) }
    }

    /// The target the global shortcut and bare `--restore` use.
    @MainActor
    static func shortcutTarget(store: LayoutStore = LayoutStore()) throws -> RestoreTarget {
        let builtIn = DisplayConfiguration.current().builtIn?.info
        let library = try store.load(builtIn: builtIn) ?? LayoutLibrary()
        return RestoreTarget(library.shortcutTarget)
    }

    /// At most one warning per saved display. A display that fell back to a
    /// different kind of display (the built-in) always warns; otherwise a
    /// warning appears only when the resolved size differs. Frames are
    /// applied as-is either way.
    static func sizeWarnings(
        saved: [DisplayInfo],
        resolved: [String: DisplayGeometry]
    ) -> [String] {
        saved.compactMap { info in
            guard let live = resolved[info.uuid] else { return nil }
            let sameKind = (live.info.vendor == info.vendor && live.info.model == info.model)
                || (info.isBuiltIn && live.info.isBuiltIn)
            if live.info.uuid != info.uuid && !sameKind {
                return "显示器「\(info.name)」未连接，其窗口将直接放置到「\(live.info.name)」上（不按比例缩放）。"
            }
            guard !sizesMatch(info.size, live.info.size) else { return nil }
            let onto = live.info.uuid == info.uuid ? "" : "（当前映射到「\(live.info.name)」）"
            return "显示器「\(info.name)」尺寸由 \(format(info.size)) 变为 \(format(live.info.size))\(onto)，将直接按原坐标恢复。"
        }
    }

    /// Pairs nth-saved to nth-live within each bundle ID. Titles are
    /// intentionally absent from this algorithm because they are unstable.
    static func match(
        saved: [WindowRecord],
        live: [LiveWindowDescriptor]
    ) -> MatchingResult {
        let savedIDs = orderedUnique(saved.map(\.bundleID))
        var matches: [WindowMatch] = []
        var unmatchedSaved: [WindowRecord] = []
        var unmatchedLive: [LiveWindowDescriptor] = []

        for bundleID in savedIDs {
            let savedForApp = saved
                .filter { $0.bundleID == bundleID }
                .sorted { $0.indexInApp < $1.indexInApp }
            let liveForApp = live
                .filter { $0.bundleID == bundleID }
                .sorted { $0.indexInApp < $1.indexInApp }
            let pairCount = min(savedForApp.count, liveForApp.count)
            for index in 0..<pairCount {
                matches.append(WindowMatch(
                    saved: savedForApp[index],
                    live: liveForApp[index]
                ))
            }
            unmatchedSaved.append(contentsOf: savedForApp.dropFirst(pairCount))
            unmatchedLive.append(contentsOf: liveForApp.dropFirst(pairCount))
        }

        let savedIDSet = Set(savedIDs)
        unmatchedLive.append(contentsOf: live.filter {
            !savedIDSet.contains($0.bundleID)
        })
        return MatchingResult(
            matches: matches,
            unmatchedSaved: unmatchedSaved,
            unmatchedLive: unmatchedLive
        )
    }

    @MainActor
    static func restore(
        target: RestoreTarget,
        spaceLocation: SpaceDetector.SpaceLocation = .unavailable,
        excludingBundleIDs: Set<String> = [],
        isIncrementalSpaceRestore: Bool = false,
        preloadedConfiguration: DisplayConfiguration? = nil,
        preloadedLibrary: LayoutLibrary? = nil,
        store: LayoutStore = LayoutStore()
    ) -> RestoreReport {
        var report = RestoreReport()
        let configuration = preloadedConfiguration ?? DisplayConfiguration.current()
        let library: LayoutLibrary
        if let preloadedLibrary {
            library = preloadedLibrary
        } else {
            do {
                library = try store.load(builtIn: configuration.builtIn?.info) ?? LayoutLibrary()
            } catch {
                report.failed += 1
                report.reasons.append("无法读取布局文件：\(error.localizedDescription)")
                return report
            }
        }

        let layout: Layout
        switch select(target: target, library: library, configuration: configuration) {
        case .laptop(let selected):
            layout = selected
            report.target = .laptop
        case .multiDisplay(_, let selected):
            layout = selected
            report.target = .multiDisplay
        case .noLaptopLayout:
            report.reasons.append("尚未保存主屏单屏布局。")
            return report
        case .noExternalDisplays:
            report.reasons.append("当前未连接外接显示器。")
            return report
        case .noMatchingLayout:
            report.reasons.append("未找到当前显示器组合对应的已保存布局。")
            return report
        }

        let runningBundleIDs = Set(
            NSWorkspace.shared.runningApplications
                .filter { $0.activationPolicy == .regular && !$0.isTerminated }
                .compactMap(\.bundleIdentifier)
        )
        report.savedSpaceIndices = Set(layout.windows.compactMap(\.spaceIndex))
        let legacyOrAllIDs: Set<String>
        switch spaceLocation {
        case .desktop, .fullscreen:
            legacyOrAllIDs = Set(layout.windows.filter { $0.spaceIndex == nil }.map(\.bundleID))
        case .unavailable:
            legacyOrAllIDs = Set(layout.windows.map(\.bundleID))
        }
        report.activeLegacyBundleIDs = legacyOrAllIDs.intersection(runningBundleIDs)

        let targetWindows = windowsForSpace(
            from: layout.windows,
            spaceLocation: spaceLocation,
            excludingBundleIDs: excludingBundleIDs
        )
        if targetWindows.isEmpty {
            if !isIncrementalSpaceRestore, !layout.windows.isEmpty {
                switch spaceLocation {
                case .desktop(let spaceIndex):
                    report.target = nil
                    report.reasons.append("当前桌面（桌面 \(spaceIndex)）尚未保存布局。")
                case .fullscreen:
                    report.target = nil
                    report.reasons.append("当前处于全屏空间，请切回桌面后再恢复。")
                case .unavailable:
                    break
                }
            }
            return report
        }

        let anchors = configuration.resolveAll(layout.displays)
        if anchors.isEmpty && !layout.displays.isEmpty {
            let selectedLaptop = report.target == .laptop
            report.target = nil
            report.skipped = targetWindows.count
            if selectedLaptop && configuration.builtIn == nil {
                report.reasons.append("主屏布局需要内建屏幕亮起（可能正处于合盖模式），本次跳过恢复。")
            } else {
                report.reasons.append("已保存的显示器均未连接，本次无可恢复目标。")
            }
            return report
        }
        report.reasons.append(contentsOf: sizeWarnings(saved: layout.displays, resolved: anchors))

        let (liveDescriptors, liveWindows) = collectLiveWindows()
        let matching = match(saved: targetWindows, live: liveDescriptors)

        // When restoring incrementally across Spaces, do not penalize apps
        // whose windows live on another Space.
        if !isIncrementalSpaceRestore {
            report.skipped += matching.unmatchedSaved.count
            for record in matching.unmatchedSaved {
                report.reasons.append(
                    "跳过 \(record.appName) 窗口 \(record.indexInApp)：当前桌面未找到对应窗口。"
                )
            }
        }

        var anchored: [AnchoredMatch] = []
        for match in matching.matches {
            if let anchor = anchors[match.saved.displayUUID] {
                anchored.append(AnchoredMatch(match: match, anchor: anchor))
            } else {
                let name = layout.displays
                    .first { $0.uuid == match.saved.displayUUID }?
                    .name ?? match.saved.displayUUID
                report.skipped += 1
                report.reasons.append(
                    "跳过 \(match.saved.appName) 窗口 \(match.saved.indexInApp)：目标显示器「\(name)」未连接。"
                )
            }
        }

        let unmatchedBundleIDs = Set(matching.unmatchedSaved.map(\.bundleID))
        let bundleIDs = orderedUnique(anchored.map { $0.match.saved.bundleID })
        for bundleID in bundleIDs {
            let appMatches = anchored.filter { $0.match.saved.bundleID == bundleID }
            let allMatchedSucceeded = apply(
                appMatches: appMatches,
                liveWindows: liveWindows,
                report: &report
            )
            if allMatchedSucceeded && !unmatchedBundleIDs.contains(bundleID) {
                report.handledBundleIDs.insert(bundleID)
            }
        }
        return report
    }

    @MainActor
    private static func collectLiveWindows() -> ([LiveWindowDescriptor], [LiveWindowDescriptor: AXWindow]) {
        let groups = WindowEnumerator.visibleStandardWindows()
        var liveDescriptors: [LiveWindowDescriptor] = []
        var liveWindows: [LiveWindowDescriptor: AXWindow] = [:]
        for group in groups {
            guard let bundleID = group.app.bundleIdentifier else { continue }
            let appName = group.app.localizedName ?? bundleID
            for (index, window) in group.windows.enumerated() {
                let descriptor = LiveWindowDescriptor(
                    bundleID: bundleID,
                    appName: appName,
                    indexInApp: index
                )
                liveDescriptors.append(descriptor)
                liveWindows[descriptor] = window
            }
        }
        return (liveDescriptors, liveWindows)
    }

    private struct AnchoredMatch {
        var match: WindowMatch
        var anchor: DisplayGeometry
    }

    @MainActor
    private static func apply(
        appMatches: [AnchoredMatch],
        liveWindows: [LiveWindowDescriptor: AXWindow],
        report: inout RestoreReport
    ) -> Bool {
        guard let firstMatch = appMatches.first,
              let firstWindow = liveWindows[firstMatch.match.live] else {
            return false
        }
        let enhancedWasEnabled = firstWindow.enhancedUserInterface == true
        if enhancedWasEnabled {
            firstWindow.enhancedUserInterface = false
        }
        defer {
            if enhancedWasEnabled {
                firstWindow.enhancedUserInterface = true
            }
        }

        var allHandledCleanly = true
        for anchoredMatch in appMatches {
            let match = anchoredMatch.match
            guard let window = liveWindows[match.live] else {
                report.skipped += 1
                report.reasons.append(
                    "跳过 \(match.saved.appName) 窗口 \(match.saved.indexInApp)：窗口已消失。"
                )
                allHandledCleanly = false
                continue
            }
            if window.isFullscreen {
                report.skipped += 1
                report.reasons.append(
                    "跳过 \(match.saved.appName) 窗口 \(match.saved.indexInApp)：处于全屏状态。"
                )
                continue
            }
            let target = Coordinates.axGlobal(
                fromDisplayRelative: match.saved.frame,
                displayAXOrigin: anchoredMatch.anchor.axFrame.origin
            )
            if applyAndVerify(window: window, target: target) {
                report.restored += 1
            } else {
                report.failed += 1
                report.reasons.append(
                    "失败 \(match.saved.appName) 窗口 \(match.saved.indexInApp)：多次重试后位置/大小仍未对齐。"
                )
                allHandledCleanly = false
            }
        }
        return allHandledCleanly
    }

    private static func applyAndVerify(window: AXWindow, target: CGRect) -> Bool {
        let retryDelays: [TimeInterval] = [0, 0.025, 0.100]
        for delay in retryDelays {
            if delay > 0 {
                Thread.sleep(forTimeInterval: delay)
            }
            // This order is intentional. macOS clamps a large window while it is
            // still associated with its old display.
            window.setSize(target.size)
            window.setPosition(target.origin)
            window.setSize(target.size)

            if let actual = window.frame, framesMatch(actual, target, tolerance: 2) {
                return true
            }
        }
        return false
    }

    static func framesMatch(
        _ lhs: CGRect,
        _ rhs: CGRect,
        tolerance: CGFloat
    ) -> Bool {
        abs(lhs.origin.x - rhs.origin.x) <= tolerance
            && abs(lhs.origin.y - rhs.origin.y) <= tolerance
            && abs(lhs.width - rhs.width) <= tolerance
            && abs(lhs.height - rhs.height) <= tolerance
    }

    private static func sizesMatch(_ lhs: CGSize, _ rhs: CGSize) -> Bool {
        abs(lhs.width - rhs.width) < 0.5 && abs(lhs.height - rhs.height) < 0.5
    }

    private static func format(_ size: CGSize) -> String {
        String(format: "%.0f×%.0f", size.width, size.height)
    }

    private static func orderedUnique(_ values: [String]) -> [String] {
        var seen = Set<String>()
        return values.filter { seen.insert($0).inserted }
    }
}
