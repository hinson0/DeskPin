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
}

enum ShortcutTarget: String, Codable, Sendable {
    /// Multi-display layout for the current display set, else laptop.
    case connectedDisplays
    case laptop
    case multiDisplay
}

struct LayoutLibrary: Codable, Equatable, Sendable {
    /// The newest library format this binary reads and writes.
    static let currentVersion = 2

    var version: Int = currentVersion
    var shortcutTarget: ShortcutTarget = .connectedDisplays
    var laptop: Layout?
    /// Keyed by `DisplayConfiguration.fingerprint`.
    var multiDisplay: [String: Layout] = [:]
    /// Restore automatically when the connected display set changes.
    var autoRestore: Bool = false
    /// Restore unrestored apps once per cycle when switching macOS Spaces.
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
    /// else under the live fingerprint. Other entries with the same hardware
    /// signature (e.g. a different dock with the same monitor model) are left
    /// alone: `DisplayConfiguration.matchingKey`'s newest-`savedAt` fallback
    /// already keeps a stale entry from shadowing this one.
    mutating func store(_ layout: Layout, for configuration: DisplayConfiguration) -> SaveSlot {
        if configuration.isLaptopOnly {
            laptop = layout
            return .laptop
        }
        multiDisplay[configuration.fingerprint] = layout
        return .multiDisplay(externalCount: configuration.externalCount)
    }

    /// Incrementally merges `layout` into the active slot by `bundleID`.
    /// Apps present in `layout.windows` replace their previous records; apps
    /// absent from this capture (e.g. on another Space or currently closed) are
    /// preserved intact. If the previous layout was matched via signature fallback
    /// under an old UUID key, it is migrated cleanly to `configuration.fingerprint`.
    @discardableResult
    mutating func merge(_ layout: Layout, for configuration: DisplayConfiguration) -> SaveSlot {
        guard let existing = activeLayout(for: configuration) else {
            return store(layout, for: configuration)
        }

        let updatedBundleIDs = Set(layout.windows.map(\.bundleID))
        let resolvedDisplays = configuration.resolveAll(existing.displays)

        let preservedWindows: [WindowRecord] = existing.windows.compactMap { record in
            guard !updatedBundleIDs.contains(record.bundleID) else { return nil }
            var copy = record
            if let liveDisplay = resolvedDisplays[record.displayUUID] {
                copy.displayUUID = liveDisplay.info.uuid
            }
            return copy
        }

        var mergedDisplays = layout.displays
        var knownDisplayUUIDs = Set(mergedDisplays.map(\.uuid))
        for record in preservedWindows where !knownDisplayUUIDs.contains(record.displayUUID) {
            if let oldDisplay = existing.displays.first(where: { $0.uuid == record.displayUUID }) {
                mergedDisplays.append(oldDisplay)
                knownDisplayUUIDs.insert(oldDisplay.uuid)
            }
        }

        let merged = Layout(
            savedAt: layout.savedAt,
            displays: mergedDisplays,
            windows: preservedWindows + layout.windows
        )

        if let oldKey = activeMultiDisplayKey(for: configuration),
           oldKey != configuration.fingerprint {
            multiDisplay.removeValue(forKey: oldKey)
        }
        return store(merged, for: configuration)
    }

    /// Removes all saved window records for `bundleID` from the active slot.
    /// Removes the slot altogether if no windows remain.
    @discardableResult
    mutating func removeApp(bundleID: String, for configuration: DisplayConfiguration) -> Bool {
        mutateActiveLayout(for: configuration) { layout in
            guard layout.windows.contains(where: { $0.bundleID == bundleID }) else {
                return false
            }
            layout.windows.removeAll { $0.bundleID == bundleID }
            return true
        }
    }

    /// Clears the saved layout for the active display configuration.
    @discardableResult
    mutating func clearLayout(for configuration: DisplayConfiguration) -> Bool {
        mutateActiveLayout(for: configuration) { layout in
            layout.windows.removeAll()
            return true
        }
    }

    /// Summarizes saved apps in the active slot in stable capture order.
    func savedApps(for configuration: DisplayConfiguration) -> [SavedAppSummary] {
        guard let layout = activeLayout(for: configuration) else { return [] }
        let displaysByUUID = Dictionary(uniqueKeysWithValues: layout.displays.map { ($0.uuid, $0) })

        var orderedBundleIDs: [String] = []
        var grouped: [String: [WindowRecord]] = [:]
        for record in layout.windows {
            if grouped[record.bundleID] == nil {
                orderedBundleIDs.append(record.bundleID)
            }
            grouped[record.bundleID, default: []].append(record)
        }

        return orderedBundleIDs.compactMap { bundleID in
            guard let records = grouped[bundleID], let first = records.first else { return nil }
            var hasBuiltIn = false
            var hasExternal = false
            for record in records {
                if let info = displaysByUUID[record.displayUUID] {
                    if info.isBuiltIn {
                        hasBuiltIn = true
                    } else {
                        hasExternal = true
                    }
                }
            }
            let displaySummary: String
            switch (hasBuiltIn, hasExternal) {
            case (true, true):
                displaySummary = "主屏+副屏"
            case (false, true):
                displaySummary = "副屏"
            case (true, false):
                displaySummary = "笔记本"
            case (false, false):
                displaySummary = "未知屏幕"
            }
            return SavedAppSummary(
                bundleID: bundleID,
                appName: first.appName,
                windowCount: records.count,
                displaySummary: displaySummary
            )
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
