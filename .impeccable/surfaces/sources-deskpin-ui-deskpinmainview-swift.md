---
version: 1
slug: "sources-deskpin-ui-deskpinmainview-swift"
primary_target: "Sources/DeskPin/UI/DeskPinMainView.swift"
related_targets: ["Sources/DeskPin/AppDelegate.swift"]
---

# DeskPin Main Window Surface Brief

- **Scope:** Standalone macOS 14+ native SwiftUI + AppKit main window (`Sources/DeskPin/UI/`) paired with a minimal persistent menu bar status item (`AppDelegate.swift`).
- **Mode:** Operate
- **Audience:** Daily macOS multi-display, multi-Space power user managing window layouts across built-in and external displays.
- **Job:** See current Space and connected displays in under 2 seconds, inspect pinned apps per screen with real proportional geometry, save/restore/remove in one click, and manage auto-restore preferences without nested menus or legacy confusion.
- **Proof:** Live本机显示器组合与真实桌面窗口坐标、真实应用图标、一键保存/恢复/移除的实时反馈、零「旧版/通用」历史残余。
- **Constraints:** Pure macOS 14+ Swift 6 + SwiftUI/AppKit, zero third-party dependencies, full Chinese UI, preserve global hotkeys (`⌃⌥⌘S`, `⌃⌥⌘R`), auto-restore state machine, CLI commands, and in-app updater; drop unattributed legacy records cleanly.

## Direction contract

- **THESIS:** Own the warm, calm single-action-color card workbench (`Warm Consumer App Surface`) that makes multi-display Space geometry legible in plain Chinese in two seconds, refusing both the blind nested `NSMenu` dropdown and the cold gray macOS System Settings sidebar rut.
- **OWN-WORLD:** Warm paper ground (`#F4EFE6` light / `#1C1917` dark), crisp soft-cornered cards (`#FFFFFF` / `#272320`, 14–16pt radius) paired with warm inset surfaces (`#EFE9DF` / `#322C28`) and subtle sand borders (`#E5DACB` / `#3F3832`), warm espresso ink (`#2B241F` / `#F5F0E8`), and one saturated persimmon action color (`#E85A2A` / `#F26B3A`) reserved strictly for real primary actions, active selections, highlighted screen windows, and enabled toggles.
- **STORY:** Opening DeskPin from the menu bar immediately shows where you are (current Space + connected displays), lets you switch between saved Spaces with zero legacy noise, visually verify which apps sit on external vs. built-in displays via proportional interactive screen previews, and save, restore, or remove any app in one click.
- **FIRST VIEWPORT:** An 840×560 frameless-titlebar native window with a single-row header (current Space/display pill on left, Space segmented switcher in center, persimmon primary "保存桌面 X" button on right), a two-column body (left 340pt proportional dual-screen map card with Restore/Clear footer; right flexible card listing external-first then built-in pinned apps with native app icons and one-click remove), and a quiet bottom bar with direct automation toggles and shortcut hints.
- **FORM:** Warm Consumer App Surface (`digital-design-canon-warm-consumer-app-surface`, competitive challenger selected by user), seed:f08ca4330977358f.
- **FINISH:** "unreviewed and undocumented is unfinished; this build ends with the finish review, the verdict, DESIGN.md, and every shipping raster carrying its provenance"
