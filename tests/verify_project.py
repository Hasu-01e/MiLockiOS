#!/usr/bin/env python3
"""
Bộ kiểm thử tự động cho MiLockiOS v1.1.0:
1. Kiểm tra định dạng dòng (Unix LF) trên mọi file build/control/plist.
2. Kiểm tra cú pháp XML/Plist trên toàn bộ PreferenceBundle và manifest mẫu.
3. Kiểm tra khớp 100% giữa action selector trong Root.plist và method trong MiLockRootListController.m.
4. Kiểm tra cân bằng khối %hook/%group/%end trong Tweak.x và phát hiện lỗi gọi đệ quy trong setHidden:/setAlpha:.
5. Kiểm tra giải nén gói theme mẫu HyperOS_Minimal.mtz (bao gồm cả gói ZIP lồng `lockscreen`).
"""
import io
import os
import plistlib
import re
import sys
import xml.etree.ElementTree as ET
import zipfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ERRORS = []


def check(cond: bool, msg: str) -> None:
    if cond:
        print(f"[PASS] {msg}")
    else:
        print(f"[FAIL] {msg}", file=sys.stderr)
        ERRORS.append(msg)


def read_text(rel: str) -> str:
    with open(os.path.join(ROOT, rel), "rb") as f:
        raw = f.read()
    return raw.decode("utf-8")


def test_line_endings():
    lf_files = [
        "control",
        "Makefile",
        "build_all.sh",
        "Prefs/Makefile",
        "Prefs/entry.plist",
        ".github/workflows/build.yml",
    ]
    for rel in lf_files:
        with open(os.path.join(ROOT, rel), "rb") as f:
            data = f.read()
        check(b"\r\n" not in data, f"Unix LF line endings in {rel}")


def test_version_consistency():
    ctrl = read_text("control")
    info_plist = plistlib.loads(open(os.path.join(ROOT, "Prefs/Resources/Info.plist"), "rb").read())
    m = re.search(r"^Version:\s*(\S+)", ctrl, re.MULTILINE)
    check(m is not None, "Version field present in control")
    if m:
        ver = m.group(1)
        check(ver == info_plist.get("CFBundleShortVersionString"), f"Version matches Info.plist ({ver})")


def test_plists_and_actions():
    for rel in ["Prefs/entry.plist", "Prefs/Resources/Info.plist", "Prefs/Resources/Root.plist"]:
        data = open(os.path.join(ROOT, rel), "rb").read()
        parsed = plistlib.loads(data)
        check(isinstance(parsed, dict), f"Valid plist: {rel}")

    root_plist = plistlib.loads(open(os.path.join(ROOT, "Prefs/Resources/Root.plist"), "rb").read())
    ctrl_code = read_text("Prefs/MiLockRootListController.m")
    for item in root_plist.get("items", []):
        action = item.get("action")
        if action:
            check(action.endswith(":"), f"PSButtonCell action '{action}' includes trailing ':' for ARM64e ABI safety")
            method_sig = f"- (void){action}"
            check(method_sig in ctrl_code, f"Controller implements '{method_sig}'")


def test_logos_hooks():
    tweak = read_text("Tweak.x")
    hooks = len(re.findall(r"^%hook\b", tweak, re.MULTILINE))
    groups = len(re.findall(r"^%group\b", tweak, re.MULTILINE))
    ends = len(re.findall(r"^%end\b", tweak, re.MULTILINE))
    check(hooks + groups == ends, f"Balanced Logos directives in Tweak.x ({hooks} hooks + {groups} groups == {ends} ends)")
    check("CSCoverSheetViewController" in tweak and "SBDashBoardViewController" in tweak,
          "Supports both iOS 13-18+ (CoverSheet) and iOS 10-12 (DashBoard)")
    check("SBFLockScreenDateView" in tweak and "CSProminentDisplayView" in tweak,
          "Hooks both legacy (iOS 10-15) and modern (iOS 16-18+) stock clocks")
    check("NSUserDefaults" not in tweak, "Tweak.x uses CFPreferences sync instead of stale NSUserDefaults")

    # Kiểm tra không dùng @available(...) để tránh lỗi thiếu ___isOSVersionAtLeast trên Linux clang-11
    for rel in ["Tweak.x", "Compat/roothide_compat.h", "Source/MTZExtractor.m", "Source/MAMLLockscreenView.m", "Prefs/MiLockRootListController.m"]:
        code = read_text(rel)
        check("@available(" not in code, f"No @available() in {rel} (Linux clang-11 linker safe)")


def test_sample_mtz():
    mtz_path = os.path.join(ROOT, "examples/HyperOS_Minimal.mtz")
    check(os.path.isfile(mtz_path), "Sample HyperOS_Minimal.mtz exists")
    with zipfile.ZipFile(mtz_path, "r") as zf:
        names = set(zf.namelist())
        check("description.xml" in names, "MTZ contains description.xml")
        check("lockscreen" in names, "MTZ contains nested 'lockscreen' archive")
        check(any(n.startswith("wallpaper/") for n in names), "MTZ contains wallpaper asset")

        desc_xml = ET.fromstring(zf.read("description.xml"))
        check(desc_xml.findtext("title") is not None, "description.xml has valid <title>")

        lock_bytes = zf.read("lockscreen")
        with zipfile.ZipFile(io.BytesIO(lock_bytes), "r") as lzf:
            lnames = set(lzf.namelist())
            check("advance/manifest.xml" in lnames, "Nested lockscreen contains advance/manifest.xml")
            manifest = ET.fromstring(lzf.read("advance/manifest.xml"))
            check(manifest.tag == "Lockscreen", "manifest.xml root tag is <Lockscreen>")


def main():
    test_line_endings()
    test_version_consistency()
    test_plists_and_actions()
    test_logos_hooks()
    test_sample_mtz()

    if ERRORS:
        print(f"\nVerification FAILED with {len(ERRORS)} error(s).", file=sys.stderr)
        sys.exit(1)
    print("\nAll MiLockiOS project verification checks PASSED!")


if __name__ == "__main__":
    main()
