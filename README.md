# DeskPin（桌钉）

基于 [hunterphillips/realign](https://github.com/hunterphillips/realign)（MIT）魔改的轻量级 macOS 全中文窗口布局菜单栏工具，专为**多显示器 + 多桌面（Space）**日常办公打磨。

## 核心能力

- **按桌面独立快照（桌面 1 / 桌面 2 各自管理）**：在「桌面 1」保存仅刷新桌面 1 的窗口快照并自动清理桌面 1 已关闭的窗口，完全不影响「桌面 2」；同名 App（如 Chrome、VS Code）在不同桌面互不覆盖，加载时自动清洗无桌面归属的历史残留记录。
- **「暖白卡片台」原生独立主窗口 + 菜单栏实时桌面号**：左键点击菜单栏图标直接在当前桌面就地弹出主窗口（不拉回桌面 1、不占 Dock），图标右侧实时显示当前桌面编号（`1` / `2` / …）；左侧按真实比例绘制副屏 + 主屏窗口分布图并与右侧原生图标应用列表双向高亮联动，一键移除或行内确认清空；右键菜单栏图标保留精简快捷菜单。
- **锁屏插线自动补恢复**：锁屏或合盖期间插/拔 HDMI 后，解锁进桌面那一刻自动补恢复 1 次；平时单纯锁屏再解锁不会打扰你的窗口。
- **切桌面自动归位 1 次**：插拔显示器触发恢复后，每轮插拔每个桌面只自动归位 1 次；手动挪动窗口后再次切换不会被强扯回去。
- **应用内自动更新**：对接 GitHub Releases（`hinson0/DeskPin`），支持自动/手动检查更新、下载解压校验并一键替换重启。
- **无痛迁移原 Realign 配置**：首次启动若自身尚无布局且本机存在 Realign 的 `layouts.json`，自动复制迁移一份（不改动原 Realign 文件）。

## 快捷键

- `⌃⌥⌘S`：保存当前桌面可见窗口布局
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
DeskPin --list             # 列出当前桌面、显示器与可见标准窗口坐标
DeskPin --save             # 保存当前桌面的显示器组合布局
DeskPin --restore          # 按快捷键目标恢复
DeskPin --restore laptop   # 恢复主屏单屏布局
DeskPin --restore multi    # 恢复多屏布局
```

## 开源致谢与协议

- 上游项目：[hunterphillips/realign](https://github.com/hunterphillips/realign)
- 开源协议：[MIT License](LICENSE)
