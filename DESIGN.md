---
name: DeskPin
description: macOS 14+ 多屏多桌面窗口布局工具的暖白卡片台设计系统
colors:
  warm-paper-ground: "#F4EFE6"
  espresso-dark-ground: "#1C1917"
  card-light: "#FFFFFF"
  card-dark: "#272320"
  warm-inset-surface: "#F2ECE2"
  warm-inset-hover: "#E9E1D4"
  screen-canvas-well: "#ECE5D9"
  sand-border: "#E5DACB"
  sand-border-strong: "#D6C7B4"
  espresso-ink: "#2B241F"
  warm-slate-secondary: "#5E524A"
  warm-slate-tertiary: "#695D54"
  persimmon-action: "#E85A2A"
  persimmon-action-dark: "#F26B3A"
  persimmon-soft: "#FFF2EB"
  persimmon-border: "#F4B9A0"
  forest-success: "#2B8A56"
  vermilion-danger: "#C93B2B"
typography:
  brand-title:
    fontFamily: "-apple-system, BlinkMacSystemFont, PingFang SC, sans-serif"
    fontSize: "17px"
    fontWeight: 700
    lineHeight: 1.25
  card-heading:
    fontFamily: "-apple-system, BlinkMacSystemFont, PingFang SC, sans-serif"
    fontSize: "16px"
    fontWeight: 600
    lineHeight: 1.3
  body-row:
    fontFamily: "-apple-system, BlinkMacSystemFont, PingFang SC, sans-serif"
    fontSize: "13px"
    fontWeight: 500
    lineHeight: 1.4
  callout-control:
    fontFamily: "-apple-system, BlinkMacSystemFont, PingFang SC, sans-serif"
    fontSize: "12.5px"
    fontWeight: 500
    lineHeight: 1.35
  caption-metric:
    fontFamily: "-apple-system, BlinkMacSystemFont, PingFang SC, sans-serif"
    fontSize: "11px"
    fontWeight: 500
    lineHeight: 1.3
    fontFeature: "tnum"
rounded:
  window-block: "7px"
  control: "10px"
  inset: "12px"
  card: "16px"
  pill: "999px"
spacing:
  xs: "6px"
  sm: "8px"
  md: "12px"
  lg: "14px"
  xl: "16px"
  window-inset: "18px"
components:
  button-primary:
    backgroundColor: "{colors.persimmon-action}"
    textColor: "{colors.card-light}"
    typography: "{typography.callout-control}"
    rounded: "{rounded.control}"
    padding: "8px 15px"
  button-secondary:
    backgroundColor: "{colors.warm-inset-surface}"
    textColor: "{colors.espresso-ink}"
    typography: "{typography.callout-control}"
    rounded: "{rounded.control}"
    padding: "8px 14px"
  card-panel:
    backgroundColor: "{colors.card-light}"
    textColor: "{colors.espresso-ink}"
    rounded: "{rounded.card}"
    padding: "16px"
  app-row:
    backgroundColor: "{colors.warm-inset-surface}"
    textColor: "{colors.espresso-ink}"
    typography: "{typography.body-row}"
    rounded: "{rounded.control}"
    padding: "8px 11px"
  app-row-highlighted:
    backgroundColor: "{colors.persimmon-soft}"
    textColor: "{colors.espresso-ink}"
    typography: "{typography.body-row}"
    rounded: "{rounded.control}"
    padding: "8px 11px"
---

# Design System: DeskPin

## Overview

**Creative North Star: "暖白卡片台（Warm Card Workbench）"**

DeskPin 的视觉语言围绕「一秒读懂空间归属、一步完成钉固动作」建立：温润纸白底面托起克制的纯白圆角卡片，把多显示器与多桌面（Space）的几何坐标翻译成触手可及的空间工作台。界面主动拒绝传统 macOS 系统设置的冷灰侧边栏套路，也彻底抛弃三层悬停套娃的盲盒式 `NSMenu` 下拉列表与令人困惑的「旧版」工程黑话。

整套界面遵守单一行动色纪律：只有真正可以按下执行、正被选中或正在联动高亮的元素才获得饱和柿红橙（`#E85A2A`），禁用状态完全退回低饱和暖灰。浅色模式呈现柔和纸白，深色模式原生切换为温润深炭褐，所有控件优先采用 macOS 原生语义字体、原生 `Toggle(.switch)` 与系统应用图标。

**Key Characteristics:**
- 暖纸白 / 深炭褐双外观自适应，无冷灰与蓝黑偏移
- 柿红橙唯一行动色，严格服务于主操作、当前选中与双向联动高亮
- 扁平双层结构（白卡 + 温暖凹槽/行条），不堆叠嵌套边框
- 全中文大白话标签配合等宽数字（`monospacedDigit`）呈现分辨率与窗口计数

## Colors

以低疲劳度的暖纸中性色铺底，仅由一抹饱和柿红橙承担全部可操作性与空间聚焦信号。

### Primary
- **柿红橙（Persimmon Action）** (`#E85A2A` 浅色 / `#F26B3A` 深色)：仅用于主操作按钮（保存当前桌面、恢复当前桌面、立即升级）、分段选中计数、屏幕缩略图高亮窗口框及开启状态的原生开关。
- **柔橙高亮底（Persimmon Soft）** (`#FFF2EB` 浅色 / `#3E2419` 深色)：用于悬停或点选某应用时，列表行与左侧缩略屏幕窗口块的双向联动高亮填充。
- **柔橙细边（Persimmon Border）** (`#F4B9A0` 浅色 / `#7E3D24` 深色)：用于联动高亮行与辅助功能权限提示卡的 1pt 边界。

### Neutral
- **暖纸底面（Warm Paper Ground）** (`#F4EFE6` 浅色 / `#1C1917` 深色)：主窗口背景与透明标题栏融合底色。
- **纯白卡片（Card Surface）** (`#FFFFFF` 浅色 / `#272320` 深色)：主工作区左右双栏卡片及分段选中胶囊底色。
- **暖沙凹槽（Warm Inset Surface）** (`#F2ECE2` 浅色 / `#322C28` 深色)：应用列表行、分段轨道、状态胶囊、次级按钮及设置行底色；悬停微深为 `#E9E1D4` / `#3B342F`。
- **屏幕画布底（Screen Canvas Well）** (`#ECE5D9` 浅色 / `#201D1A` 深色)：左侧比例屏幕分布图内的显示器画布背景。
- **暖沙细边（Sand Border）** (`#E5DACB` 浅色 / `#3E3731` 深色)：卡片与画布的 1pt 边界；窗口块边框使用加深一档的 `#D6C7B4` / `#544A41`。
- **浓褐主字（Espresso Ink）** (`#2B241F` 浅色 / `#F5F0E8` 深色)：主标题、应用名称与激活状态正文。
- **暖灰次级字（Warm Slate Secondary / Tertiary）** (`#5E524A` / `#695D54` 浅色，`#B6ACA2` / `#A4998F` 深色)：副标题、分辨率、窗口计数与快捷键说明，确保与暖沙底面保持 ≥ 4.5:1 可读对比度。

### Semantic
- **松绿就绪（Forest Success）** (`#2B8A56` 浅色 / `#4CC38A` 深色)：辅助功能权限就绪指示点与操作成功轻提示图标。
- **朱红警示（Vermilion Danger）** (`#C93B2B` 浅色 / `#F06455` 深色)：行内二次确认清空按钮、悬停移除图标与配置错误提示。

### Named Rules
- **The Action-Only Color Rule.** 柿红橙只出现在用户能直接触发动作、当前已激活开关或正被双向高亮的元素上；一旦按钮处于禁用态，必须完全褪色为暖灰（`#E8E1D6` / `#342F2B`）。

## Typography

**UI & Numeric Font:** macOS 原生系统无衬线字体栈（SF Pro + PingFang SC），配合 `.monospacedDigit()` 确保分辨率（`1920×1080`）、应用数与快捷键对齐稳定，杜绝无意义的等宽字体装饰。

### Hierarchy
- **Brand Title** (`.title3`, Bold, ~17pt)：窗口左上角 `DeskPin` 标识。
- **Card Heading** (`.title3`, Semibold, ~16pt)：主工作区左右卡片标题（如「桌面 2 屏幕分布」「已钉住的应用」「自动归位与快捷键」），与正文拉开清晰级差。
- **Body Row** (`.body`, Medium, ~13pt)：应用行名称与设置项标题。
- **Callout Control** (`.callout`, Medium/Semibold, ~12.5pt)：顶部位置胶囊、桌面分段标签、按钮文案与分组标题。
- **Caption Metric** (`.caption`, Regular/Medium, ≥ 11pt, tabular-nums)：分辨率、窗口数、保存时间戳、副屏徽章与快捷键提示。全界面严格遵守 11pt 字号底线。

## Layout

默认主窗口尺寸为 `860×568`（最小 `780×520`，支持自由缩放），标题栏采用透明融合模式（左侧预留 `68pt` 给 macOS 原生交通灯按钮）：
- **顶栏（36pt 高）**：左「图标徽章 + DeskPin + 实时位置胶囊」，中「动态桌面分段切换器 + 设置」，右「保存当前桌面」唯一饱和主按钮。
- **主体双栏（14pt 栏间距）**：桌面页采用左固定 `344pt` 屏幕分布卡 + 右自适应已钉应用卡；设置页采用等宽双栏卡片（左自动化与快捷键，右已保存屏幕槽位、当前显示器硬件与更新）。
- **底栏（28pt 高）**：左 3 枚原生 `.mini` 开关随时拨动自动化选项，右显示快捷键速查与版本号/更新胶囊。

## Elevation & Depth

以克制的 1pt 暖沙边框（`#E5DACB` / `#3E3731`）与柔和色差层次区分表面，**同一元素只声明一次层次（边框或阴影二选一）**：
- 主卡片、画布与窗口块仅使用 1pt 细边框 + 色阶对比，零阴影；
- 底部悬浮轻提示（Toast）仅使用单层柔和投影（`rgba(0,0,0,0.12)`, radius `12pt`, y `4pt`），不叠加描边。

## Shapes

全界面统一采用 Apple 连续曲率圆角（`.continuous`）：
- 主卡片：`16pt`
- 凹槽与屏幕画布：`10–12pt`
- 按钮与列表行：`10pt`
- 屏幕缩略窗口块：`7pt`
- 状态胶囊、徽章与 Toast：`999pt` 全圆角

## Components

- **Primary / Secondary / Destructive Buttons (`WarmPrimaryButtonStyle` 等)**：柔和圆角（`10pt`），按下带轻快弹性微缩（`0.985`，`spring(0.22, 0.82)`）；禁用态完全退色为暖灰。
- **Space Segmented Switcher**：暖沙轨道（`11pt` 圆角）包裹桌面页签与「设置」入口，选中项以纯白卡片 + 细边凸显，当前所在桌面带 `6pt` 柿红橙定位点，悬停未选中项显式变暖。
- **Proportional Screen Map (`ScreenMapView`)**：签名交互组件。按「外接副屏在上、MacBook 主屏在下」展示真实比例画布，窗口块按真实 `frame` 坐标排布；多窗重叠时仅顶层/高亮窗口展示完整名称与「另叠 N 个窗口」汇总胶囊，避免文字截断，悬停或点选即可与右侧应用列表双向暖橙联动。
- **Pinned App Row**：柔和暖沙圆角条展示真实 `NSWorkspace` 应用图标、应用名、等宽尺寸/窗口数与悬停显红的一键移除按钮 `×`。
- **Native Switches**：设置页采用 `.controlSize(.small)`、底栏采用 `.controlSize(.mini)` 的原生 SwiftUI `.toggleStyle(.switch)` 并着色为柿红橙。
- **Inline Destructive Confirmation**：清空单个桌面与清空历史屏幕槽位均采用原地切换「确认清空 / 取消」，避免打断式的系统模态弹窗。

## Do's and Don'ts

### Do:
- **Do** 坚持把柿红橙（`#E85A2A` / `#F26B3A`）留给真正可执行的行动、激活开关与双向高亮焦点。
- **Do** 用纯中文大白话表达桌面与屏幕状态（如 `MacBook 主屏`、`你在桌面 1 · 已连 2 块屏`），分辨率始终格式化为无逗号的 `1920×1080`。
- **Do** 在桌面切换、空状态与不可恢复场景下如实反映约束（例如当前不在目标桌面时直接提示切到该桌面后再恢复，禁用态彻底去色）。
- **Do** 保持两块显示器缩略画布在 `860×568` 默认窗口内完整可见，零裁切、零滚动挤压。

### Don't:
- **Don't** 在界面里重新引入「通用（旧版）」或无桌面归属的模糊历史分组与提示横幅。
- **Don't** 使用低于 `11pt` 的字号，或在暖沙底面上使用对比度不足 4.5:1 的浅灰文字。
- **Don't** 在卡片内部再嵌套带边框的次级容器，也不要同时给同一元素叠加 1px 描边和柔和投影。
- **Don't** 用手写伪开关或静态小圆点冒充可点击的原生 `Toggle` 开关，也不要使用 emoji 代替 SF Symbols。
