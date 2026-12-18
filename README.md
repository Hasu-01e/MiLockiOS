# MiLockiOS (v1.1.0) — Chạy Theme Màn Hình Khóa Xiaomi (`.mtz` / MAML) trên mọi iOS

**Ngôn ngữ / Language / 语言:** **🇻🇳 Tiếng Việt** | [🇺🇸 English](README_EN.md) | [🇨🇳 简体中文](README_ZH.md)

**MiLockiOS** là tweak Jailbreak cho phép bạn tải bất kỳ file theme màn hình khóa Xiaomi (`.mtz`) nào về iPhone, nạp trực tiếp trong **Cài đặt (Settings)** và hiển thị ngay trên màn hình khóa iOS **mà không cần Respring**.

---

## 📦 Thêm Repo vào Sileo / Zebra (Khuyên dùng)

**Link Repo APT:**
```text
https://hasu-01e.github.io/MiLockiOS/
```

Mở trang này trên Safari iPhone và bấm trực tiếp nút bên dưới để thêm nguồn:

[![Thêm vào Sileo](https://img.shields.io/badge/Thêm%20vào-Sileo-2EC4B6?style=for-the-badge&logo=apple&logoColor=white)](sileo://source/https://hasu-01e.github.io/MiLockiOS/)
[![Thêm vào Zebra](https://img.shields.io/badge/Thêm%20vào-Zebra-111111?style=for-the-badge&logo=apple&logoColor=white)](zbra://sources/add/https://hasu-01e.github.io/MiLockiOS/)

### Bảng tương thích mọi phiên bản iOS & Jailbreak

| Phiên bản iOS | Kiến trúc hỗ trợ | Loại Jailbreak | Gói `.deb` tự chọn từ Repo |
| :--- | :--- | :--- | :--- |
| **iOS 11 – iOS 12** *(DashBoard)* | `arm64` | Rootful *(unc0ver, checkra1n, Chimera...)* | `iphoneos-arm` |
| **iOS 13 – iOS 14** *(CoverSheet)* | `arm64` / `arm64e` | Rootful *(unc0ver, Taurine, Odyssey, checkra1n)* | `iphoneos-arm` |
| **iOS 15 – iOS 18+** *(CoverSheet / Prominent)* | `arm64` / `arm64e` | Rootful *(palera1n rootful)* | `iphoneos-arm` |
| **iOS 15 – iOS 18+** *(CoverSheet / Prominent)* | `arm64` / `arm64e` | Rootless *(Dopamine, palera1n rootless)* | `iphoneos-arm64` |
| **iOS 15 – iOS 18+** *(CoverSheet / Prominent)* | `arm64e` | RootHide *(Dopamine-RootHide, Bootstrap)* | `iphoneos-arm64e` |

---

## ✨ Có gì mới ở v1.1.0?
* **Hỗ trợ toàn diện iOS 11–18+:** Tự động chọn đúng hook cho cả `SBDashBoardViewController` (iOS 10–12) lẫn `CSCoverSheetViewController` (iOS 13–18+), đồng thời khóa chặt `setHidden:`/`setAlpha:` trên cả `SBFLockScreenDateView` (iOS 10–15) và `CSProminentDisplayView` (iOS 16–18+) để đồng hồ mặc định không bị nháy hiện lại.
* **Không hiển thị nhầm ở Trung tâm thông báo:** Tự phát hiện trạng thái khóa máy (`SBLockScreenManager` + `lockstate`) để giữ nguyên độ mờ gốc khi kéo Notification Center lúc đang mở máy.
* **Tối ưu pin tuyệt đối:** Tự động dừng bộ đếm khi tắt màn hình (`com.apple.springboard.hasBlankedScreen`), dùng weak proxy cho `NSTimer` (không rò rỉ bộ nhớ) và cache sẵn `NSDateFormatter`.
* **Tuỳ chọn giữ hình nền gốc của iPhone:** Có nút bật/tắt **Dùng hình nền trong gói .mtz** nếu bạn chỉ muốn dùng đồng hồ & widget Xiaomi đè lên hình nền iOS.
* **Nâng cấp Engine MAML & `.mtz`:**
  * Tìm ảnh **không phân biệt chữ hoa/thường** (chấm dứt lỗi mất hình từ theme Android trên hệ thống tệp APFS của iOS).
  * Tìm `manifest.xml` đệ quy (`advance/`, `advance_1080p/`, thư mục lồng) và hỗ trợ tên file `.mtz` tiếng Việt / tiếng Trung.
  * Hỗ trợ thẻ `<Rectangle>`, `<Circle>`, biến `#darkmode`, `#time_sys`, `#charge_wire`, toán tử so sánh/logic (`==`, `!=`, `>=`, `&&`, `||`, `?:`), hàm `digit()`, `clamp()`, `ifelse()` nhiều nhánh và sửa lỗi escape `%%` + nhiều tham số `paras`.
* **Quản lý Theme tiện lợi hơn:** Đồng bộ tức thì qua `CFPreferences`, nạp file `.mtz` ở luồng nền không đơ máy và thêm nút **Xóa theme đang chọn** ngay trong Cài đặt.

---

## 📱 Cách sử dụng trên iPhone

1. Thêm nguồn `https://hasu-01e.github.io/MiLockiOS/` vào **Sileo** hoặc **Zebra** → tìm và cài **MiLockiOS** → **Respring**.
2. Tải bất kỳ file theme Xiaomi `.mtz` nào về máy (hoặc tải file mẫu [HyperOS_Minimal.mtz](https://hasu-01e.github.io/MiLockiOS/HyperOS_Minimal.mtz)).
3. Mở **Cài đặt (Settings) → MiLockiOS (Xiaomi Theme)**:
   - Bấm **"Chọn & Nạp file .mtz từ Tệp (Files)..."** và chọn file `.mtz` vừa tải.
   - Tweak sẽ tự giải nén cấu trúc `.mtz` + gói `lockscreen` lồng bên trong, đọc `advance/manifest.xml` và áp dụng ngay lập tức!
4. Khóa màn hình để trải nghiệm màn hình khóa Xiaomi.

### Chép nhiều theme `.mtz` cùng lúc qua Filza / SSH
Đường dẫn thực tế trên máy bạn luôn hiển thị ở cuối trang **Cài đặt → MiLockiOS**:
- **Rootful:** `/var/mobile/Library/MiLockiOS/MTZ/`
- **Rootless:** `/var/jb/var/mobile/Library/MiLockiOS/MTZ/`
- **RootHide:** `<.jbroot-XXXX>/var/mobile/Library/MiLockiOS/MTZ/` *(ẩn hoàn toàn khỏi các app ngân hàng/game quét Jailbreak)*
