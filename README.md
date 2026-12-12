# DeskPin（桌钉）

基于 [hunterphillips/realign](https://github.com/hunterphillips/realign)（MIT）魔改的轻量级 macOS 全中文窗口布局菜单栏工具，专为**多显示器 + 多桌面（Space）**日常办公打磨。

## 核心能力

- **按 App 增量合并保存（不洗掉其他桌面）**：在「桌面 1」保存后切到「桌面 2」再保存，只更新当下可见的 App 记录，另一桌面的窗口（如 One Markdown、Notion 等）原样保留。
- **锁屏插线自动补恢复**：锁屏或合盖期间插/拔 HDMI 后，解锁进桌面那一刻自动补恢复 1 次；平时单纯锁屏再解锁不会打扰你的窗口。
- **切桌面自动归位 1 次**：插拔显示器触发恢复后，切到另一个虚拟桌面时自动把该桌面尚未归位过的 App 恢复 1 次；手动挪动窗口后再次切换不会被强扯回去。
- **单 App 管理 & 全中文菜单**：菜单栏直接查看「已保存的应用」、单独移除误存 App 或清空当前显示器组合布局。
- **应用内自动更新**：对接 GitHub Releases（`hinson0/DeskPin`），支持自动/手动检查更新、下载解压校验并一键替换重启。
- **无痛迁移原 Realign 配置**：首次启动若自身尚无布局且本机存在 Realign 的 `layouts.json`，自动复制迁移一份（不改动原 Realign 文件）。

## 快捷键

- `⌃⌥⌘S`：合并保存当前显示器组合的可见窗口
- `⌃⌥⌘R`：立即恢复布局（按「快捷键目标」设置）

## 本地构建与安装

环境要求：macOS 14+、Xcode / Swift 6 工具链。

```bash
# 1. 创建十年本地自签名证书（强烈建议只跑一次，重装/本地升级不断辅助功能权限）
./make-dev-cert.sh

# 2. 构建并安装到 /Applications/DeskPin.app 并自动启动
./build-app.sh install

# 3. 打包 GitHub Release 安装包（输出 dist/DeskPin-v<version>.zip 与 SHA-256）
./build-app.sh release
```

首次启动时，请按引导前往 **系统设置 → 隐私与安全性 → 辅助功能** 勾选 `DeskPin`。

## 命令行用法

```bash
DeskPin --list             # 列出当前显示器与可见标准窗口坐标
DeskPin --save             # 合并保存当前显示器组合布局
DeskPin --restore          # 按快捷键目标恢复
DeskPin --restore laptop   # 恢复笔记本布局
DeskPin --restore multi    # 恢复多屏布局
```

## 开源致谢与协议

- 上游项目：[hunterphillips/realign](https://github.com/hunterphillips/realign)
- 开源协议：[MIT License](LICENSE)
