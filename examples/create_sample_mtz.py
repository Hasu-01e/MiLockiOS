#!/usr/bin/env python3
"""
Tạo một file theme màn hình khóa Xiaomi chuẩn (.mtz) hoàn chỉnh không cần thư viện ngoài.
Cấu trúc bên trong HyperOS_Minimal.mtz:
  - description.xml
  - wallpaper/default_lock_wallpaper.png
  - lockscreen (file ZIP lồng chuẩn Xiaomi chứa advance/manifest.xml + advance/glass_card.png)
"""
import io
import os
import struct
import zipfile
import zlib


def make_png_rgba(width: int, height: int, pixel_fn) -> bytes:
    """Tạo file ảnh PNG RGBA thuần bằng zlib + struct."""
    raw_rows = bytearray()
    for y in range(height):
        raw_rows.append(0)  # Filter type 0 (None)
        for x in range(width):
            r, g, b, a = pixel_fn(x, y, width, height)
            raw_rows.extend((r, g, b, a))

    def chunk(tag: bytes, data: bytes) -> bytes:
        crc = zlib.crc32(tag + data) & 0xFFFFFFFF
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", crc)

    ihdr = struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0)
    idat = zlib.compress(bytes(raw_rows), level=9)
    return (
        b"\x89PNG\r\n\x1a\n"
        + chunk(b"IHDR", ihdr)
        + chunk(b"IDAT", idat)
        + chunk(b"IEND", b"")
    )


def wallpaper_pixel(x: int, y: int, w: int, h: int):
    nx = x / max(w - 1, 1)
    ny = y / max(h - 1, 1)
    # Gradient phong cách HyperOS Deep Indigo -> Cyan Aurora
    r = int(14 + 38 * (1.0 - ny) + 55 * nx * (1.0 - ny))
    g = int(20 + 75 * (1.0 - abs(ny - 0.35)) + 30 * nx)
    b = int(48 + 135 * (1.0 - ny * 0.7))
    return (min(r, 255), min(g, 255), min(b, 255), 255)


def glass_card_pixel(x: int, y: int, w: int, h: int):
    border = x < 2 or x >= w - 2 or y < 2 or y >= h - 2
    if border:
        return (255, 255, 255, 72)
    return (255, 255, 255, 28)


DESCRIPTION_XML = """<?xml version="1.0" encoding="utf-8"?>
<MIUI-Theme>
    <title>HyperOS Glass Minimal</title>
    <designer>MiLockiOS Demo</designer>
    <author>MiLockiOS Demo</author>
    <version>1.0</version>
    <uiVersion>14</uiVersion>
</MIUI-Theme>
"""

MANIFEST_XML = """<?xml version="1.0" encoding="utf-8"?>
<Lockscreen version="1" frameRate="30" screenWidth="1080">
    <!-- Lớp nền Wallpaper mặc định từ gói .mtz -->
    <Wallpaper />

    <!-- Khối đồng hồ lớn phong cách Xiaomi HyperOS -->
    <Group x="0" y="0">
        <Time x="#screen_width / 2" y="340" align="center" size="210" bold="true" color="#F2FFFFFF" format="HH:mm" />
        <DateTime x="#screen_width / 2" y="590" align="center" size="42" color="#CCFFFFFF" format="EEEE, dd/MM/yyyy" />
    </Group>

    <!-- Thẻ kính mờ hiển thị trạng thái Pin theo thời gian thực -->
    <Group x="0" y="#screen_height - 460">
        <Image src="glass_card.png" x="#screen_width / 2" y="0" w="680" h="150" align="center" />
        <Text x="#screen_width / 2" y="48" align="center" size="38" color="#E6FFFFFF" format="Pin iPhone: %d%%" paras="#battery_level" />
    </Group>

    <!-- Gợi ý mở khóa phía dưới -->
    <Unlocker>
        <NormalState>
            <Text x="#screen_width / 2" y="#screen_height - 150" align="center" size="30" color="#99FFFFFF" text="Vuốt lên để mở khóa • Xiaomi MAML" />
        </NormalState>
    </Unlocker>
</Lockscreen>
"""


def build_sample_mtz(out_path: str) -> None:
    os.makedirs(os.path.dirname(out_path), exist_ok=True)

    # Tạo ảnh nền (270x585 sẽ được scale mượt lên full màn hình) và thẻ kính mờ
    wp_png = make_png_rgba(270, 585, wallpaper_pixel)
    card_png = make_png_rgba(340, 75, glass_card_pixel)

    # 1. Đóng gói file ZIP lồng `lockscreen` đúng chuẩn MIUI/HyperOS
    lockscreen_buf = io.BytesIO()
    with zipfile.ZipFile(lockscreen_buf, "w", compression=zipfile.ZIP_DEFLATED) as lzf:
        lzf.writestr("advance/manifest.xml", MANIFEST_XML.encode("utf-8"))
        lzf.writestr("advance/glass_card.png", card_png)

    # 2. Đóng gói file .mtz hoàn chỉnh
    with zipfile.ZipFile(out_path, "w", compression=zipfile.ZIP_DEFLATED) as mtz:
        mtz.writestr("description.xml", DESCRIPTION_XML.encode("utf-8"))
        mtz.writestr("wallpaper/default_lock_wallpaper.png", wp_png)
        mtz.writestr("lockscreen", lockscreen_buf.getvalue())

    print(f"Created sample Xiaomi MTZ theme: {out_path} ({os.path.getsize(out_path)} bytes)")


if __name__ == "__main__":
    here = os.path.dirname(os.path.abspath(__file__))
    build_sample_mtz(os.path.join(here, "HyperOS_Minimal.mtz"))
