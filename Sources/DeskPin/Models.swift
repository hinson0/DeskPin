import Foundation

/// Identity and size of one display, as recorded in a saved layout.
struct DisplayInfo: Codable, Equatable, Hashable, Sendable {
    /// `CGDisplayCreateUUIDFromDisplayID`, string form.
    var uuid: String
    /// `NSScreen.localizedName`; display only, never used for matching.
    var name: String
    var vendor: UInt32
    var model: UInt32
    var isBuiltIn: Bool
    /// Points.
    var size: CGSize
}

struct WindowRecord: Codable, Equatable, Sendable {
    var bundleID: String
    var appName: String
    var title: String
    var indexInApp: Int
    /// Anchor display: a `DisplayInfo.uuid` in the owning `Layout.displays`.
    var displayUUID: String
    /// Anchor-display-relative, top-left-origin coordinates in points.
    var frame: CGRect
    /// 1-based desktop Space index when captured, or `nil` for legacy/unknown Space.
    var spaceIndex: Int? = nil
}

struct Layout: Codable, Equatable, Sendable {
    var savedAt: Date
    var displays: [DisplayInfo]
    var windows: [WindowRecord]
}

struct SavedAppSummary: Equatable, Sendable {
    var bundleID: String
    var appName: String
    var windowCount: Int
    var displaySummary: String
    var spaceIndex: Int? = nil
}

struct SavedSpaceGroup: Equatable, Sendable {
    var spaceIndex: Int?
    var apps: [SavedAppSummary]
}

enum ShortcutTarget: String, Codable, Sendable {
    /// Multi-display layout for the current display set, else laptop.
    case connectedDisplays
    case laptop
    case multiDisplay
}

enum AppAppearance: String, Codable, CaseIterable, Equatable, Sendable {
    case system
    case light
    case dark

    var displayName: String {
        switch self {
        case .system: "跟随系统"
        case .light: "浅色"
        case .dark: "深色"
        }
    }

    var symbolName: String {
        switch self {
        case .system: "circle.lefthalf.filled"
        case .light: "sun.max.fill"
        case .dark: "moon.fill"
        }
    }

    var next: AppAppearance {
        switch self {
        case .system: .light
        case .light: .dark
        case .dark: .system
        }
    }
}

struct LayoutLibrary: Codable, Equatable, Sendable {
    /// The newest library format this binary reads and writes.
    static let currentVersion = 2

    var version: Int = currentVersion
    var shortcutTarget: ShortcutTarget = .connectedDisplays
    var appearance: AppAppearance = .system
    var laptop: Layout?
    /// Keyed by `DisplayConfiguration.fingerprint`.
    var multiDisplay: [String: Layout] = [:]
    /// Restore automatically when the connected display set changes.
    var autoRestore: Bool = false
    /// Restore unrestored spaces/apps once per cycle when switching macOS Spaces.
    var autoRestoreOnSpaceChange: Bool = true
}

/// Where a save landed in the library.
enum SaveSlot: Equatable, Sendable {
    case laptop
    case multiDisplay(externalCount: Int)
}

extension LayoutLibrary {
    /// Returns the saved layout matching `configuration` (laptop when built-in only,
    /// else exact fingerprint or hardware signature fallback).
    func activeLayout(for configuration: DisplayConfiguration) -> Layout? {
        guard let key = activeMultiDisplayKey(for: configuration) else {
            return configuration.isLaptopOnly ? laptop : nil
        }
        return multiDisplay[key]
    }

    /// Stores `layout` in the laptop slot when only the built-in is connected,
    /// else under the live fingerprint.
    mutating func store(_ layout: Layout, for configuration: DisplayConfiguration) -> SaveSlot {
        if configuration.isLaptopOnly {
            laptop = layout
            return .laptop
        }
        multiDisplay[configuration.fingerprint] = layout
        return .multiDisplay(externalCount: configuration.externalCount)
    }

    /// Saves `layout` into the active display configuration slot:
    /// - When `spaceIndex` is known: replaces only `spaceIndex`'s snapshot (removing
    ///   apps closed on that Space and migrating captured apps out of legacy `nil`
    ///   records) while leaving every other Space untouched.
    /// - When `spaceIndex` is nil (fallback): merges only among `spaceIndex == nil`
    ///   records by `bundleID`, preserving existing per-Space snapshots intact.
    @discardableResult
    mutating func merge(
        _ layout: Layout,
        spaceIndex: Int? = nil,
        for configuration: DisplayConfiguration
    ) -> SaveSlot {
        let stampedWindows: [WindowRecord] = layout.windows.map { record in
            var copy = record
            if let spaceIndex {
                copy.spaceIndex = spaceIndex
            }
            return copy
        }
        let stampedLayout = Layout(
            savedAt: layout.savedAt,
            displays: layout.displays,
            windows: stampedWindows
        )

        guard let existing = activeLayout(for: configuration) else {
            if stampedLayout.windows.isEmpty {
                return configuration.isLaptopOnly
                    ? .laptop
                    : .multiDisplay(externalCount: configuration.externalCount)
            }
            return store(stampedLayout, for: configuration)
        }

        let capturedBundleIDs = Set(stampedWindows.map(\.bundleID))
        let resolvedDisplays = configuration.resolveAll(existing.displays)

        let preservedWindows: [WindowRecord] = existing.windows.compactMap { record in
            if let spaceIndex {
                if let recordSpace = record.spaceIndex {
                    guard recordSpace != spaceIndex else { return nil }
                } else if capturedBundleIDs.contains(record.bundleID) {
                    return nil
                }
            } else if record.spaceIndex == nil && capturedBundleIDs.contains(record.bundleID) {
                return nil
            }

            var copy = record
            if let liveDisplay = resolvedDisplays[record.displayUUID] {
                copy.displayUUID = liveDisplay.info.uuid
            }
            return copy
        }

        let combinedWindows = preservedWindows + stampedWindows
        if let oldKey = activeMultiDisplayKey(for: configuration),
           oldKey != configuration.fingerprint {
            multiDisplay.removeValue(forKey: oldKey)
        }

        if combinedWindows.isEmpty {
            if configuration.isLaptopOnly {
                laptop = nil
                return .laptop
            }
            multiDisplay.removeValue(forKey: configuration.fingerprint)
            return .multiDisplay(externalCount: configuration.externalCount)
        }

        var mergedDisplays = stampedLayout.displays
        var knownDisplayUUIDs = Set(mergedDisplays.map(\.uuid))
        for record in preservedWindows where !knownDisplayUUIDs.contains(record.displayUUID) {
            if let oldDisplay = existing.displays.first(where: { $0.uuid == record.displayUUID }) {
                mergedDisplays.append(oldDisplay)
                knownDisplayUUIDs.insert(oldDisplay.uuid)
            }
        }

        let merged = Layout(
            savedAt: stampedLayout.savedAt,
            displays: mergedDisplays,
            windows: combinedWindows
        )
        return store(merged, for: configuration)
    }

    /// Removes saved window records for `(bundleID, spaceIndex)` from the active slot.
    /// Cleans up the slot if empty.
    @discardableResult
    mutating func removeApp(
        bundleID: String,
        spaceIndex: Int? = nil,
        for configuration: DisplayConfiguration
    ) -> Bool {
        mutateActiveLayout(for: configuration) { layout in
            let matches: (WindowRecord) -> Bool = {
                $0.bundleID == bundleID && $0.spaceIndex == spaceIndex
            }
            guard layout.windows.contains(where: matches) else {
                return false
            }
            layout.windows.removeAll(where: matches)
            return true
        }
    }

    /// Removes all saved window records belonging to `spaceIndex` from the active slot.
    @discardableResult
    mutating func clearSpace(_ spaceIndex: Int?, for configuration: DisplayConfiguration) -> Bool {
        mutateActiveLayout(for: configuration) { layout in
            guard layout.windows.contains(where: { $0.spaceIndex == spaceIndex }) else {
                return false
            }
            layout.windows.removeAll { $0.spaceIndex == spaceIndex }
            return true
        }
    }

    /// Clears the entire saved layout for the active display configuration.
    @discardableResult
    mutating func clearLayout(for configuration: DisplayConfiguration) -> Bool {
        mutateActiveLayout(for: configuration) { layout in
            layout.windows.removeAll()
            return true
        }
    }

    /// Removes any legacy records that lack a concrete desktop Space index (`spaceIndex == nil`).
    /// Returns true if any records or empty slots were cleaned up.
    @discardableResult
    mutating func pruneUnattributedRecords() -> Bool {
        var changed = false
        if var laptopLayout = laptop {
            let before = laptopLayout.windows.count
            laptopLayout.windows.removeAll { $0.spaceIndex == nil }
            if laptopLayout.windows.count != before {
                changed = true
            }
            if laptopLayout.windows.isEmpty {
                laptop = nil
                changed = true
            } else {
                laptop = laptopLayout
            }
        }
        for key in Array(multiDisplay.keys) {
            guard var layout = multiDisplay[key] else { continue }
            let before = layout.windows.count
            layout.windows.removeAll { $0.spaceIndex == nil }
            if layout.windows.count != before {
                changed = true
            }
            if layout.windows.isEmpty {
                multiDisplay.removeValue(forKey: key)
                changed = true
            } else {
                multiDisplay[key] = layout
            }
        }
        return changed
    }

    /// Clears the saved laptop-only layout slot directly.
    @discardableResult
    mutating func clearLaptopSlot() -> Bool {
        guard laptop != nil else { return false }
        laptop = nil
        return true
    }

    /// Clears a specific multi-display layout slot by its fingerprint key.
    @discardableResult
    mutating func clearMultiDisplaySlot(forKey key: String) -> Bool {
        multiDisplay.removeValue(forKey: key) != nil
    }

    /// Groups saved apps by desktop Space (ascending 1, 2, ...), omitting any legacy `nil`
    /// records, and sorts within each group with external display (`副屏`) before primary (`主屏`).
    func savedAppGroups(for configuration: DisplayConfiguration) -> [SavedSpaceGroup] {
        guard let layout = activeLayout(for: configuration) else { return [] }
        let displaysByUUID = Dictionary(
            layout.displays.map { ($0.uuid, $0) },
            uniquingKeysWith: { first, _ in first }
        )

        var spaceKeys: [Int] = []
        var recordsBySpace: [Int: [WindowRecord]] = [:]
        for record in layout.windows {
            guard let space = record.spaceIndex else { continue }
            if recordsBySpace[space] == nil {
                spaceKeys.append(space)
            }
            recordsBySpace[space, default: []].append(record)
        }

        let sortedSpaces = spaceKeys.sorted()

        return sortedSpaces.compactMap { spaceIndex in
            guard let records = recordsBySpace[spaceIndex], !records.isEmpty else { return nil }
            var orderedBundleIDs: [String] = []
            var grouped: [String: [WindowRecord]] = [:]
            for record in records {
                if grouped[record.bundleID] == nil {
                    orderedBundleIDs.append(record.bundleID)
                }
                grouped[record.bundleID, default: []].append(record)
            }

            let ranked: [(summary: SavedAppSummary, priority: Int)] = orderedBundleIDs.compactMap { bundleID in
                guard let appRecords = grouped[bundleID], let first = appRecords.first else {
                    return nil
                }
                var hasBuiltIn = false
                var hasExternal = false
                for record in appRecords {
                    if let info = displaysByUUID[record.displayUUID] {
                        if info.isBuiltIn {
                            hasBuiltIn = true
                        } else {
                            hasExternal = true
                        }
                    }
                }
                let displaySummary: String
                let priority: Int
                switch (hasBuiltIn, hasExternal) {
                case (false, true):
                    displaySummary = "副屏"
                    priority = 0
                case (true, true):
                    displaySummary = "主屏+副屏"
                    priority = 1
                case (true, false):
                    displaySummary = "主屏"
                    priority = 2
                case (false, false):
                    displaySummary = "未知屏幕"
                    priority = 3
                }
                let summary = SavedAppSummary(
                    bundleID: bundleID,
                    appName: first.appName,
                    windowCount: appRecords.count,
                    displaySummary: displaySummary,
                    spaceIndex: spaceIndex
                )
                return (summary, priority)
            }

            let sortedSummaries = ranked.enumerated().sorted { lhs, rhs in
                if lhs.element.priority != rhs.element.priority {
                    return lhs.element.priority < rhs.element.priority
                }
                return lhs.offset < rhs.offset
            }.map(\.element.summary)

            return SavedSpaceGroup(spaceIndex: spaceIndex, apps: sortedSummaries)
        }
    }

    private func activeMultiDisplayKey(for configuration: DisplayConfiguration) -> String? {
        guard !configuration.isLaptopOnly else { return nil }
        return DisplayConfiguration.matchingKey(for: configuration, in: multiDisplay)
    }

    private mutating func mutateActiveLayout(
        for configuration: DisplayConfiguration,
        _ body: (inout Layout) -> Bool
    ) -> Bool {
        if configuration.isLaptopOnly {
            guard var current = laptop else { return false }
            let changed = body(&current)
            if changed {
                laptop = current.windows.isEmpty ? nil : current
            }
            return changed
        }
        guard let key = activeMultiDisplayKey(for: configuration),
              var current = multiDisplay[key] else {
            return false
        }
        let changed = body(&current)
        if changed {
            if current.windows.isEmpty {
                multiDisplay.removeValue(forKey: key)
            } else {
                multiDisplay[key] = current
            }
        }
        return changed
    }
}

extension LayoutLibrary {
    /// Missing keys take their defaults; an unknown `shortcutTarget` falls
    /// back to `.connectedDisplays` instead of failing the whole library.
    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        version = try container.decodeIfPresent(Int.self, forKey: .version)
            ?? Self.currentVersion
        shortcutTarget = try container
            .decodeIfPresent(String.self, forKey: .shortcutTarget)
            .flatMap(ShortcutTarget.init(rawValue:)) ?? .connectedDisplays
        appearance = try container
            .decodeIfPresent(String.self, forKey: .appearance)
            .flatMap(AppAppearance.init(rawValue:)) ?? .system
        laptop = try container.decodeIfPresent(Layout.self, forKey: .laptop)
        multiDisplay = try container.decodeIfPresent(
            [String: Layout].self,
            forKey: .multiDisplay
        ) ?? [:]
        autoRestore = try container.decodeIfPresent(Bool.self, forKey: .autoRestore) ?? false
        autoRestoreOnSpaceChange = try container.decodeIfPresent(
            Bool.self,
            forKey: .autoRestoreOnSpaceChange
        ) ?? true
    }
}

/// The v1 `layout.json` shape: one layout, frames relative to the built-in
/// display, no per-window anchor. Decoded only for migration.
struct LegacyLayoutV1: Decodable {
    struct Window: Decodable {
        var bundleID: String
        var appName: String
        var title: String
        var indexInApp: Int
        var frame: CGRect
    }

    var savedAt: Date
    var builtInSize: CGSize
    var windows: [Window]
}

extension Layout {
    /// Anchors every v1 record to the built-in display. v1 frames were already
    /// built-in-relative, so they carry over untouched. The stored anchor keeps
    /// the v1 `builtInSize`, since that is the size the frames were saved at.
    static func migrated(fromV1 legacy: LegacyLayoutV1, builtIn: DisplayInfo) -> Layout {
        var anchor = builtIn
        anchor.size = legacy.builtInSize
        return Layout(
            savedAt: legacy.savedAt,
            displays: [anchor],
            windows: legacy.windows.map { window in
                WindowRecord(
                    bundleID: window.bundleID,
                    appName: window.appName,
                    title: window.title,
                    indexInApp: window.indexInApp,
                    displayUUID: builtIn.uuid,
                    frame: window.frame
                )
            }
        )
    }
}
