#!/usr/bin/env bash
set -euo pipefail

mkdir -p packages dist

echo "=========================================="
echo " [1/3] Building ROOTFUL (iphoneos-arm)"
echo "=========================================="
make clean
make package FINALPACKAGE=1
cp -f packages/*iphoneos-arm.deb dist/ 2>/dev/null || true

echo "=========================================="
echo " [2/3] Building ROOTLESS (iphoneos-arm64)"
echo "=========================================="
make clean
make package FINALPACKAGE=1 THEOS_PACKAGE_SCHEME=rootless
cp -f packages/*iphoneos-arm64.deb dist/ 2>/dev/null || true

echo "=========================================="
echo " [3/3] Building ROOTHIDE (iphoneos-arm64e)"
echo "=========================================="
make clean
make package FINALPACKAGE=1 THEOS_PACKAGE_SCHEME=roothide
cp -f packages/*iphoneos-arm64e.deb dist/ 2>/dev/null || true

echo "=========================================="
echo " Build hoan tat! 3 goi .deb trong ./dist/:"
echo "=========================================="
ls -lh dist/
