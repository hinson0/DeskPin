import AppKit
import SwiftUI

struct DeskPinMainView: View {
    @Bindable var viewModel: DeskPinViewModel

    var body: some View {
        ZStack(alignment: .bottom) {
            DeskPinTheme.ground
                .ignoresSafeArea()

            VStack(spacing: 12) {
                headerBar
                    .padding(.top, 10)

                if !viewModel.isTrusted {
                    permissionBanner
                }

                if let loadError = viewModel.libraryLoadError {
                    errorBanner(loadError)
                }

                contentArea
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .animation(nil, value: viewModel.selectedTab)

                bottomBar
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 12)

            if let toast = viewModel.toast {
                toastBanner(toast)
                    .padding(.bottom, 46)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .preferredColorScheme(viewModel.library.appearance.swiftUIColorScheme)
        .animation(.spring(response: 0.28, dampingFraction: 0.86), value: viewModel.toast?.id)
        .frame(minWidth: 780, maxWidth: .infinity, minHeight: 540, maxHeight: .infinity)
    }

    // MARK: - Top Navigation Header

    private var headerBar: some View {
        HStack(spacing: 12) {
            // Space for macOS traffic light window controls in transparent titlebar
            HStack(spacing: 9) {
                ZStack {
                    Circle()
                        .fill(DeskPinTheme.actionSoft)
                        .frame(width: 26, height: 26)
                    Image(systemName: "rectangle.split.2x1.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(DeskPinTheme.action)
                }

                Text("DeskPin")
                    .font(.title3.weight(.bold))
                    .foregroundStyle(DeskPinTheme.textPrimary)

                HStack(spacing: 6) {
                    Circle()
                        .fill(viewModel.isTrusted ? DeskPinTheme.success : DeskPinTheme.action)
                        .frame(width: 7, height: 7)
                    Text(viewModel.currentLocationText)
                        .font(.callout.weight(.medium))
                        .foregroundStyle(DeskPinTheme.textSecondary)
                        .monospacedDigit()
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(
                    Capsule(style: .continuous)
                        .fill(DeskPinTheme.surface)
                )
            }
            .padding(.leading, 68)

            Spacer(minLength: 8)

            tabSwitcher

            Spacer(minLength: 8)

            Button {
                viewModel.onSaveCurrentSpace?()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "pin.fill")
                        .font(.caption.weight(.semibold))
                    Text(viewModel.saveButtonTitle)
                }
            }
            .buttonStyle(WarmPrimaryButtonStyle(compact: true))
            .disabled(!viewModel.isTrusted)
            .help("保存当前桌面可见窗口布局（⌃⌥⌘S）")
        }
        .frame(height: 36)
    }

    private var tabSwitcher: some View {
        let tabHeight: CGFloat = 26

        return HStack(spacing: 3) {
            ForEach(viewModel.availableSpaceIndices, id: \.self) { spaceIndex in
                let tab = DeskPinViewModel.MainTab.space(spaceIndex)
                let isSelected = viewModel.selectedTab == tab
                let isHovered = viewModel.hoveredTab == tab && !isSelected
                let isCurrent = viewModel.currentSpaceIndex == spaceIndex
                let count = viewModel.savedAppCount(in: spaceIndex)

                Button {
                    viewModel.selectedTab = tab
                    viewModel.pendingClearSpace = nil
                    viewModel.highlightedBundleID = nil
                } label: {
                    HStack(spacing: 5) {
                        if isCurrent {
                            Circle()
                                .fill(DeskPinTheme.action)
                                .frame(width: 6, height: 6)
                        }
                        Text("桌面 \(spaceIndex)")
                            .font(.callout.weight(isSelected ? .semibold : .medium))
                            .foregroundStyle(isSelected ? DeskPinTheme.textPrimary : DeskPinTheme.textSecondary)
                        if count > 0 {
                            Text("\(count)")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(isSelected ? DeskPinTheme.action : DeskPinTheme.textTertiary)
                                .monospacedDigit()
                        }
                    }
                    .padding(.horizontal, 11)
                    .frame(height: tabHeight)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(isSelected ? DeskPinTheme.card : (isHovered ? DeskPinTheme.surfaceHover : Color.clear))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(isSelected ? DeskPinTheme.border : Color.clear, lineWidth: 1)
                    )
                    .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                .buttonStyle(.plain)
                .onHover { hovering in
                    viewModel.hoveredTab = hovering ? tab : (viewModel.hoveredTab == tab ? nil : viewModel.hoveredTab)
                }
            }

            let isSettings = viewModel.selectedTab == .settings
            let isSettingsHovered = viewModel.hoveredTab == .settings && !isSettings
            Button {
                viewModel.selectedTab = .settings
                viewModel.pendingClearSpace = nil
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "slider.horizontal.3")
                        .font(.caption.weight(.semibold))
                    Text("设置")
                        .font(.callout.weight(isSettings ? .semibold : .medium))
                    if case .available = viewModel.updateState {
                        Circle()
                            .fill(DeskPinTheme.action)
                            .frame(width: 6, height: 6)
                    }
                }
                .foregroundStyle(isSettings ? DeskPinTheme.textPrimary : DeskPinTheme.textSecondary)
                .padding(.horizontal, 11)
                .frame(height: tabHeight)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(isSettings ? DeskPinTheme.card : (isSettingsHovered ? DeskPinTheme.surfaceHover : Color.clear))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(isSettings ? DeskPinTheme.border : Color.clear, lineWidth: 1)
                )
                .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
            .buttonStyle(.plain)
            .onHover { hovering in
                viewModel.hoveredTab = hovering ? .settings : (viewModel.hoveredTab == .settings ? nil : viewModel.hoveredTab)
            }
        }
        .frame(height: tabHeight)
        .padding(3)
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(DeskPinTheme.surface)
        )
    }

    // MARK: - Banners

    private var permissionBanner: some View {
        HStack(spacing: 12) {
            Image(systemName: "hand.raised.fill")
                .font(.system(size: 15))
                .foregroundStyle(DeskPinTheme.action)
                .frame(width: 30, height: 30)
                .background(
                    Circle().fill(DeskPinTheme.actionSoft)
                )

            VStack(alignment: .leading, spacing: 2) {
                Text("需要开启「辅助功能」权限")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(DeskPinTheme.textPrimary)
                Text("DeskPin 需要读取并调整其他应用窗口坐标；授权后将自动生效，无需重启。")
                    .font(.system(size: 11.5))
                    .foregroundStyle(DeskPinTheme.textSecondary)
            }

            Spacer()

            Button("前往授权") {
                viewModel.onGrantAccessibility?()
            }
            .buttonStyle(WarmPrimaryButtonStyle(compact: true))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(DeskPinTheme.card)
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(DeskPinTheme.actionBorder, lineWidth: 1)
                )
        )
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(DeskPinTheme.danger)
            Text("读取布局配置失败：\(message)")
                .font(.system(size: 12))
                .foregroundStyle(DeskPinTheme.textPrimary)
            Spacer()
            Button("重新读取") {
                viewModel.onRefreshRequested?()
            }
            .buttonStyle(WarmSecondaryButtonStyle(compact: true))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(DeskPinTheme.dangerSoft)
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(DeskPinTheme.danger.opacity(0.3), lineWidth: 1)
                )
        )
    }

    // MARK: - Main Content

    @ViewBuilder
    private var contentArea: some View {
        switch viewModel.selectedTab {
        case .space(let spaceIndex):
            spaceWorkspace(spaceIndex: spaceIndex)
        case .settings:
            settingsWorkspace
        }
    }

    private func spaceWorkspace(spaceIndex: Int) -> some View {
        let previews = viewModel.screenPreviews(for: spaceIndex)
        let sections = viewModel.appSections(for: spaceIndex)
        let totalApps = viewModel.savedAppCount(in: spaceIndex)
        let isCurrentSpace = viewModel.currentSpaceIndex == spaceIndex

        return HStack(spacing: 14) {
            // Left card: proportional screen layout preview + explicit Space restore/clear footer
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .firstTextBaseline) {
                    Text("桌面 \(spaceIndex) 屏幕分布")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(DeskPinTheme.textPrimary)
                    Spacer()
                    if totalApps > 0, let savedAt = viewModel.activeSlotSavedAtText {
                        Text("\(savedAt) 已存")
                            .font(.caption)
                            .foregroundStyle(DeskPinTheme.textSecondary)
                            .monospacedDigit()
                    } else {
                        Text("尚未保存")
                            .font(.caption)
                            .foregroundStyle(DeskPinTheme.textTertiary)
                    }
                }

                ScreenMapView(
                    previews: previews,
                    highlightedBundleID: $viewModel.highlightedBundleID
                )

                Spacer(minLength: 0)

                Divider()
                    .overlay(DeskPinTheme.border)

                if viewModel.pendingClearSpace == spaceIndex {
                    HStack(spacing: 8) {
                        Button {
                            viewModel.pendingClearSpace = nil
                            viewModel.onClearSpace?(spaceIndex)
                        } label: {
                            Text("确认清空桌面 \(spaceIndex)")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(WarmDestructiveButtonStyle())

                        Button("取消") {
                            viewModel.pendingClearSpace = nil
                        }
                        .buttonStyle(WarmSecondaryButtonStyle())
                    }
                } else if isCurrentSpace {
                    HStack(spacing: 8) {
                        Button {
                            viewModel.onRestoreCurrentSpace?()
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "arrow.counterclockwise")
                                    .font(.caption.weight(.semibold))
                                Text("恢复桌面 \(spaceIndex)")
                            }
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(WarmPrimaryButtonStyle())
                        .disabled(!viewModel.canRestoreCurrentSpace)
                        .help(
                            viewModel.canRestoreCurrentSpace
                                ? "按当前屏幕组合立即恢复桌面 \(spaceIndex) 布局（⌃⌥⌘R）"
                                : "桌面 \(spaceIndex) 尚未保存，先点击保存后即可恢复"
                        )

                        Button {
                            viewModel.pendingClearSpace = spaceIndex
                        } label: {
                            Text("清空桌面 \(spaceIndex)")
                        }
                        .buttonStyle(WarmSecondaryButtonStyle())
                        .disabled(totalApps == 0)
                    }
                } else {
                    HStack(spacing: 8) {
                        HStack(spacing: 6) {
                            Image(systemName: "arrow.left.arrow.right")
                                .font(.caption)
                                .foregroundStyle(DeskPinTheme.textSecondary)
                            Text("切到桌面 \(spaceIndex) 后即可恢复")
                                .font(.caption.weight(.medium))
                                .foregroundStyle(DeskPinTheme.textSecondary)
                                .lineLimit(1)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .background(
                            RoundedRectangle(cornerRadius: DeskPinTheme.controlRadius, style: .continuous)
                                .fill(DeskPinTheme.surface)
                        )

                        Button {
                            viewModel.pendingClearSpace = spaceIndex
                        } label: {
                            Text("清空桌面 \(spaceIndex)")
                        }
                        .buttonStyle(WarmSecondaryButtonStyle())
                        .disabled(totalApps == 0)
                    }
                }
            }
            .padding(16)
            .frame(width: 344)
            .frame(maxHeight: .infinity)
            .background(cardSurface)

            // Right card: pinned apps grouped by external / built-in display
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .center) {
                    Text("已钉住的应用")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(DeskPinTheme.textPrimary)

                    if totalApps > 0 {
                        Text("共 \(totalApps) 个")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(DeskPinTheme.textSecondary)
                            .monospacedDigit()
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(DeskPinTheme.surface)
                            )
                    }

                    Spacer()

                    Button {
                        viewModel.onRefreshRequested?()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.callout.weight(.medium))
                            .foregroundStyle(DeskPinTheme.textSecondary)
                            .frame(width: 28, height: 28)
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(viewModel.hoveredRefresh ? DeskPinTheme.surfaceHover : DeskPinTheme.surface)
                            )
                            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .onHover { viewModel.hoveredRefresh = $0 }
                    .help("刷新当前桌面与显示器状态")
                }

                if sections.isEmpty {
                    emptySpaceState(spaceIndex: spaceIndex, isCurrentSpace: isCurrentSpace)
                } else {
                    ScrollView(.vertical, showsIndicators: true) {
                        VStack(alignment: .leading, spacing: 14) {
                            ForEach(sections) { section in
                                VStack(alignment: .leading, spacing: 6) {
                                    HStack {
                                        Text(section.title)
                                            .font(.callout.weight(.semibold))
                                            .foregroundStyle(DeskPinTheme.textSecondary)
                                        Spacer()
                                        Text(section.subtitle)
                                            .font(.caption)
                                            .foregroundStyle(DeskPinTheme.textTertiary)
                                            .monospacedDigit()
                                    }

                                    VStack(spacing: 4) {
                                        ForEach(section.apps) { app in
                                            appRow(app)
                                        }
                                    }
                                }
                            }
                        }
                        .padding(.trailing, 2)
                    }
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(cardSurface)
        }
    }

    private func appRow(_ app: DeskPinViewModel.PinnedAppRow) -> some View {
        let isHighlighted = viewModel.highlightedBundleID == app.bundleID
        let isRemoveHovered = viewModel.hoveredRemoveID == app.id
        let icon = AppIconCache.shared.icon(forBundleID: app.bundleID)

        return HStack(spacing: 10) {
            Image(nsImage: icon)
                .resizable()
                .interpolation(.high)
                .frame(width: 22, height: 22)

            Text(app.appName)
                .font(.body.weight(.medium))
                .foregroundStyle(DeskPinTheme.textPrimary)
                .lineLimit(1)

            Spacer(minLength: 8)

            Text(app.sizeSummary)
                .font(.caption)
                .foregroundStyle(isHighlighted ? DeskPinTheme.action : DeskPinTheme.textSecondary)
                .monospacedDigit()

            Button {
                viewModel.onRemoveApp?(app.bundleID, app.spaceIndex)
            } label: {
                Image(systemName: "xmark")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(
                        isRemoveHovered ? DeskPinTheme.danger : (isHighlighted ? DeskPinTheme.action : DeskPinTheme.textSecondary)
                    )
                    .frame(width: 24, height: 24)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(
                                isRemoveHovered
                                    ? DeskPinTheme.dangerSoft
                                    : (isHighlighted ? DeskPinTheme.card : Color.clear)
                            )
                    )
                    .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            }
            .buttonStyle(.plain)
            .onHover { hovering in
                viewModel.hoveredRemoveID = hovering ? app.id : (viewModel.hoveredRemoveID == app.id ? nil : viewModel.hoveredRemoveID)
            }
            .help("从桌面 \(app.spaceIndex) 移除「\(app.appName)」")
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(isHighlighted ? DeskPinTheme.actionSoft : DeskPinTheme.surface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(isHighlighted ? DeskPinTheme.actionBorder : Color.clear, lineWidth: 1)
        )
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.14)) {
                if hovering {
                    viewModel.highlightedBundleID = app.bundleID
                } else if viewModel.highlightedBundleID == app.bundleID {
                    viewModel.highlightedBundleID = nil
                }
            }
        }
        .onTapGesture {
            withAnimation(.easeOut(duration: 0.14)) {
                viewModel.highlightedBundleID = (viewModel.highlightedBundleID == app.bundleID)
                    ? nil
                    : app.bundleID
            }
        }
    }

    private func emptySpaceState(spaceIndex: Int, isCurrentSpace: Bool) -> some View {
        VStack(spacing: 12) {
            Spacer()

            Image(systemName: "rectangle.dashed")
                .font(.system(size: 30, weight: .light))
                .foregroundStyle(DeskPinTheme.textTertiary)

            VStack(spacing: 5) {
                Text("桌面 \(spaceIndex) 还没钉过窗口")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(DeskPinTheme.textPrimary)

                Text(
                    isCurrentSpace
                        ? "把当前桌面和外接屏的窗口摆好位置后，点下方按钮或按 ⌃⌥⌘S 就能记住坐标；不会影响其他桌面。"
                        : "先切到 macOS 的桌面 \(spaceIndex) 把窗口摆好，再按 ⌃⌥⌘S 或回这里点击保存即可。"
                )
                .font(.system(size: 12.5))
                .foregroundStyle(DeskPinTheme.textSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 320)
                .lineSpacing(3)
            }

            if isCurrentSpace {
                Button {
                    viewModel.onSaveCurrentSpace?()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "pin.fill")
                            .font(.system(size: 11.5))
                        Text("保存桌面 \(spaceIndex) 布局")
                    }
                }
                .buttonStyle(WarmPrimaryButtonStyle())
                .disabled(!viewModel.isTrusted)
                .padding(.top, 4)
            }

            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Settings Workspace

    private var settingsWorkspace: some View {
        HStack(spacing: 14) {
            // Left card: Automation, Hotkeys & Appearance
            VStack(alignment: .leading, spacing: 12) {
                Text("自动归位与外观")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(DeskPinTheme.textPrimary)

                VStack(spacing: 8) {
                    settingToggleRow(
                        title: "显示器变化时自动恢复",
                        description: "插拔外接屏，或锁屏插线后解锁进桌面时自动把窗口归位。",
                        isOn: Binding(
                            get: { viewModel.library.autoRestore },
                            set: { _ in viewModel.onToggleAutoRestore?() }
                        )
                    )

                    settingToggleRow(
                        title: "切换桌面时自动归位",
                        description: "每次插拔后切到还没归位的桌面自动恢复 1 次，手动挪动后不再强扯。",
                        isOn: Binding(
                            get: { viewModel.library.autoRestoreOnSpaceChange },
                            set: { _ in viewModel.onToggleSpaceAutoRestore?() }
                        )
                    )

                    settingToggleRow(
                        title: "开机自动启动",
                        description: "登录 macOS 时静默驻留菜单栏，随时接管窗口布局。",
                        isOn: Binding(
                            get: { viewModel.loginItemEnabled },
                            set: { _ in viewModel.onToggleLoginItem?() }
                        )
                    )
                }

                Divider()
                    .overlay(DeskPinTheme.border)

                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("快捷键恢复目标（⌃⌥⌘R）")
                            .font(.callout.weight(.semibold))
                            .foregroundStyle(DeskPinTheme.textPrimary)
                        Spacer()
                        Text("保存固定为 ⌃⌥⌘S")
                            .font(.caption)
                            .foregroundStyle(DeskPinTheme.textTertiary)
                            .monospacedDigit()
                    }

                    HStack(spacing: 6) {
                        shortcutOptionButton(.connectedDisplays, label: "随当前屏幕")
                        shortcutOptionButton(.multiDisplay, label: "仅恢复多屏")
                        shortcutOptionButton(.laptop, label: "仅恢复主屏")
                    }
                }

                Divider()
                    .overlay(DeskPinTheme.border)

                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("外观主题")
                            .font(.callout.weight(.semibold))
                            .foregroundStyle(DeskPinTheme.textPrimary)
                        Spacer()
                        Text("暖纸白 · 深炭褐")
                            .font(.caption)
                            .foregroundStyle(DeskPinTheme.textTertiary)
                    }

                    HStack(spacing: 6) {
                        ForEach(AppAppearance.allCases, id: \.self) { appearance in
                            appearanceOptionButton(appearance)
                        }
                    }
                }

                Spacer(minLength: 0)
            }
            .padding(16)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(cardSurface)

            // Right card: Saved Display Slots & Updates
            VStack(alignment: .leading, spacing: 14) {
                Text("已保存的屏幕组合")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(DeskPinTheme.textPrimary)

                if viewModel.savedSlotItems.isEmpty {
                    VStack(spacing: 6) {
                        Text("还没有保存过任何屏幕组合")
                            .font(.callout.weight(.medium))
                            .foregroundStyle(DeskPinTheme.textSecondary)
                        Text("回到桌面页保存一次后，这里会按屏幕硬件自动建档。")
                            .font(.caption)
                            .foregroundStyle(DeskPinTheme.textTertiary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 22)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(DeskPinTheme.surface)
                    )
                } else {
                    ScrollView(.vertical, showsIndicators: true) {
                        VStack(spacing: 7) {
                            ForEach(viewModel.savedSlotItems) { slot in
                                slotRow(slot)
                            }
                        }
                    }
                    .frame(maxHeight: 152)
                }

                VStack(alignment: .leading, spacing: 7) {
                    Text("当前已连接显示器")
                        .font(.callout.weight(.semibold))
                        .foregroundStyle(DeskPinTheme.textSecondary)

                    VStack(spacing: 5) {
                        ForEach(viewModel.configuration.displays, id: \.info.uuid) { geom in
                            HStack(spacing: 8) {
                                Image(systemName: geom.info.isBuiltIn ? "laptopcomputer" : "display")
                                    .font(.caption)
                                    .foregroundStyle(DeskPinTheme.textSecondary)
                                Text(DeskPinFormat.localizedDisplayName(geom.info))
                                    .font(.callout.weight(.medium))
                                    .foregroundStyle(DeskPinTheme.textPrimary)
                                    .lineLimit(1)
                                Spacer()
                                Text(geom.info.isBuiltIn ? "主屏" : "副屏")
                                    .font(.caption)
                                    .foregroundStyle(DeskPinTheme.textTertiary)
                                Text(DeskPinFormat.resolution(geom.info.size))
                                    .font(.caption)
                                    .foregroundStyle(DeskPinTheme.textSecondary)
                                    .monospacedDigit()
                            }
                            .padding(.horizontal, 11)
                            .padding(.vertical, 7)
                            .background(
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .fill(DeskPinTheme.surface)
                            )
                        }
                    }
                }

                Spacer(minLength: 0)

                Divider()
                    .overlay(DeskPinTheme.border)

                updateSection
            }
            .padding(16)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(cardSurface)
        }
    }

    private func settingToggleRow(
        title: String,
        description: String,
        isOn: Binding<Bool>
    ) -> some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(DeskPinTheme.textPrimary)
                Text(description)
                    .font(.caption)
                    .foregroundStyle(DeskPinTheme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            Toggle(title, isOn: isOn)
                .labelsHidden()
                .toggleStyle(.switch)
                .tint(DeskPinTheme.action)
                .controlSize(.small)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(DeskPinTheme.surface)
        )
    }

    private func appearanceOptionButton(_ appearance: AppAppearance) -> some View {
        let selected = viewModel.library.appearance == appearance
        return Button {
            viewModel.onSetAppearance?(appearance)
        } label: {
            HStack(spacing: 5) {
                Image(systemName: appearance.symbolName)
                    .font(.caption.weight(.semibold))
                Text(appearance.displayName)
                    .font(.callout.weight(selected ? .semibold : .medium))
            }
            .foregroundStyle(selected ? Color.white : DeskPinTheme.textSecondary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 7)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(selected ? DeskPinTheme.action : DeskPinTheme.surface)
            )
        }
        .buttonStyle(.plain)
    }

    private func shortcutOptionButton(_ target: ShortcutTarget, label: String) -> some View {
        let selected = viewModel.library.shortcutTarget == target
        return Button {
            viewModel.onSetShortcutTarget?(target)
        } label: {
            Text(label)
                .font(.callout.weight(selected ? .semibold : .medium))
                .foregroundStyle(selected ? Color.white : DeskPinTheme.textSecondary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 7)
                .background(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(selected ? DeskPinTheme.action : DeskPinTheme.surface)
                )
        }
        .buttonStyle(.plain)
    }

    private func slotRow(_ slot: DeskPinViewModel.SavedSlotItem) -> some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(slot.title)
                        .font(.callout.weight(.semibold))
                        .foregroundStyle(DeskPinTheme.textPrimary)
                        .lineLimit(1)
                    if slot.isCurrent {
                        Text("当前")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(DeskPinTheme.action)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1.5)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(DeskPinTheme.actionSoft)
                            )
                    }
                }
                Text("\(slot.subtitle) · 更新于 \(slot.savedAtText)")
                    .font(.caption)
                    .foregroundStyle(DeskPinTheme.textSecondary)
                    .monospacedDigit()
            }

            Spacer(minLength: 6)

            if viewModel.pendingClearSlotID == slot.id {
                Button("确认") {
                    viewModel.pendingClearSlotID = nil
                    switch slot.kind {
                    case .laptop:
                        viewModel.onClearLaptopSlot?()
                    case .multiDisplay(let key):
                        viewModel.onClearMultiDisplaySlot?(key)
                    }
                }
                .buttonStyle(WarmDestructiveButtonStyle(compact: true))

                Button("取消") {
                    viewModel.pendingClearSlotID = nil
                }
                .buttonStyle(WarmSecondaryButtonStyle(compact: true))
            } else {
                Button("清空") {
                    viewModel.pendingClearSlotID = slot.id
                }
                .buttonStyle(WarmSecondaryButtonStyle(compact: true))
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(DeskPinTheme.surface)
        )
    }

    private var updateSection: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text("DeskPin v\(viewModel.currentVersion)")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(DeskPinTheme.textPrimary)
                    .monospacedDigit()
                Text(updateSubtitle)
                    .font(.system(size: 11.5))
                    .foregroundStyle(DeskPinTheme.textSecondary)
                    .lineLimit(2)
            }

            Spacer(minLength: 8)

            switch viewModel.updateState {
            case .available(let update):
                Button("发布说明") {
                    viewModel.onOpenReleasePage?()
                }
                .buttonStyle(WarmSecondaryButtonStyle(compact: true))

                Button("升级到 \(update.tagName)") {
                    viewModel.onInstallUpdate?()
                }
                .buttonStyle(WarmPrimaryButtonStyle(compact: true))

            case .checking, .downloading, .installing:
                ProgressView()
                    .controlSize(.small)

            case .idle, .upToDate, .failed:
                Button("检查更新") {
                    viewModel.onCheckForUpdates?()
                }
                .buttonStyle(WarmSecondaryButtonStyle(compact: true))
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(DeskPinTheme.surface)
        )
    }

    private var updateSubtitle: String {
        switch viewModel.updateState {
        case .idle: "GitHub Releases 自动更新"
        case .checking: "正在检查新版本…"
        case .upToDate: "当前已是最新版本"
        case .available(let update): "发现新版本 \(update.tagName)，可一键替换重启"
        case .downloading: "正在下载更新包…"
        case .installing: "正在校验并替换重启…"
        case .failed(let reason): "检查失败：\(reason)"
        }
    }

    // MARK: - Bottom Bar

    private var bottomBar: some View {
        HStack(spacing: 14) {
            quickToggleControl(
                label: "插拔自动恢复",
                isOn: Binding(
                    get: { viewModel.library.autoRestore },
                    set: { _ in viewModel.onToggleAutoRestore?() }
                )
            )

            quickToggleControl(
                label: "切桌面归位",
                isOn: Binding(
                    get: { viewModel.library.autoRestoreOnSpaceChange },
                    set: { _ in viewModel.onToggleSpaceAutoRestore?() }
                )
            )

            quickToggleControl(
                label: "开机自启",
                isOn: Binding(
                    get: { viewModel.loginItemEnabled },
                    set: { _ in viewModel.onToggleLoginItem?() }
                )
            )

            Spacer(minLength: 8)

            Text("⌃⌥⌘S 保存 · ⌃⌥⌘R 恢复")
                .font(.caption)
                .foregroundStyle(DeskPinTheme.textSecondary)
                .monospacedDigit()

            Button {
                viewModel.onSetAppearance?(viewModel.library.appearance.next)
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: viewModel.library.appearance.symbolName)
                        .font(.caption)
                    Text(viewModel.library.appearance.displayName)
                        .font(.caption.weight(.medium))
                }
                .foregroundStyle(DeskPinTheme.textSecondary)
                .padding(.horizontal, 8)
                .frame(height: 22)
                .background(
                    Capsule(style: .continuous)
                        .fill(viewModel.hoveredAppearanceButton ? DeskPinTheme.surfaceHover : DeskPinTheme.surface)
                )
            }
            .buttonStyle(.plain)
            .onHover { viewModel.hoveredAppearanceButton = $0 }
            .help("切换外观主题（当前：\(viewModel.library.appearance.displayName)，点击切换）")

            if case .available(let update) = viewModel.updateState {
                Button {
                    viewModel.selectedTab = .settings
                } label: {
                    Text("新版本 \(update.tagName)")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.white)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule(style: .continuous).fill(DeskPinTheme.action))
                }
                .buttonStyle(.plain)
            } else {
                Text("v\(viewModel.currentVersion)")
                    .font(.caption)
                    .foregroundStyle(DeskPinTheme.textSecondary)
                    .monospacedDigit()
            }
        }
        .padding(.horizontal, 4)
        .frame(height: 28)
    }

    private func quickToggleControl(
        label: String,
        isOn: Binding<Bool>
    ) -> some View {
        Toggle(isOn: isOn) {
            Text(label)
                .font(.caption.weight(.medium))
                .foregroundStyle(DeskPinTheme.textPrimary)
        }
        .toggleStyle(.switch)
        .tint(DeskPinTheme.action)
        .controlSize(.mini)
    }

    // MARK: - Toast

    private func toastBanner(_ toast: DeskPinViewModel.ToastMessage) -> some View {
        HStack(spacing: 8) {
            Image(systemName: toastIcon(toast.kind))
                .font(.callout.weight(.semibold))
                .foregroundStyle(toastColor(toast.kind))
            Text(toast.text)
                .font(.callout.weight(.medium))
                .foregroundStyle(DeskPinTheme.textPrimary)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(
            Capsule(style: .continuous)
                .fill(DeskPinTheme.card)
                .shadow(color: Color.black.opacity(0.12), radius: 12, y: 4)
        )
    }

    private func toastIcon(_ kind: DeskPinViewModel.ToastMessage.Kind) -> String {
        switch kind {
        case .success: "checkmark.circle.fill"
        case .info: "info.circle.fill"
        case .warning: "exclamationmark.triangle.fill"
        }
    }

    private func toastColor(_ kind: DeskPinViewModel.ToastMessage.Kind) -> Color {
        switch kind {
        case .success: DeskPinTheme.success
        case .info: DeskPinTheme.action
        case .warning: DeskPinTheme.danger
        }
    }

    // MARK: - Shared Card Surface

    private var cardSurface: some View {
        RoundedRectangle(cornerRadius: DeskPinTheme.cardRadius, style: .continuous)
            .fill(DeskPinTheme.card)
            .overlay(
                RoundedRectangle(cornerRadius: DeskPinTheme.cardRadius, style: .continuous)
                    .stroke(DeskPinTheme.border, lineWidth: 1)
            )
    }
}
