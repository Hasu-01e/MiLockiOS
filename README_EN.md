# MiLockiOS (v1.1.0) — Xiaomi Lockscreen Theme Engine (`.mtz` / MAML) for All iOS Versions

**Language:** [🇻🇳 Tiếng Việt](README.md) | **🇺🇸 English** | [🇨🇳 简体中文](README_ZH.md)

**MiLockiOS** is an iOS jailbreak tweak that lets you import and run Xiaomi MIUI / HyperOS lockscreen themes (`.mtz` / MAML) directly on your iPhone from **Settings**, applying changes **instantly without needing a Respring**.

---

## 📦 Add APT Repository to Sileo / Zebra (Recommended)

**APT Repo URL:**
```text
https://hasu-01e.github.io/MiLockiOS/
```

Open this page in Safari on your iPhone and tap a button below to add the source:

[![Add to Sileo](https://img.shields.io/badge/Add%20to-Sileo-2EC4B6?style=for-the-badge&logo=apple&logoColor=white)](sileo://source/https://hasu-01e.github.io/MiLockiOS/)
[![Add to Zebra](https://img.shields.io/badge/Add%20to-Zebra-111111?style=for-the-badge&logo=apple&logoColor=white)](zbra://sources/add/https://hasu-01e.github.io/MiLockiOS/)

### Compatibility Matrix (iOS & Jailbreak)

| iOS Version | Architectures | Jailbreak Type | Auto-selected `.deb` from Repo |
| :--- | :--- | :--- | :--- |
| **iOS 11 – iOS 12** *(DashBoard)* | `arm64` | Rootful *(unc0ver, checkra1n, Chimera...)* | `iphoneos-arm` |
| **iOS 13 – iOS 14** *(CoverSheet)* | `arm64` / `arm64e` | Rootful *(unc0ver, Taurine, Odyssey, checkra1n)* | `iphoneos-arm` |
| **iOS 15 – iOS 18+** *(CoverSheet / Prominent)* | `arm64` / `arm64e` | Rootful *(palera1n rootful)* | `iphoneos-arm` |
| **iOS 15 – iOS 18+** *(CoverSheet / Prominent)* | `arm64` / `arm64e` | Rootless *(Dopamine, palera1n rootless)* | `iphoneos-arm64` |
| **iOS 15 – iOS 18+** *(CoverSheet / Prominent)* | `arm64e` | RootHide *(Dopamine-RootHide, Bootstrap)* | `iphoneos-arm64e` |

---

## ✨ What's New in v1.1.0
* **Full iOS 11–18+ Support:** Automatically hooks `SBDashBoardViewController` (iOS 10–12) or `CSCoverSheetViewController` (iOS 13–18+), and locks `setHidden:`/`setAlpha:` on both `SBFLockScreenDateView` (iOS 10–15) and `CSProminentDisplayView` (iOS 16–18+) so the stock Apple clock never flickers back.
* **Smart Notification Center Detection:** Automatically detects lock state (`SBLockScreenManager` + `lockstate`) so the lockscreen theme stays hidden when pulling down Notification Center while unlocked.
* **Battery Optimized:** Automatically pauses the render timer when the display turns off (`com.apple.springboard.hasBlankedScreen`), uses a weak timer proxy (zero retain cycles), and caches `NSDateFormatter` instances.
* **Keep Native iPhone Wallpaper Option:** Toggle **Use Wallpaper from `.mtz`** off in Settings if you want to keep your stock iPhone wallpaper/Live Photo under Xiaomi's clock and widgets.
* **Upgraded MAML & `.mtz` Engine:**
  * **Case-insensitive asset lookup** (fixes missing images from Android themes on case-sensitive iOS APFS).
  * Recursive `manifest.xml` discovery (`advance/`, `advance_1080p/`, nested folders) and full Unicode/Chinese/Vietnamese `.mtz` filename support.
  * Supports `<Rectangle>`, `<Circle>`, `#darkmode`, `#time_sys`, `#charge_wire`, comparison/logical/ternary operators (`==`, `!=`, `>=`, `&&`, `||`, `?:`), `digit()`, `clamp()`, multi-branch `ifelse()`, multiple `paras`, and `%%` escaping.
* **Improved Theme Management:** Instant preference sync via `CFPreferences`, background `.mtz` extraction (no UI freeze), and a built-in **Delete Selected Theme** button in Settings.

---

## 📱 How to Use on iPhone

1. Add `https://hasu-01e.github.io/MiLockiOS/` to **Sileo** or **Zebra** → search and install **MiLockiOS** → **Respring**.
2. Download any Xiaomi `.mtz` lockscreen theme to your iPhone (or try the sample theme [HyperOS_Minimal.mtz](https://hasu-01e.github.io/MiLockiOS/HyperOS_Minimal.mtz)).
3. Open **Settings → MiLockiOS (Xiaomi Theme)**:
   - Tap **"Import `.mtz` from Files..."** and pick your `.mtz` file.
   - MiLockiOS automatically unpacks the `.mtz` archive + nested `lockscreen` ZIP, parses `advance/manifest.xml`, and applies it immediately.
4. Lock your iPhone to enjoy your Xiaomi lockscreen (swipe-to-unlock, Face ID / Passcode, and notifications continue to work seamlessly).

### Batch-Copying `.mtz` Files via Filza / SSH
You can also drop multiple `.mtz` files directly into the theme directory (the exact path for your device is always displayed at the bottom of **Settings → MiLockiOS**):
- **Rootful:** `/var/mobile/Library/MiLockiOS/MTZ/`
- **Rootless:** `/var/jb/var/mobile/Library/MiLockiOS/MTZ/`
- **RootHide:** `<.jbroot-XXXX>/var/mobile/Library/MiLockiOS/MTZ/` *(completely hidden from jailbreak detection)*
