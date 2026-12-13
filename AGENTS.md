# DeskPin（桌钉）

macOS 14+ 全中文菜单栏窗口布局保存与自动恢复工具，基于 `hunterphillips/realign`（MIT）魔改，解决多桌面覆写、锁屏插线打空、切桌面自动归位及应用内更新问题。

## 构建、安装与测试

```bash
./make-dev-cert.sh         # 创建十年本地自签名证书（deskpin-dev），保证本地重装/升级不掉辅助功能权限
./build-app.sh             # 构建 DeskPin.app
./build-app.sh install     # 安装到 /Applications/DeskPin.app 并自动启动
./build-app.sh release     # 构建 universal (arm64 + x86_64) 并打包 dist/DeskPin-v<version>.zip
swift test --disable-sandbox
```

## 核心架构

- `Sources/DeskPin/Models.swift`：`LayoutLibrary`（支持按 `spaceIndex` 独立刷新/保存、单 App 按桌面移除 `removeApp`、清空当前桌面 `clearSpace` 与分组排序 `savedAppGroups`）。
- `Sources/DeskPin/SpaceDetector.swift`：通过 `dlsym` 只读探测当前标准桌面编号（桌面 1 / 2），查不到时返回 `nil` 优雅降级。
- `Sources/DeskPin/LayoutStore.swift`：读写 `~/Library/Application Support/DeskPin/layouts.json`，首次无配置时只读迁移原 `Realign/layouts.json`。
- `Sources/DeskPin/AutoRestoreCoordinator.swift`：纯状态机，协调显示器变化、锁屏延迟补恢复、以及每轮插拔后切桌面单次归位。
- `Sources/DeskPin/DisplayChangeWatcher.swift`：监听屏幕参数变化（1.5s 防抖）、锁屏/解锁通知和 `NSWorkspace.activeSpaceDidChangeNotification`。
- `Sources/DeskPin/RestoreEngine.swift` / `CaptureEngine.swift` / `WindowEnumerator.swift` / `AXWindow.swift`：窗口捕获与 AXUIElement 坐标还原。
- `Sources/DeskPin/UpdateManager.swift`：基于 GitHub Releases (`hinson0/DeskPin`) 的版本检查、包校验与同卷原子替换重启。
- `Sources/DeskPin/UI/`：原生 SwiftUI「暖白卡片台」独立主窗口（`DeskPinTheme.swift`、`DeskPinViewModel.swift`、`ScreenMapView.swift`、`DeskPinMainView.swift`、`MainWindowController.swift`），支持浅/深色自适应、双屏比例联动预览与跨桌面就地弹出。
- `Sources/DeskPin/AppDelegate.swift` / `main.swift`：菜单栏常驻图标（右侧实时显示桌面编号、左键呼出主窗口、右键快捷菜单）与 CLI 入口。
