<p align="center">
  <img src="assets/app-icon.png" width="104" alt="桌钉图标">
</p>

<h1 align="center">DeskPin（桌钉）</h1>

<p align="center">桌钉为 macOS 14+ 的每个桌面分别保存单屏和多屏布局，插拔显示器后自动恢复窗口的位置和大小。</p>

<p align="center">
  <img alt="系统要求 macOS 14+" src="https://img.shields.io/badge/macOS-14%2B-333333">
  <img alt="Swift 6" src="https://img.shields.io/badge/Swift-6-E15332">
  <a href="https://github.com/hinson0/DeskPin/releases/latest"><img alt="版本 v1.1.0" src="https://img.shields.io/badge/版本-v1.1.0-24745F"></a>
  <a href="LICENSE"><img alt="MIT 许可" src="https://img.shields.io/badge/许可-MIT-526484"></a>
</p>

<p align="center"><strong><a href="https://github.com/hinson0/DeskPin/releases/latest">下载最新版 DeskPin</a></strong></p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/screenshot-dark.png">
    <source media="(prefers-color-scheme: light)" srcset="assets/screenshot-light.png">
    <img src="assets/screenshot-light.png" width="720" alt="桌面 2 的双屏窗口分布图与已保存的应用列表">
  </picture>
</p>

<details>
<summary>查看设置页界面</summary>

<p align="center">
  <img src="assets/screenshot-settings.png" width="720" alt="设置页中的自动归位、快捷键恢复目标和已保存的屏幕组合">
</p>

</details>

## 安装与授权

1. 从 [GitHub 发布页](https://github.com/hinson0/DeskPin/releases/latest) 下载 `DeskPin-v1.1.0.zip` 或最新版压缩包。解压后将 `DeskPin.app` 拖到「应用程序」文件夹（`/Applications`），双击打开。
2. 若系统提示无法验证开发者，确认来源可信且文件未被篡改后，前往「系统设置 → 隐私与安全性 → [仍要打开](https://support.apple.com/zh-cn/102445)」。也可在终端执行 `xattr -cr /Applications/DeskPin.app` 后重新打开。
3. 在「系统设置 → 隐私与安全性 → 辅助功能」中勾选 **DeskPin**，允许它读取和调整窗口。

## 给每个桌面保存布局

桌钉常驻菜单栏，不占用程序坞。图标右侧实时显示桌面编号。左键点击图标可在当前桌面打开独立主窗口，右键点击可打开快捷菜单。

1. 在桌面 1 摆好窗口，按 `⌃⌥⌘S`。切到桌面 2，再摆好并保存。单屏、双屏和合盖外接屏各存一套。
2. 挪动一个已保存的窗口，按 `⌃⌥⌘R` 看它归位。要恢复其他桌面，先切到那个桌面。已关闭的窗口需要先重新打开。

| 全局快捷键 | 操作 |
| --- | --- |
| `⌃⌥⌘S` | 保存当前桌面的可见窗口布局 |
| `⌃⌥⌘R` | 按「设置」里的「快捷键恢复目标」立即恢复，默认「随当前屏幕」，也可选「仅恢复多屏」或「仅恢复主屏」 |

## 插拔显示器后自动归位

在「设置」中开启 **显示器变化时自动恢复**（默认关闭），并保持 **切换桌面时自动归位** 开启。

- **插拔外接屏**后，桌钉等屏幕参数稳定 1.5 秒，再按当前屏幕组合恢复布局。
- **锁屏期间**插拔显示器（包括合盖后锁屏），解锁后补恢复一次。单纯锁屏再解锁不会移动窗口。
- **切换桌面**时，桌钉只恢复本轮插拔后还没归位的桌面。每个桌面最多自动归位一次，之后手动挪过的窗口会留在新位置。

## 管理布局

- **按桌面保存快照。** 重新保存只刷新当前桌面，清掉已关闭窗口的记录。同一应用在其他桌面的布局保持不变。加载时自动清理没有桌面归属的旧记录。
- **在「暖白卡片台」查看窗口。** 原生主窗口支持跟随系统，也可在设置里手动切换暖纸白浅色或深炭褐深色。左侧按屏幕比例展示双屏窗口分布，右侧列出应用及其原生图标。指向任一侧，另一侧会同步高亮。可一键移除单个应用的记录，或在行内确认清空所选桌面的布局。
- **启动与更新。** 在「设置」中可开启「开机自动启动」。桌钉启动时会自动检查 [GitHub 新版本](https://github.com/hinson0/DeskPin/releases/latest)（间隔至少 24 小时），也可手动点「检查更新」。确认升级后，桌钉会校验应用标识、可执行文件和签名，在同一磁盘卷上备份旧版、替换并重启。

## 更多用法

<details>
<summary>命令行用法</summary>

在终端运行以下命令。若提示缺少辅助功能权限，请为当前终端授权。

```bash
deskpin="/Applications/DeskPin.app/Contents/MacOS/DeskPin"
"$deskpin" --list            # 列出当前桌面、显示器和可见窗口坐标
"$deskpin" --save            # 保存当前桌面布局
"$deskpin" --restore         # 按快捷键恢复目标恢复
"$deskpin" --restore laptop  # 恢复主屏单屏布局
"$deskpin" --restore multi   # 恢复当前外接屏组合的布局
"$deskpin" --help            # 查看帮助
```

</details>

<details>
<summary>从源码构建、测试与打包发版</summary>

需要 macOS 14 或更高版本，以及带 Swift 6 工具链的 Xcode。在仓库根目录运行以下命令。

```bash
./make-dev-cert.sh            # 首次构建前创建本地签名证书
./build-app.sh install        # 构建、安装到「应用程序」并启动
swift test --disable-sandbox  # 运行测试
./build-app.sh release        # 打包适用于苹果芯片和英特尔芯片的通用版本
```

发版脚本生成 `dist/DeskPin-v1.1.0.zip` 并输出 SHA-256，供手动核对。应用内更新不会自动比对这个值。

</details>

<details>
<summary>常见问题 · Realign 迁移、重装授权、桌面编号</summary>

**布局保存在哪里？能沿用 Realign 的布局吗？**

配置保存在 `~/Library/Application Support/DeskPin/layouts.json`。首次加载时，若桌钉还没有自己的配置文件，会从 `~/Library/Application Support/Realign/layouts.json` 复制有桌面归属的记录，原文件保持不变。

**本地重装后，怎样避免反复授权辅助功能？**

首次构建前运行一次 `./make-dev-cert.sh`，按提示在钥匙串中信任自签名证书 `deskpin-dev`。以后用同一证书构建，系统更容易识别为同一应用。找不到有效证书时，脚本会改用临时签名，重装后可能需要重新授权。

**为什么菜单栏没有桌面编号？**

桌钉只给普通桌面编号。全屏和分屏空间不计入编号，也不会套用普通桌面的布局。若系统无法提供编号，保存时会按桌面 1 处理。**请先切回普通桌面，确认编号后再保存**，以免覆盖桌面 1 的布局。

</details>

## 致谢与许可

桌钉基于 [hunterphillips/realign](https://github.com/hunterphillips/realign) 开发，采用 [MIT License](LICENSE)。
