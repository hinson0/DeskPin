import AppKit
import Carbon

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private final class SavedAppRemovalTarget: NSObject {
        let bundleID: String
        let spaceIndex: Int?

        init(bundleID: String, spaceIndex: Int?) {
            self.bundleID = bundleID
            self.spaceIndex = spaceIndex
        }
    }

    private var statusItem: NSStatusItem!
    private var restoreHotKey: GlobalHotKey?
    private var saveHotKey: GlobalHotKey?
    private var permissionTimer: Timer?
    private var iconResetWorkItem: DispatchWorkItem?
    private var displayWatcher: DisplayChangeWatcher?
    private let store = LayoutStore()
    private let updateManager = UpdateManager()

    private let restoreHotKeyDisplay = "⌃⌥⌘R"
    private let saveHotKeyDisplay = "⌃⌥⌘S"
    private static let baseIconSymbolConfig = NSImage.SymbolConfiguration(
        pointSize: 13.5,
        weight: .regular
    )
    private static let feedbackIconSymbolConfig = NSImage.SymbolConfiguration(
        pointSize: 13.5,
        weight: .regular
    )
    private static let baseMenuBarIcon: NSImage? = makeBaseMenuBarIcon()

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        configureStatusItem()
        configureHotKeys()
        configureDisplayWatcher()
        configureUpdater()
        if AXPermission.isTrusted {
            showBaseIcon()
        } else {
            promptForPermission()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        permissionTimer?.invalidate()
        iconResetWorkItem?.cancel()
        displayWatcher?.stop()
    }

    private func configureStatusItem() {
        statusItem = NSStatusBar.system.statusItem(
            withLength: NSStatusItem.variableLength
        )
        let menu = NSMenu()
        menu.autoenablesItems = false
        menu.delegate = self
        statusItem.menu = menu
        showBaseIcon()
    }

    private func configureHotKeys() {
        let modifiers = UInt32(controlKey | optionKey | cmdKey)
        restoreHotKey = GlobalHotKey(
            identifier: 1,
            keyCode: UInt32(kVK_ANSI_R),
            modifiers: modifiers
        ) { [weak self] in
            Task { @MainActor in self?.restoreShortcutTarget() }
        }
        saveHotKey = GlobalHotKey(
            identifier: 2,
            keyCode: UInt32(kVK_ANSI_S),
            modifiers: modifiers
        ) { [weak self] in
            Task { @MainActor in self?.saveLayout() }
        }
    }

    private func configureDisplayWatcher() {
        let watcher = DisplayChangeWatcher(
            isDisplayAutoRestoreEnabled: { [weak self] in
                self?.loadLibrary()?.autoRestore ?? false
            },
            isSpaceAutoRestoreEnabled: { [weak self] in
                self?.loadLibrary()?.autoRestoreOnSpaceChange ?? false
            },
            onAction: { [weak self] action in
                self?.handleCoordinatorAction(action) ?? .empty
            }
        )
        watcher.start()
        displayWatcher = watcher
    }

    private func configureUpdater() {
        updateManager.onStateChange = { [weak self] in
            self?.refreshUpdateTooltip()
        }
        updateManager.checkOnLaunchIfNeeded()
    }

    private func handleCoordinatorAction(
        _ action: AutoRestoreCoordinator.Action
    ) -> DisplayChangeWatcher.RestoreOutcome {
        guard AXPermission.isTrusted else { return .empty }
        let configuration = DisplayConfiguration.current()
        guard let library = loadLibrary(configuration: configuration),
              RestoreEngine.hasLayout(
                  for: .displayChange,
                  library: library,
                  configuration: configuration
              ) else {
            return .empty
        }

        switch action {
        case .none:
            return .empty
        case .restoreAllForCurrentSpace(let spaceLocation):
            let report = restore(
                target: .displayChange,
                spaceLocation: spaceLocation,
                preloadedConfiguration: configuration,
                preloadedLibrary: library
            )
            return makeRestoreOutcome(spaceLocation: spaceLocation, report: report)
        case .restoreOnSpaceSwitch(let spaceLocation, let excluding):
            let report = restore(
                target: .displayChange,
                spaceLocation: spaceLocation,
                excludingBundleIDs: excluding,
                isIncrementalSpaceRestore: true,
                quietWhenNothingMatched: true,
                preloadedConfiguration: configuration,
                preloadedLibrary: library
            )
            return makeRestoreOutcome(spaceLocation: spaceLocation, report: report)
        }
    }

    private func makeRestoreOutcome(
        spaceLocation: SpaceDetector.SpaceLocation,
        report: RestoreReport?
    ) -> DisplayChangeWatcher.RestoreOutcome {
        DisplayChangeWatcher.RestoreOutcome(
            spaceLocation: spaceLocation,
            handledBundleIDs: report?.handledBundleIDs ?? [],
            remainingCandidateSpaces: report?.savedSpaceIndices ?? [],
            remainingLegacyBundleIDs: report?.activeLegacyBundleIDs ?? []
        )
    }

    /// The saved library, a fresh one when none exists, or nil when
    /// `layouts.json` is unreadable.
    private func loadLibrary(
        configuration: DisplayConfiguration = .current()
    ) -> LayoutLibrary? {
        try? store.load(builtIn: configuration.builtIn?.info) ?? LayoutLibrary()
    }

    // MARK: - Actions

    @objc private func restoreLaptop() {
        restoreCurrentSpace(target: .laptop)
    }

    @objc private func restoreMultiDisplay() {
        restoreCurrentSpace(target: .multiDisplay)
    }

    private func restoreShortcutTarget() {
        let target = (try? RestoreEngine.shortcutTarget(store: store)) ?? .connectedDisplays
        restoreCurrentSpace(target: target)
    }

    private func restoreCurrentSpace(target: RestoreTarget) {
        let configuration = DisplayConfiguration.current()
        let spaceLocation = SpaceDetector.currentSpaceLocation(
            preferredDisplayUUID: configuration.builtIn?.info.uuid
        )
        _ = restore(target: target, spaceLocation: spaceLocation, preloadedConfiguration: configuration)
    }

    @discardableResult
    private func restore(
        target: RestoreTarget,
        spaceLocation: SpaceDetector.SpaceLocation = .unavailable,
        excludingBundleIDs: Set<String> = [],
        isIncrementalSpaceRestore: Bool = false,
        quietWhenNothingMatched: Bool = false,
        preloadedConfiguration: DisplayConfiguration? = nil,
        preloadedLibrary: LayoutLibrary? = nil
    ) -> RestoreReport? {
        guard AXPermission.isTrusted else {
            if !quietWhenNothingMatched {
                promptForPermission()
            }
            return nil
        }

        if !quietWhenNothingMatched {
            showIcon(
                symbol: "arrow.triangle.2.circlepath",
                description: "正在恢复布局"
            )
        }

        let report = RestoreEngine.restore(
            target: target,
            spaceLocation: spaceLocation,
            excludingBundleIDs: excludingBundleIDs,
            isIncrementalSpaceRestore: isIncrementalSpaceRestore,
            preloadedConfiguration: preloadedConfiguration,
            preloadedLibrary: preloadedLibrary,
            store: store
        )

        if quietWhenNothingMatched && report.restored == 0 && report.failed == 0 {
            return report
        }

        let isPartial = !report.applied || report.skipped > 0 || report.failed > 0
        let tooltip: String
        if !report.applied {
            tooltip = report.reasons.first ?? report.summary
        } else if isPartial {
            tooltip = report.summary
        } else {
            let how = target == .displayChange ? "（自动）" : ""
            tooltip = report.target.map { "\($0)已恢复\(how)" } ?? report.summary
        }

        if quietWhenNothingMatched && report.failed == 0 {
            showIcon(
                symbol: "arrow.triangle.2.circlepath",
                description: "已恢复布局"
            )
        } else if !report.applied || report.failed > 0 {
            showIcon(
                symbol: "exclamationmark.triangle",
                description: report.applied ? "部分窗口恢复失败" : "未恢复布局"
            )
        }
        statusItem.button?.toolTip = "DeskPin — \(tooltip)"
        scheduleBaseIconReset(preserveTooltip: isPartial)
        return report
    }

    @objc private func saveLayout() {
        guard AXPermission.isTrusted else {
            promptForPermission()
            return
        }
        do {
            let result = try CaptureEngine.captureAndSave(store: store)
            showIcon(
                symbol: "checkmark.rectangle",
                description: "布局已保存"
            )
            let spaceLabel = result.spaceIndex.map { "桌面 \($0)" } ?? "当前桌面"
            statusItem.button?.toolTip =
                "DeskPin — 已保存\(spaceLabel)（捕获 \(result.capturedWindowCount) 个窗口，" +
                "共保留 \(result.totalWindowCount) 个窗口 · \(result.slot.feedbackDescription)）"
        } catch {
            showFailure(
                description: "无法保存布局",
                tooltip: "保存失败：\(error.localizedDescription)"
            )
            return
        }
        scheduleBaseIconReset(preserveTooltip: true)
    }

    @objc private func removeSavedApp(_ sender: NSMenuItem) {
        guard let target = sender.representedObject as? SavedAppRemovalTarget else { return }
        let configuration = DisplayConfiguration.current()
        if updateLibrary(failureDescription: "移除应用", configuration: configuration, { library in
            library.removeApp(
                bundleID: target.bundleID,
                spaceIndex: target.spaceIndex,
                for: configuration
            )
        }) {
            statusItem.button?.toolTip = "DeskPin — 已移除应用记录"
            scheduleBaseIconReset(preserveTooltip: true)
        }
    }

    @objc private func clearCurrentSpaceLayout(_ sender: NSMenuItem) {
        guard let space = sender.representedObject as? Int else { return }
        let configuration = DisplayConfiguration.current()
        if updateLibrary(failureDescription: "清空当前桌面布局", configuration: configuration, { library in
            library.clearSpace(space, for: configuration)
        }) {
            statusItem.button?.toolTip = "DeskPin — 已清空桌面 \(space) 布局"
            scheduleBaseIconReset(preserveTooltip: true)
        }
    }

    @objc private func clearCurrentLayout() {
        let configuration = DisplayConfiguration.current()
        if updateLibrary(failureDescription: "清空全部布局", configuration: configuration, { library in
            library.clearLayout(for: configuration)
        }) {
            statusItem.button?.toolTip = "DeskPin — 已清空全部布局"
            scheduleBaseIconReset(preserveTooltip: true)
        }
    }

    @objc private func setShortcutTarget(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let target = ShortcutTarget(rawValue: raw) else { return }
        updateLibrary(failureDescription: "修改快捷键目标") {
            $0.shortcutTarget = target
            return true
        }
    }

    @objc private func toggleAutoRestore() {
        updateLibrary(failureDescription: "切换显示器自动恢复") {
            $0.autoRestore.toggle()
            return true
        }
    }

    @objc private func toggleSpaceAutoRestore() {
        updateLibrary(failureDescription: "切换桌面自动恢复") {
            $0.autoRestoreOnSpaceChange.toggle()
            return true
        }
    }

    /// Load, mutate, save. A load error aborts without saving, so an
    /// unreadable `layouts.json` is never overwritten.
    @discardableResult
    private func updateLibrary(
        failureDescription: String,
        configuration: DisplayConfiguration = .current(),
        _ mutate: (inout LayoutLibrary) -> Bool
    ) -> Bool {
        let builtIn = configuration.builtIn?.info
        var library: LayoutLibrary
        do {
            library = try store.load(builtIn: builtIn) ?? LayoutLibrary()
        } catch {
            showFailure(
                description: "无法读取布局文件",
                tooltip: "\(failureDescription)失败：\(error.localizedDescription)"
            )
            return false
        }
        guard mutate(&library) else { return false }
        do {
            try store.save(library)
            return true
        } catch {
            showFailure(
                description: "无法保存布局文件",
                tooltip: "\(failureDescription)失败：\(error.localizedDescription)"
            )
            return false
        }
    }

    @objc private func toggleLogin() {
        let enabling = !LoginItem.isEnabled
        do {
            try LoginItem.setEnabled(enabling)
        } catch {
            showFailure(
                description: "无法更改开机自启动",
                tooltip: "开机自启动设置失败：\(error.localizedDescription)"
            )
            return
        }
        if enabling && LoginItem.requiresApproval {
            LoginItem.openSystemSettings()
        }
    }

    @objc private func grantAccessibility() {
        promptForPermission()
    }

    @objc private func checkForUpdates() {
        updateManager.checkManually()
    }

    @objc private func installUpdate() {
        updateManager.installAvailableUpdate()
    }

    @objc private func openReleasePage() {
        updateManager.openReleasePage()
    }

    // MARK: - Menu

    private struct MenuState {
        var trusted: Bool
        var configuration: DisplayConfiguration
        var library: LayoutLibrary?
        var currentSpaceIndex: Int?

        var multiDisplayLayout: Layout? {
            guard let library else { return nil }
            if case .multiDisplay(_, let layout) = RestoreEngine.select(
                target: .multiDisplay,
                library: library,
                configuration: configuration
            ) {
                return layout
            }
            return nil
        }

        var savedAppGroups: [SavedSpaceGroup] {
            library?.savedAppGroups(for: configuration) ?? []
        }

        var canRestoreLaptop: Bool {
            trusted && library?.laptop != nil && configuration.builtIn != nil
        }
        var canRestoreMultiDisplay: Bool { trusted && multiDisplayLayout != nil }
        var autoRestore: Bool { library?.autoRestore ?? false }
        var autoRestoreOnSpaceChange: Bool { library?.autoRestoreOnSpaceChange ?? false }

        /// Which restore item carries the ⌃⌥⌘R badge.
        var shortcutRestoresMultiDisplay: Bool {
            switch library?.shortcutTarget ?? .connectedDisplays {
            case .laptop: return false
            case .multiDisplay: return true
            case .connectedDisplays: return multiDisplayLayout != nil
            }
        }
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let configuration = DisplayConfiguration.current()
        let state = MenuState(
            trusted: AXPermission.isTrusted,
            configuration: configuration,
            library: loadLibrary(configuration: configuration),
            currentSpaceIndex: SpaceDetector.currentDesktopSpaceIndex(
                preferredDisplayUUID: configuration.builtIn?.info.uuid
            )
        )

        if !state.trusted {
            menu.addItem(actionItem(
                "授权辅助功能权限…",
                #selector(grantAccessibility)
            ))
            menu.addItem(.separator())
        }

        addActionItems(to: menu, state: state)
        menu.addItem(.separator())
        menu.addItem(savedAppsItem(state: state))
        menu.addItem(shortcutTargetItem(state: state))
        menu.addItem(.separator())

        for line in statusLines(state: state) {
            let info = NSMenuItem(title: line, action: nil, keyEquivalent: "")
            info.isEnabled = false
            menu.addItem(info)
        }

        let autoRestore = actionItem(
            "显示器变化时自动恢复",
            #selector(toggleAutoRestore)
        )
        autoRestore.state = state.autoRestore ? .on : .off
        autoRestore.isEnabled = state.library != nil
        menu.addItem(autoRestore)

        let spaceRestore = actionItem(
            "切换桌面时自动恢复",
            #selector(toggleSpaceAutoRestore)
        )
        spaceRestore.state = state.autoRestoreOnSpaceChange ? .on : .off
        spaceRestore.isEnabled = state.library != nil
        menu.addItem(spaceRestore)

        let login = actionItem("开机自启动", #selector(toggleLogin))
        login.state = LoginItem.isEnabled ? .on : .off
        menu.addItem(login)

        menu.addItem(.separator())
        addUpdateItems(to: menu)
        menu.addItem(NSMenuItem(
            title: "退出 DeskPin",
            action: #selector(NSApplication.terminate(_:)),
            keyEquivalent: "q"
        ))
    }

    private func addActionItems(to menu: NSMenu, state: MenuState) {
        let laptop = actionItem("恢复主屏布局", #selector(restoreLaptop))
        laptop.isEnabled = state.canRestoreLaptop
        let multi = actionItem("恢复多屏布局", #selector(restoreMultiDisplay))
        multi.isEnabled = state.canRestoreMultiDisplay
        setHotKeyBadge(on: state.shortcutRestoresMultiDisplay ? multi : laptop, key: "r")

        let saveTitle = state.currentSpaceIndex.map { "保存桌面 \($0) 布局" } ?? "保存当前布局"
        let save = actionItem(saveTitle, #selector(saveLayout))
        setHotKeyBadge(on: save, key: "s")
        save.isEnabled = state.trusted

        [laptop, multi, save].forEach(menu.addItem)
    }

    private func savedAppsItem(state: MenuState) -> NSMenuItem {
        let groups = state.savedAppGroups
        let totalCount = groups.reduce(0) { $0 + $1.apps.count }
        let submenu = NSMenu()
        submenu.autoenablesItems = false

        if groups.isEmpty {
            let empty = NSMenuItem(title: "当前显示器组合暂无已保存应用", action: nil, keyEquivalent: "")
            empty.isEnabled = false
            submenu.addItem(empty)
        } else {
            for (groupOffset, group) in groups.enumerated() {
                if groupOffset > 0 {
                    submenu.addItem(.separator())
                }
                let headerTitle: String
                if let idx = group.spaceIndex {
                    let suffix = (idx == state.currentSpaceIndex) ? "（当前）" : ""
                    headerTitle = "── 桌面 \(idx)\(suffix) ──"
                } else {
                    headerTitle = "── 通用（旧版） ──"
                }
                let header = NSMenuItem(title: headerTitle, action: nil, keyEquivalent: "")
                header.isEnabled = false
                submenu.addItem(header)

                for app in group.apps {
                    let title = "\(app.displaySummary) · \(app.appName)（\(app.windowCount) 窗口）"
                    let appItem = NSMenuItem(title: title, action: nil, keyEquivalent: "")
                    let appSubmenu = NSMenu()
                    appSubmenu.autoenablesItems = false
                    let removeItem = actionItem("移除「\(app.appName)」", #selector(removeSavedApp(_:)))
                    removeItem.representedObject = SavedAppRemovalTarget(
                        bundleID: app.bundleID,
                        spaceIndex: app.spaceIndex
                    )
                    appSubmenu.addItem(removeItem)
                    appItem.submenu = appSubmenu
                    submenu.addItem(appItem)
                }
            }

            submenu.addItem(.separator())
            if let currentSpace = state.currentSpaceIndex,
               groups.contains(where: { $0.spaceIndex == currentSpace }) {
                let clearSpaceItem = actionItem(
                    "清空当前桌面布局（桌面 \(currentSpace)）",
                    #selector(clearCurrentSpaceLayout(_:))
                )
                clearSpaceItem.representedObject = currentSpace
                submenu.addItem(clearSpaceItem)
            }
            submenu.addItem(actionItem("清空全部布局", #selector(clearCurrentLayout)))
        }

        let parent = NSMenuItem(title: "已保存的应用 (\(totalCount))", action: nil, keyEquivalent: "")
        parent.submenu = submenu
        parent.isEnabled = state.library != nil
        return parent
    }

    private func shortcutTargetItem(state: MenuState) -> NSMenuItem {
        let current = state.library?.shortcutTarget ?? .connectedDisplays
        let submenu = NSMenu()
        submenu.autoenablesItems = false
        for target in [ShortcutTarget.connectedDisplays, .laptop, .multiDisplay] {
            let item = actionItem(target.menuTitle, #selector(setShortcutTarget(_:)))
            item.representedObject = target.rawValue
            item.state = target == current ? .on : .off
            submenu.addItem(item)
        }
        let parent = NSMenuItem(title: "快捷键目标", action: nil, keyEquivalent: "")
        parent.submenu = submenu
        parent.isEnabled = state.library != nil
        return parent
    }

    private func addUpdateItems(to menu: NSMenu) {
        let version = updateManager.currentVersionString
        switch updateManager.state {
        case .idle:
            menu.addItem(actionItem("检查更新 (v\(version))", #selector(checkForUpdates)))
        case .checking:
            let item = NSMenuItem(title: "正在检查更新…", action: nil, keyEquivalent: "")
            item.isEnabled = false
            menu.addItem(item)
        case .upToDate:
            menu.addItem(actionItem("已是最新版本 (v\(version)) · 重新检查", #selector(checkForUpdates)))
        case .available(let update):
            menu.addItem(actionItem("升级到 \(update.tagName)（立即更新）", #selector(installUpdate)))
            menu.addItem(actionItem("查看 \(update.tagName) 发布说明", #selector(openReleasePage)))
            menu.addItem(actionItem("重新检查更新", #selector(checkForUpdates)))
        case .downloading:
            let item = NSMenuItem(title: "正在下载更新…", action: nil, keyEquivalent: "")
            item.isEnabled = false
            menu.addItem(item)
        case .installing:
            let item = NSMenuItem(title: "正在替换并重启…", action: nil, keyEquivalent: "")
            item.isEnabled = false
            menu.addItem(item)
        case .failed(let reason):
            menu.addItem(actionItem("检查更新失败（点此重试）", #selector(checkForUpdates)))
            let detail = NSMenuItem(title: "原因：\(reason)", action: nil, keyEquivalent: "")
            detail.isEnabled = false
            menu.addItem(detail)
        }
    }

    private func statusLines(state: MenuState) -> [String] {
        guard let library = state.library else {
            return ["布局配置文件无法读取"]
        }
        let laptopLine = library.laptop.map {
            "主屏单屏布局：已保存 \(formattedDate($0.savedAt))"
        } ?? "主屏单屏布局：未保存"

        let count = state.configuration.externalCount
        let connectedLine: String
        if state.configuration.isLaptopOnly {
            connectedLine = "当前显示器：仅主屏"
        } else {
            let prefix = "外接屏 (\(count) 台)"
            connectedLine = state.multiDisplayLayout.map {
                "\(prefix)：已保存 \(formattedDate($0.savedAt))"
            } ?? "\(prefix)：未保存"
        }
        return [laptopLine, connectedLine]
    }

    private func actionItem(_ title: String, _ action: Selector) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        return item
    }

    /// Display-only: the Carbon hotkey does the real work.
    private func setHotKeyBadge(on item: NSMenuItem, key: String) {
        item.keyEquivalent = key
        item.keyEquivalentModifierMask = [.control, .option, .command]
    }

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "M月d日 HH:mm"
        return formatter
    }()

    private func formattedDate(_ date: Date) -> String {
        Self.dateFormatter.string(from: date)
    }

    // MARK: - Permission onboarding

    private func promptForPermission() {
        _ = AXPermission.ensureTrusted()
        guard !AXPermission.isTrusted else {
            permissionGranted()
            return
        }
        statusItem.button?.toolTip = "DeskPin 需要「辅助功能」权限"
        permissionTimer?.invalidate()
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] timer in
            guard AXPermission.isTrusted else { return }
            timer.invalidate()
            Task { @MainActor in self?.permissionGranted() }
        }
        RunLoop.main.add(timer, forMode: .common)
        permissionTimer = timer
    }

    private func permissionGranted() {
        permissionTimer?.invalidate()
        permissionTimer = nil
        showBaseIcon()
    }

    // MARK: - Icon feedback

    private func refreshUpdateTooltip() {
        switch updateManager.state {
        case .available(let update):
            statusItem.button?.toolTip = "DeskPin — 发现新版本 \(update.tagName)，点开菜单即可升级"
        case .failed(let message):
            statusItem.button?.toolTip = "DeskPin — \(message)"
        case .upToDate:
            statusItem.button?.toolTip = "DeskPin（桌钉）— 已是最新版本 v\(updateManager.currentVersionString)"
        case .idle:
            showBaseIcon()
        case .checking, .downloading, .installing:
            break
        }
    }

    private func scheduleBaseIconReset(preserveTooltip: Bool) {
        iconResetWorkItem?.cancel()
        let workItem = DispatchWorkItem { [weak self] in
            self?.showBaseIcon(preserveTooltip: preserveTooltip)
        }
        iconResetWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8, execute: workItem)
    }

    private func showBaseIcon(preserveTooltip: Bool = false) {
        if let icon = Self.baseMenuBarIcon {
            statusItem.button?.image = icon
        } else {
            showIcon(
                symbol: "rectangle.split.2x1.fill",
                description: "DeskPin",
                configuration: Self.baseIconSymbolConfig
            )
        }
        if !preserveTooltip {
            statusItem.button?.toolTip =
                "DeskPin（桌钉）— 恢复 \(restoreHotKeyDisplay)，保存 \(saveHotKeyDisplay)"
        }
    }

    /// Renders `rectangle.split.2x1.fill` (13.5pt) with a 2.4pt vector pin-hole punched
    /// in the top-right corner of the right pane to echo the DeskPin app icon.
    private static func makeBaseMenuBarIcon() -> NSImage? {
        guard let probe = NSImage(
            systemSymbolName: "rectangle.split.2x1.fill",
            accessibilityDescription: "DeskPin"
        )?.withSymbolConfiguration(baseIconSymbolConfig) else {
            return nil
        }

        let targetSize = probe.size
        let image = NSImage(size: targetSize, flipped: false) { dstRect in
            let config = NSImage.SymbolConfiguration(pointSize: 13.5, weight: .regular)
            guard let symbol = NSImage(
                systemSymbolName: "rectangle.split.2x1.fill",
                accessibilityDescription: "DeskPin"
            )?.withSymbolConfiguration(config),
                  let cgContext = NSGraphicsContext.current?.cgContext else {
                return false
            }

            cgContext.saveGState()
            cgContext.beginTransparencyLayer(auxiliaryInfo: nil)
            symbol.draw(in: dstRect)

            let scaleX = dstRect.width / 19.0
            let scaleY = dstRect.height / 15.0
            let radius = 1.2 * min(scaleX, scaleY)
            let centerX = dstRect.minX + 14.5 * scaleX
            let centerY = dstRect.minY + 11.0 * scaleY

            cgContext.setBlendMode(.clear)
            cgContext.fillEllipse(in: CGRect(
                x: centerX - radius,
                y: centerY - radius,
                width: radius * 2,
                height: radius * 2
            ))
            cgContext.endTransparencyLayer()
            cgContext.restoreGState()
            return true
        }
        image.alignmentRect = probe.alignmentRect
        image.isTemplate = true
        image.accessibilityDescription = "DeskPin"
        return image
    }

    /// Warning icon now; the icon resets to base after 0.8s but the tooltip
    /// stays until the next feedback change.
    private func showFailure(description: String, tooltip: String) {
        showIcon(symbol: "exclamationmark.triangle", description: description)
        statusItem.button?.toolTip = "DeskPin — \(tooltip)"
        scheduleBaseIconReset(preserveTooltip: true)
    }

    private func showIcon(
        symbol: String,
        description: String,
        configuration: NSImage.SymbolConfiguration? = nil
    ) {
        let base = NSImage(
            systemSymbolName: symbol,
            accessibilityDescription: description
        )
        let resolvedConfig = configuration ?? Self.feedbackIconSymbolConfig
        let image = base?.withSymbolConfiguration(resolvedConfig) ?? base
        image?.isTemplate = true
        statusItem.button?.image = image
    }
}

// MARK: - Display strings

private extension ShortcutTarget {
    var menuTitle: String {
        switch self {
        case .connectedDisplays: return "自动检测"
        case .laptop: return "主屏布局"
        case .multiDisplay: return "多屏布局"
        }
    }
}

private extension SaveSlot {
    var feedbackDescription: String {
        switch self {
        case .laptop:
            return "主屏布局"
        case .multiDisplay(let count):
            return "\(count) 台外接屏布局"
        }
    }
}
