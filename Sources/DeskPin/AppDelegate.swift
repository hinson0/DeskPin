import AppKit
import Carbon

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem!
    private var contextMenu: NSMenu!
    private var restoreHotKey: GlobalHotKey?
    private var saveHotKey: GlobalHotKey?
    private var permissionTimer: Timer?
    private var iconResetWorkItem: DispatchWorkItem?
    private var displayWatcher: DisplayChangeWatcher?
    private var spaceObserver: NSObjectProtocol?
    private var screenObserver: NSObjectProtocol?

    private let store = LayoutStore()
    private let updateManager = UpdateManager()
    private let viewModel = DeskPinViewModel()
    private var mainWindowController: MainWindowController?

    private var currentStatusBarSpaceIndex: Int?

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
        wireViewModel()
        configureStatusItem()
        configureMainWindow()
        configureHotKeys()
        configureDisplayWatcher()
        configureEnvironmentObservers()
        configureUpdater()

        refreshViewModel(preferCurrentSpace: true)

        if AXPermission.isTrusted {
            showBaseIcon()
        } else {
            promptForPermission()
        }

        mainWindowController?.showAndFocus()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        openMainWindow()
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        permissionTimer?.invalidate()
        iconResetWorkItem?.cancel()
        displayWatcher?.stop()
        if let spaceObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(spaceObserver)
        }
        if let screenObserver {
            NotificationCenter.default.removeObserver(screenObserver)
        }
    }

    // MARK: - Setup

    private func wireViewModel() {
        viewModel.onRefreshRequested = { [weak self] in
            self?.refreshViewModel(preferCurrentSpace: false)
        }
        viewModel.onSaveCurrentSpace = { [weak self] in
            self?.saveLayout()
        }
        viewModel.onRestoreCurrentSpace = { [weak self] in
            self?.restoreShortcutTarget()
        }
        viewModel.onRestoreLaptop = { [weak self] in
            self?.restoreLaptop()
        }
        viewModel.onRestoreMultiDisplay = { [weak self] in
            self?.restoreMultiDisplay()
        }
        viewModel.onRemoveApp = { [weak self] bundleID, spaceIndex in
            self?.removeSavedApp(bundleID: bundleID, spaceIndex: spaceIndex)
        }
        viewModel.onClearSpace = { [weak self] spaceIndex in
            self?.clearSpaceLayout(spaceIndex)
        }
        viewModel.onClearLaptopSlot = { [weak self] in
            self?.clearLaptopSlot()
        }
        viewModel.onClearMultiDisplaySlot = { [weak self] key in
            self?.clearMultiDisplaySlot(key: key)
        }
        viewModel.onToggleAutoRestore = { [weak self] in
            self?.toggleAutoRestore()
        }
        viewModel.onToggleSpaceAutoRestore = { [weak self] in
            self?.toggleSpaceAutoRestore()
        }
        viewModel.onToggleLoginItem = { [weak self] in
            self?.toggleLogin()
        }
        viewModel.onSetShortcutTarget = { [weak self] target in
            self?.setShortcutTarget(target)
        }
        viewModel.onSetAppearance = { [weak self] appearance in
            self?.setAppearance(appearance)
        }
        viewModel.onGrantAccessibility = { [weak self] in
            self?.promptForPermission()
        }
        viewModel.onCheckForUpdates = { [weak self] in
            self?.checkForUpdates()
        }
        viewModel.onInstallUpdate = { [weak self] in
            self?.installUpdate()
        }
        viewModel.onOpenReleasePage = { [weak self] in
            self?.openReleasePage()
        }
    }

    private func configureMainWindow() {
        mainWindowController = MainWindowController(viewModel: viewModel) { [weak self] in
            self?.refreshViewModel(preferCurrentSpace: false)
        }
    }

    private func configureStatusItem() {
        statusItem = NSStatusBar.system.statusItem(
            withLength: NSStatusItem.variableLength
        )
        let menu = NSMenu()
        menu.autoenablesItems = false
        menu.delegate = self
        contextMenu = menu

        if let button = statusItem.button {
            button.target = self
            button.action = #selector(handleStatusItemClick(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
            button.imagePosition = .imageOnly
        }
        showBaseIcon()
        updateStatusBarSpaceBadge(
            SpaceDetector.currentDesktopSpaceIndex(
                preferredDisplayUUID: DisplayConfiguration.current().builtIn?.info.uuid
            )
        )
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

    private func configureEnvironmentObservers() {
        spaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.refreshViewModel(preferCurrentSpace: true)
            }
        }

        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.refreshViewModel(preferCurrentSpace: false)
            }
        }
    }

    private func configureUpdater() {
        updateManager.onStateChange = { [weak self] in
            self?.refreshUpdateTooltip()
            self?.refreshViewModel(preferCurrentSpace: false)
        }
        updateManager.checkOnLaunchIfNeeded()
    }

    // MARK: - Status Item Click & Minimal Context Menu

    @objc private func handleStatusItemClick(_ sender: AnyObject?) {
        guard let event = NSApp.currentEvent else {
            openMainWindow()
            return
        }
        let isRightClick = event.type == .rightMouseUp
            || (event.type == .leftMouseUp && event.modifierFlags.contains(.control))

        if isRightClick {
            rebuildContextMenu(contextMenu)
            statusItem.menu = contextMenu
            statusItem.button?.performClick(nil)
            statusItem.menu = nil
        } else {
            refreshViewModel(preferCurrentSpace: true)
            mainWindowController?.toggleVisibility()
        }
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        rebuildContextMenu(menu)
    }

    private func rebuildContextMenu(_ menu: NSMenu) {
        menu.removeAllItems()
        let configuration = DisplayConfiguration.current()
        let trusted = AXPermission.isTrusted
        let library = loadLibrary(configuration: configuration)
        let currentSpace = SpaceDetector.currentDesktopSpaceIndex(
            preferredDisplayUUID: configuration.builtIn?.info.uuid
        )

        menu.addItem(actionItem("打开 DeskPin 主窗口", #selector(openMainWindow)))
        menu.addItem(.separator())

        let saveTitle = currentSpace.map { "保存桌面 \($0) 布局" } ?? "保存当前桌面布局"
        let saveItem = actionItem(saveTitle, #selector(saveLayout))
        setHotKeyBadge(on: saveItem, key: "s")
        saveItem.isEnabled = trusted
        menu.addItem(saveItem)

        let restoreItem = actionItem("恢复当前布局", #selector(restoreShortcutAction))
        setHotKeyBadge(on: restoreItem, key: "r")
        restoreItem.isEnabled = trusted && library != nil
        menu.addItem(restoreItem)

        menu.addItem(.separator())
        addUpdateItems(to: menu)
        menu.addItem(NSMenuItem(
            title: "退出 DeskPin",
            action: #selector(NSApplication.terminate(_:)),
            keyEquivalent: "q"
        ))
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
            menu.addItem(actionItem("已是最新版本 (v\(version))", #selector(checkForUpdates)))
        case .available(let update):
            menu.addItem(actionItem("升级到 \(update.tagName)（立即更新）", #selector(installUpdate)))
        case .downloading:
            let item = NSMenuItem(title: "正在下载更新…", action: nil, keyEquivalent: "")
            item.isEnabled = false
            menu.addItem(item)
        case .installing:
            let item = NSMenuItem(title: "正在替换并重启…", action: nil, keyEquivalent: "")
            item.isEnabled = false
            menu.addItem(item)
        case .failed:
            menu.addItem(actionItem("检查更新失败（重试）", #selector(checkForUpdates)))
        }
    }

    // MARK: - ViewModel Synchronization

    private func refreshViewModel(preferCurrentSpace: Bool) {
        let configuration = DisplayConfiguration.current()
        let currentSpace = SpaceDetector.currentDesktopSpaceIndex(
            preferredDisplayUUID: configuration.builtIn?.info.uuid
        )
        var loadedLibrary: LayoutLibrary?
        var loadError: String?
        do {
            loadedLibrary = try store.load(builtIn: configuration.builtIn?.info) ?? LayoutLibrary()
        } catch {
            loadError = error.localizedDescription
        }

        viewModel.applySnapshot(
            trusted: AXPermission.isTrusted,
            configuration: configuration,
            library: loadedLibrary,
            loadError: loadError,
            currentSpaceIndex: currentSpace,
            loginItemEnabled: LoginItem.isEnabled,
            updateState: updateManager.state,
            currentVersion: updateManager.currentVersionString,
            preferCurrentSpace: preferCurrentSpace
        )
        mainWindowController?.applyAppearance(viewModel.library.appearance)
        updateStatusBarSpaceBadge(currentSpace)
    }

    // MARK: - Auto Restore Coordinator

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

    private func loadLibrary(
        configuration: DisplayConfiguration = .current()
    ) -> LayoutLibrary? {
        try? store.load(builtIn: configuration.builtIn?.info) ?? LayoutLibrary()
    }

    // MARK: - Actions

    @objc private func openMainWindow() {
        refreshViewModel(preferCurrentSpace: true)
        mainWindowController?.showAndFocus()
    }

    @objc private func restoreLaptop() {
        restoreCurrentSpace(target: .laptop)
    }

    @objc private func restoreMultiDisplay() {
        restoreCurrentSpace(target: .multiDisplay)
    }

    @objc private func restoreShortcutAction() {
        restoreShortcutTarget()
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
        let report = restore(
            target: target,
            spaceLocation: spaceLocation,
            preloadedConfiguration: configuration
        )
        if let report {
            if !report.applied {
                viewModel.showToast(report.reasons.first ?? "当前桌面尚未保存布局", kind: .warning)
            } else if report.failed > 0 {
                viewModel.showToast(report.summary, kind: .warning)
            } else {
                viewModel.showToast("已恢复 \(report.restored) 个窗口", kind: .success)
            }
        }
        refreshViewModel(preferCurrentSpace: false)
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
                "DeskPin — 已保存\(spaceLabel)（捕获 \(result.capturedWindowCount) 个窗口）"
            refreshViewModel(preferCurrentSpace: true)
            viewModel.showToast("已保存\(spaceLabel)（\(result.capturedWindowCount) 个窗口）", kind: .success)
        } catch {
            showFailure(
                description: "无法保存布局",
                tooltip: "保存失败：\(error.localizedDescription)"
            )
            viewModel.showToast("保存失败：\(error.localizedDescription)", kind: .warning)
            return
        }
        scheduleBaseIconReset(preserveTooltip: true)
    }

    private func removeSavedApp(bundleID: String, spaceIndex: Int) {
        let configuration = DisplayConfiguration.current()
        if updateLibrary(failureDescription: "移除应用", configuration: configuration, { library in
            library.removeApp(
                bundleID: bundleID,
                spaceIndex: spaceIndex,
                for: configuration
            )
        }) {
            statusItem.button?.toolTip = "DeskPin — 已移除应用记录"
            scheduleBaseIconReset(preserveTooltip: true)
            refreshViewModel(preferCurrentSpace: false)
            viewModel.showToast("已从桌面 \(spaceIndex) 移除应用", kind: .info)
        }
    }

    private func clearSpaceLayout(_ space: Int) {
        let configuration = DisplayConfiguration.current()
        if updateLibrary(failureDescription: "清空桌面布局", configuration: configuration, { library in
            library.clearSpace(space, for: configuration)
        }) {
            statusItem.button?.toolTip = "DeskPin — 已清空桌面 \(space) 布局"
            scheduleBaseIconReset(preserveTooltip: true)
            refreshViewModel(preferCurrentSpace: false)
            viewModel.showToast("已清空桌面 \(space) 布局", kind: .info)
        }
    }

    private func clearLaptopSlot() {
        if updateLibrary(failureDescription: "清空仅主屏布局", { library in
            library.clearLaptopSlot()
        }) {
            refreshViewModel(preferCurrentSpace: false)
            viewModel.showToast("已清空仅主屏布局", kind: .info)
        }
    }

    private func clearMultiDisplaySlot(key: String) {
        if updateLibrary(failureDescription: "清空外接屏布局", { library in
            library.clearMultiDisplaySlot(forKey: key)
        }) {
            refreshViewModel(preferCurrentSpace: false)
            viewModel.showToast("已清空所选屏幕组合布局", kind: .info)
        }
    }

    private func setShortcutTarget(_ target: ShortcutTarget) {
        if updateLibrary(failureDescription: "修改快捷键目标", {
            $0.shortcutTarget = target
            return true
        }) {
            refreshViewModel(preferCurrentSpace: false)
        }
    }

    private func setAppearance(_ appearance: AppAppearance) {
        if updateLibrary(failureDescription: "切换外观主题", {
            $0.appearance = appearance
            return true
        }) {
            mainWindowController?.applyAppearance(appearance)
            refreshViewModel(preferCurrentSpace: false)
        }
    }

    private func toggleAutoRestore() {
        if updateLibrary(failureDescription: "切换显示器自动恢复", {
            $0.autoRestore.toggle()
            return true
        }) {
            refreshViewModel(preferCurrentSpace: false)
        }
    }

    private func toggleSpaceAutoRestore() {
        if updateLibrary(failureDescription: "切换桌面自动恢复", {
            $0.autoRestoreOnSpaceChange.toggle()
            return true
        }) {
            refreshViewModel(preferCurrentSpace: false)
        }
    }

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
            viewModel.showToast("\(failureDescription)失败：\(error.localizedDescription)", kind: .warning)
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
            viewModel.showToast("\(failureDescription)失败：\(error.localizedDescription)", kind: .warning)
            return false
        }
    }

    private func toggleLogin() {
        let enabling = !LoginItem.isEnabled
        do {
            try LoginItem.setEnabled(enabling)
        } catch {
            showFailure(
                description: "无法更改开机自启动",
                tooltip: "开机自启动设置失败：\(error.localizedDescription)"
            )
            viewModel.showToast("开机自启动设置失败：\(error.localizedDescription)", kind: .warning)
            return
        }
        if enabling && LoginItem.requiresApproval {
            LoginItem.openSystemSettings()
        }
        refreshViewModel(preferCurrentSpace: false)
    }

    @objc private func checkForUpdates() {
        updateManager.checkManually()
    }

    @objc private func installUpdate() {
        updateManager.installAvailableUpdate()
    }

    private func openReleasePage() {
        updateManager.openReleasePage()
    }

    // MARK: - Helpers

    private func actionItem(_ title: String, _ action: Selector) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        return item
    }

    private func setHotKeyBadge(on item: NSMenuItem, key: String) {
        item.keyEquivalent = key
        item.keyEquivalentModifierMask = [.control, .option, .command]
    }

    // MARK: - Permission Onboarding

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
        refreshViewModel(preferCurrentSpace: false)
        viewModel.showToast("辅助功能权限已开启", kind: .success)
    }

    // MARK: - Icon Feedback

    private func refreshUpdateTooltip() {
        switch updateManager.state {
        case .available(let update):
            statusItem.button?.toolTip = "DeskPin — 发现新版本 \(update.tagName)，点开即可升级"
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

    private func updateStatusBarSpaceBadge(_ spaceIndex: Int?) {
        currentStatusBarSpaceIndex = spaceIndex
        guard let button = statusItem?.button else { return }
        if let attributed = MenuBarSpaceBadge.attributedTitle(for: spaceIndex) {
            button.attributedTitle = attributed
            button.imagePosition = .imageLeading
        } else {
            button.attributedTitle = NSAttributedString()
            button.title = ""
            button.imagePosition = .imageOnly
        }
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
                "DeskPin（桌钉）— 左键打开主窗口，右键快捷操作（\(restoreHotKeyDisplay) / \(saveHotKeyDisplay)）"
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
        let image = base?.withSymbolConfiguration(configuration ?? Self.feedbackIconSymbolConfig) ?? base
        image?.isTemplate = true
        statusItem.button?.image = image
    }
}

private extension ShortcutTarget {
    var menuTitle: String {
        switch self {
        case .connectedDisplays: "自动（按当前外接显示器）"
        case .laptop: "仅主屏布局"
        case .multiDisplay: "仅多屏布局"
        }
    }
}

private extension SaveSlot {
    var feedbackDescription: String {
        switch self {
        case .laptop: "主屏布局"
        case .multiDisplay(let count): "多屏布局（\(count) 台外接屏）"
        }
    }
}

enum MenuBarSpaceBadge {
    static func labelText(for spaceIndex: Int?) -> String? {
        guard let spaceIndex, spaceIndex > 0 else { return nil }
        return "\u{2009}\(spaceIndex)"
    }

    static func attributedTitle(for spaceIndex: Int?) -> NSAttributedString? {
        guard let text = labelText(for: spaceIndex) else { return nil }
        let font = NSFont.monospacedDigitSystemFont(ofSize: 12.5, weight: .medium)
        return NSAttributedString(
            string: text,
            attributes: [
                .font: font,
                .baselineOffset: -0.5,
            ]
        )
    }
}
