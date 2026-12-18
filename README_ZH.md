# MiLockiOS (v1.1.0) — 在全版本 iOS 上运行小米锁屏主题（`.mtz` / MAML）

**语言 / Language:** [🇻🇳 Tiếng Việt](README.md) | [🇺🇸 English](README_EN.md) | **🇨🇳 简体中文**

**MiLockiOS** 是一款 iOS 越狱插件，支持直接导入并运行小米 MIUI / HyperOS（澎湃OS）锁屏主题文件（`.mtz` / MAML）。只需在 iPhone **设置** 中选择 `.mtz` 文件即可即时生效，**无需注销（Respring）**。

---

## 📦 添加源到 Sileo / Zebra（推荐）

**APT 软件源地址：**
```text
https://hasu-01e.github.io/MiLockiOS/
```

使用 iPhone Safari 打开本页面，点击下方按钮一键添加源：

[![添加到 Sileo](https://img.shields.io/badge/添加到-Sileo-2EC4B6?style=for-the-badge&logo=apple&logoColor=white)](sileo://source/https://hasu-01e.github.io/MiLockiOS/)
[![添加到 Zebra](https://img.shields.io/badge/添加到-Zebra-111111?style=for-the-badge&logo=apple&logoColor=white)](zbra://sources/add/https://hasu-01e.github.io/MiLockiOS/)

### 全版本 iOS 与越狱环境支持一览

| iOS 版本 | 支持架构 | 越狱类型 | 软件源自动匹配的 `.deb` |
| :--- | :--- | :--- | :--- |
| **iOS 11 – iOS 12** *(DashBoard)* | `arm64` | Rootful 有根 *(unc0ver, checkra1n, Chimera...)* | `iphoneos-arm` |
| **iOS 13 – iOS 14** *(CoverSheet)* | `arm64` / `arm64e` | Rootful 有根 *(unc0ver, Taurine, Odyssey, checkra1n)* | `iphoneos-arm` |
| **iOS 15 – iOS 18+** *(CoverSheet / Prominent)* | `arm64` / `arm64e` | Rootful 有根 *(palera1n rootful)* | `iphoneos-arm` |
| **iOS 15 – iOS 18+** *(CoverSheet / Prominent)* | `arm64` / `arm64e` | Rootless 无根 *(Dopamine, palera1n rootless)* | `iphoneos-arm64` |
| **iOS 15 – iOS 18+** *(CoverSheet / Prominent)* | `arm64e` | RootHide 隐根 *(Dopamine-RootHide, Bootstrap)* | `iphoneos-arm64e` |

---

## ✨ v1.1.0 更新亮点
* **全面兼容 iOS 11–18+：** 自动适配 `SBDashBoardViewController`（iOS 10–12）与 `CSCoverSheetViewController`（iOS 13–18+），并在 `SBFLockScreenDateView`（iOS 10–15）和 `CSProminentDisplayView`（iOS 16–18+）上锁定隐藏状态，彻底避免系统原时钟闪烁重现。
* **智能区分锁屏与通知中心：** 自动检测设备锁屏状态（`SBLockScreenManager` + `lockstate`），解锁状态下下拉通知中心时自动隐藏锁屏主题，保留 iOS 原生高斯模糊效果。
* **极致省电优化：** 息屏时通过 `com.apple.springboard.hasBlankedScreen` 自动暂停刷新定时器；采用弱引用代理（Weak Proxy）杜绝内存泄漏，并缓存 `NSDateFormatter` 降低 CPU 占用。
* **支持保留 iPhone 原生壁纸：** 在设置中可关闭「使用 `.mtz` 内置壁纸」，仅将小米时钟与小组件叠加在你的 iPhone 原生壁纸上方。
* **MAML 与 `.mtz` 引擎全面升级：**
  * **不区分大小写查找图片资源**：完美解决安卓主题在 iOS APFS 区分大小写文件系统下丢图的问题。
  * 递归自动查找 `manifest.xml`（兼容 `advance/`、`advance_1080p/` 及多层目录），完美支持中文/越南语 `.mtz` 文件名。
  * 新增支持 `<Rectangle>`、`<Circle>`、`#darkmode`、`#time_sys`、`#charge_wire`，支持完整比较/逻辑/三目运算符（`==`、`!=`、`>=`、`&&`、`||`、`?:`）、`digit()`、`clamp()`、多分支 `ifelse()`、多参数 `paras` 以及 `%%` 转义。
* **更便捷的主题管理：** 采用 `CFPreferences` 实时同步配置、后台异步解压大型 `.mtz` 不卡顿，并内置一键删除当前主题功能。

---

## 📱 iPhone 使用教程

1. 在 **Sileo** 或 **Zebra** 中添加源 `https://hasu-01e.github.io/MiLockiOS/` → 搜索并安装 **MiLockiOS** → **注销（Respring）**。
2. 将任意小米 `.mtz` 锁屏主题下载到 iPhone 的「文件」App 中（或下载内置示例主题 [HyperOS_Minimal.mtz](https://hasu-01e.github.io/MiLockiOS/HyperOS_Minimal.mtz)）。
3. 打开 **设置 → MiLockiOS (Xiaomi Theme)**：
   - 点击 **导入 `.mtz` 文件** 按钮，选择你下载的 `.mtz` 主题。
   - 插件会自动解压外层 `.mtz` 及内嵌的 `lockscreen` 压缩包，解析 `advance/manifest.xml` 并立即应用！
4. 锁定屏幕即可体验小米锁屏主题（不影响上滑解锁、面容 ID / 密码解锁及锁屏通知）。

### 通过 Filza / SSH 批量导入 `.mtz` 主题
你也可以直接将多个 `.mtz` 文件复制到以下目录（具体路径会实时显示在 **设置 → MiLockiOS** 页面底部）：
- **Rootful（有根）：** `/var/mobile/Library/MiLockiOS/MTZ/`
- **Rootless（无根）：** `/var/jb/var/mobile/Library/MiLockiOS/MTZ/`
- **RootHide（隐根）：** `<.jbroot-XXXX>/var/mobile/Library/MiLockiOS/MTZ/` *（完全隐藏在隐根目录内，规避越狱检测）*
