import AppKit
import Foundation
import Observation

@MainActor
@Observable
final class DeskPinViewModel {
    enum MainTab: Hashable {
        case space(Int)
        case settings
    }

    struct ToastMessage: Equatable, Identifiable {
        enum Kind: Equatable {
            case success
            case info
            case warning
        }

        let id = UUID()
        let text: String
        let kind: Kind
    }

    struct ScreenPreviewItem: Identifiable, Equatable {
        var id: String { display.uuid }
        var display: DisplayInfo
        var roleLabel: String
        var windows: [WindowRecord]
    }

    struct PinnedAppRow: Identifiable, Equatable {
        var id: String { "\(spaceIndex):\(bundleID):\(displayBucket)" }
        var bundleID: String
        var appName: String
        var spaceIndex: Int
        var windowCount: Int
        var displayBucket: DisplayBucket
        var sizeSummary: String
    }

    enum DisplayBucket: Int, Hashable, Comparable {
        case external = 0
        case mixed = 1
        case builtIn = 2

        static func < (lhs: DisplayBucket, rhs: DisplayBucket) -> Bool {
            lhs.rawValue < rhs.rawValue
        }

        var title: String {
            switch self {
            case .external: "外接副屏"
            case .mixed: "跨屏显示（主屏 + 副屏）"
            case .builtIn: "MacBook 主屏"
            }
        }
    }

    struct PinnedAppSection: Identifiable, Equatable {
        var id: DisplayBucket { bucket }
        var bucket: DisplayBucket
        var title: String
        var subtitle: String
        var apps: [PinnedAppRow]
    }

    struct SavedSlotItem: Identifiable, Equatable {
        enum Kind: Equatable {
            case laptop
            case multiDisplay(key: String)
        }

        var id: String
        var kind: Kind
        var title: String
        var subtitle: String
        var savedAtText: String
        var isCurrent: Bool
    }

    // MARK: - Published State

    var isTrusted: Bool = AXPermission.isTrusted
    var configuration: DisplayConfiguration = DisplayConfiguration.current()
    var library: LayoutLibrary = LayoutLibrary()
    var libraryLoadError: String? = nil
    var currentSpaceIndex: Int? = nil
    var selectedTab: MainTab = .space(1)
    var highlightedBundleID: String? = nil
    var hoveredTab: MainTab? = nil
    var hoveredRefresh: Bool = false
    var hoveredRemoveID: String? = nil
    var hoveredAppearanceButton: Bool = false
    var toast: ToastMessage? = nil
    var pendingClearSpace: Int? = nil
    var pendingClearSlotID: String? = nil
    var loginItemEnabled: Bool = LoginItem.isEnabled
    var updateState: UpdateManager.State = .idle
    var currentVersion: String = "1.1.0"

    // MARK: - Action Handlers (Wired by AppDelegate)

    var onRefreshRequested: (() -> Void)?
    var onSaveCurrentSpace: (() -> Void)?
    var onRestoreCurrentSpace: (() -> Void)?
    var onRestoreLaptop: (() -> Void)?
    var onRestoreMultiDisplay: (() -> Void)?
    var onRemoveApp: ((String, Int) -> Void)?
    var onClearSpace: ((Int) -> Void)?
    var onClearLaptopSlot: (() -> Void)?
    var onClearMultiDisplaySlot: ((String) -> Void)?
    var onToggleAutoRestore: (() -> Void)?
    var onToggleSpaceAutoRestore: (() -> Void)?
    var onToggleLoginItem: (() -> Void)?
    var onSetShortcutTarget: ((ShortcutTarget) -> Void)?
    var onSetAppearance: ((AppAppearance) -> Void)?
    var onGrantAccessibility: (() -> Void)?
    var onCheckForUpdates: (() -> Void)?
    var onInstallUpdate: (() -> Void)?
    var onOpenReleasePage: (() -> Void)?

    private var toastDismissTask: Task<Void, Never>?

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "M月d日 HH:mm"
        return formatter
    }()

    // MARK: - Derived State

    var activeLayout: Layout? {
        library.activeLayout(for: configuration)
    }

    var availableSpaceIndices: [Int] {
        var set = Set<Int>()
        if let activeLayout {
            for record in activeLayout.windows {
                if let idx = record.spaceIndex {
                    set.insert(idx)
                }
            }
        }
        if let currentSpaceIndex {
            set.insert(currentSpaceIndex)
        }
        if set.isEmpty {
            set.insert(1)
        }
        return set.sorted()
    }

    var currentLocationText: String {
        let spaceText = currentSpaceIndex.map { "你在桌面 \($0)" } ?? "桌面状态待识别"
        let displayText: String
        if configuration.isLaptopOnly {
            displayText = "仅主屏"
        } else {
            displayText = "已连 \(configuration.displays.count) 块屏"
        }
        return "\(spaceText) · \(displayText)"
    }

    var saveButtonTitle: String {
        if let current = currentSpaceIndex {
            return "保存桌面 \(current)"
        }
        return "保存当前桌面"
    }

    var canRestoreCurrentSpace: Bool {
        guard isTrusted else { return false }
        guard let activeLayout else { return false }
        if let current = currentSpaceIndex {
            return activeLayout.windows.contains { $0.spaceIndex == current }
        }
        return !activeLayout.windows.isEmpty
    }

    var activeSlotSavedAtText: String? {
        activeLayout.map { Self.dateFormatter.string(from: $0.savedAt) }
    }

    func savedAppCount(in spaceIndex: Int) -> Int {
        guard let activeLayout else { return 0 }
        let ids = Set(activeLayout.windows.filter { $0.spaceIndex == spaceIndex }.map(\.bundleID))
        return ids.count
    }

    func windows(in spaceIndex: Int) -> [WindowRecord] {
        activeLayout?.windows.filter { $0.spaceIndex == spaceIndex } ?? []
    }

    func screenPreviews(for spaceIndex: Int) -> [ScreenPreviewItem] {
        let spaceWindows = windows(in: spaceIndex)
        let displays: [DisplayInfo] = {
            if !configuration.displays.isEmpty {
                return configuration.displays.map(\.info)
            }
            return activeLayout?.displays ?? []
        }()

        // External displays first, then built-in primary display.
        let orderedDisplays = displays.sorted { lhs, rhs in
            if lhs.isBuiltIn != rhs.isBuiltIn {
                return !lhs.isBuiltIn
            }
            return lhs.name < rhs.name
        }

        let resolvedMap: [String: DisplayGeometry] = {
            guard let savedDisplays = activeLayout?.displays else { return [:] }
            return configuration.resolveAll(savedDisplays)
        }()

        return orderedDisplays.map { display in
            let matched = spaceWindows.filter { record in
                if record.displayUUID == display.uuid {
                    return true
                }
                if let resolved = resolvedMap[record.displayUUID] {
                    return resolved.info.uuid == display.uuid
                }
                return false
            }
            let roleLabel = display.isBuiltIn ? "MacBook 主屏" : "外接副屏 · \(display.name)"
            return ScreenPreviewItem(
                display: display,
                roleLabel: roleLabel,
                windows: matched
            )
        }
    }

    func appSections(for spaceIndex: Int) -> [PinnedAppSection] {
        guard let activeLayout else { return [] }
        let spaceWindows = activeLayout.windows.filter { $0.spaceIndex == spaceIndex }
        guard !spaceWindows.isEmpty else { return [] }

        let displaysByUUID = Dictionary(
            (configuration.displays.map(\.info) + activeLayout.displays).map { ($0.uuid, $0) },
            uniquingKeysWith: { first, _ in first }
        )

        var orderedBundleIDs: [String] = []
        var grouped: [String: [WindowRecord]] = [:]
        for record in spaceWindows {
            if grouped[record.bundleID] == nil {
                orderedBundleIDs.append(record.bundleID)
            }
            grouped[record.bundleID, default: []].append(record)
        }

        var rowsByBucket: [DisplayBucket: [PinnedAppRow]] = [:]
        for bundleID in orderedBundleIDs {
            guard let records = grouped[bundleID], let first = records.first else { continue }
            var hasBuiltIn = false
            var hasExternal = false
            for record in records {
                if let info = displaysByUUID[record.displayUUID] {
                    if info.isBuiltIn { hasBuiltIn = true } else { hasExternal = true }
                }
            }
            let bucket: DisplayBucket = switch (hasBuiltIn, hasExternal) {
            case (false, true): .external
            case (true, true): .mixed
            default: .builtIn
            }

            let sizeText: String
            if records.count == 1 {
                sizeText = DeskPinFormat.resolution(first.frame.size)
            } else {
                sizeText = "\(records.count) 个窗口"
            }

            let row = PinnedAppRow(
                bundleID: bundleID,
                appName: first.appName,
                spaceIndex: spaceIndex,
                windowCount: records.count,
                displayBucket: bucket,
                sizeSummary: sizeText
            )
            rowsByBucket[bucket, default: []].append(row)
        }

        let externalName = configuration.displays.first(where: { !$0.info.isBuiltIn })?.info.name
            ?? activeLayout.displays.first(where: { !$0.isBuiltIn })?.name

        return [DisplayBucket.external, .mixed, .builtIn]
            .compactMap { bucket -> PinnedAppSection? in
                guard let apps = rowsByBucket[bucket], !apps.isEmpty else { return nil }
                let title: String
                if bucket == .external, let externalName, !externalName.isEmpty {
                    title = "外接副屏 · \(externalName)"
                } else {
                    title = bucket.title
                }
                return PinnedAppSection(
                    bucket: bucket,
                    title: title,
                    subtitle: "\(apps.count) 个应用",
                    apps: apps
                )
            }
    }

    var savedSlotItems: [SavedSlotItem] {
        var items: [SavedSlotItem] = []

        if let laptop = library.laptop {
            let spaceCount = Set(laptop.windows.compactMap(\.spaceIndex)).count
            let appCount = Set(laptop.windows.map(\.bundleID)).count
            items.append(SavedSlotItem(
                id: "laptop",
                kind: .laptop,
                title: "仅主屏布局",
                subtitle: "\(spaceCount) 个桌面 · 共 \(appCount) 个应用",
                savedAtText: Self.dateFormatter.string(from: laptop.savedAt),
                isCurrent: configuration.isLaptopOnly
            ))
        }

        let activeMultiKey = configuration.isLaptopOnly
            ? nil
            : DisplayConfiguration.matchingKey(for: configuration, in: library.multiDisplay)

        let sortedMulti = library.multiDisplay.sorted { lhs, rhs in
            if lhs.key == activeMultiKey { return true }
            if rhs.key == activeMultiKey { return false }
            return lhs.value.savedAt > rhs.value.savedAt
        }

        for (key, layout) in sortedMulti {
            let externals = layout.displays.filter { !$0.isBuiltIn }
            let title: String
            if externals.isEmpty {
                title = "外接屏组合"
            } else {
                let names = externals.map(\.name).joined(separator: " + ")
                title = "外接屏 · \(names)"
            }
            let spaceCount = Set(layout.windows.compactMap(\.spaceIndex)).count
            let appCount = Set(layout.windows.map(\.bundleID)).count
            items.append(SavedSlotItem(
                id: "multi-\(key)",
                kind: .multiDisplay(key: key),
                title: title,
                subtitle: "\(spaceCount) 个桌面 · 共 \(appCount) 个应用",
                savedAtText: Self.dateFormatter.string(from: layout.savedAt),
                isCurrent: key == activeMultiKey
            ))
        }

        return items
    }

    // MARK: - State Updates

    func applySnapshot(
        trusted: Bool,
        configuration: DisplayConfiguration,
        library: LayoutLibrary?,
        loadError: String?,
        currentSpaceIndex: Int?,
        loginItemEnabled: Bool,
        updateState: UpdateManager.State,
        currentVersion: String,
        preferCurrentSpace: Bool = false
    ) {
        self.isTrusted = trusted
        self.configuration = configuration
        self.libraryLoadError = loadError
        if let library {
            self.library = library
        } else if loadError == nil {
            self.library = LayoutLibrary()
        }
        self.currentSpaceIndex = currentSpaceIndex
        self.loginItemEnabled = loginItemEnabled
        self.updateState = updateState
        self.currentVersion = currentVersion

        if preferCurrentSpace, let current = currentSpaceIndex {
            selectedTab = .space(current)
        } else if case .space(let idx) = selectedTab,
                  !availableSpaceIndices.contains(idx) {
            selectedTab = .space(availableSpaceIndices.first ?? 1)
        }

        if let pending = pendingClearSpace, savedAppCount(in: pending) == 0 {
            pendingClearSpace = nil
        }
        if let pendingSlot = pendingClearSlotID,
           !savedSlotItems.contains(where: { $0.id == pendingSlot }) {
            pendingClearSlotID = nil
        }
    }

    func showToast(_ text: String, kind: ToastMessage.Kind = .success) {
        toastDismissTask?.cancel()
        toast = ToastMessage(text: text, kind: kind)
        toastDismissTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2.8))
            guard !Task.isCancelled else { return }
            self?.toast = nil
        }
    }
}
