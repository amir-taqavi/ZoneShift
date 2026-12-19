#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/../.." && pwd)"
LINUX_DIR="$ROOT_DIR/linux"
BUILD_DIR="$LINUX_DIR/build"
DIST_DIR="$BUILD_DIR/dist"
DEB_STAGE="$BUILD_DIR/deb_stage"
VERSION="1.0.0"
ARCH="$(dpkg --print-architecture 2>/dev/null || echo amd64)"

echo "==> 1/4 Running automated Ubuntu tests (TZ isolation, Flatpak, /proc, Qt6 offscreen UI)..."
export PYTHONPATH="$LINUX_DIR"
export QT_QPA_PLATFORM=offscreen
python3 -m unittest discover -s "$LINUX_DIR/tests" -v

echo "==> 2/4 Building standalone ZoneShift binary with PyInstaller..."
rm -rf "$BUILD_DIR"
mkdir -p "$BUILD_DIR"

pyinstaller \
    --noconfirm \
    --clean \
    --onedir \
    --windowed \
    --name zoneshift \
    --paths "$LINUX_DIR" \
    --distpath "$DIST_DIR" \
    --workpath "$BUILD_DIR/work" \
    --specpath "$BUILD_DIR" \
    --collect-data tzdata \
    "$LINUX_DIR/zoneshift/main.py"

echo "==> 3/4 Assembling Ubuntu .deb package (ZoneShift-Ubuntu-${ARCH}.deb)..."
mkdir -p \
    "$DEB_STAGE/DEBIAN" \
    "$DEB_STAGE/opt/zoneshift" \
    "$DEB_STAGE/usr/bin" \
    "$DEB_STAGE/usr/share/applications" \
    "$DEB_STAGE/usr/share/icons/hicolor/512x512/apps"

cp -a "$DIST_DIR/zoneshift/." "$DEB_STAGE/opt/zoneshift/"
ln -sf /opt/zoneshift/zoneshift "$DEB_STAGE/usr/bin/zoneshift"

if [[ -f "$ROOT_DIR/assets/icon.png" ]]; then
    cp "$ROOT_DIR/assets/icon.png" "$DEB_STAGE/usr/share/icons/hicolor/512x512/apps/zoneshift.png"
fi

cat > "$DEB_STAGE/usr/share/applications/zoneshift.desktop" << 'EOF'
[Desktop Entry]
Type=Application
Name=ZoneShift
GenericName=Per-App Time Zones
Comment=Run individual Ubuntu & Linux apps in different time zones without changing the system clock
Exec=/usr/bin/zoneshift
Icon=zoneshift
Terminal=false
Categories=Utility;Clock;System;
Keywords=timezone;clock;time;zone;utc;telegram;chrome;
StartupWMClass=zoneshift
EOF

cat > "$DEB_STAGE/DEBIAN/control" << EOF
Package: zoneshift
Version: ${VERSION}
Section: utils
Priority: optional
Architecture: ${ARCH}
Maintainer: Amirreza Taqavi <a.r.taqavi@gmail.com>
Depends: libgl1, libegl1, libxkbcommon-x11-0, libxcb-cursor0, libxcb-icccm4, libxcb-image0, libxcb-keysyms1, libxcb-randr0, libxcb-render-util0, libxcb-shape0, libxcb-xinerama0, libdbus-1-3
Homepage: https://github.com/amir-taqavi/ZoneShift
Description: Per-App Time Zones for Ubuntu & Linux
 Run individual desktop applications (APT, Snap, Flatpak, AppImage) in
 different IANA time zones without modifying your system clock or needing sudo.
EOF

DEB_PATH="$BUILD_DIR/ZoneShift-Ubuntu-${ARCH}.deb"
dpkg-deb --build --root-owner-group "$DEB_STAGE" "$DEB_PATH"
dpkg-deb --info "$DEB_PATH"

echo "==> 4/4 Packaging portable archive (ZoneShift-Linux-x86_64.tar.gz)..."
TAR_PATH="$BUILD_DIR/ZoneShift-Linux-x86_64.tar.gz"
tar -C "$DIST_DIR" -czf "$TAR_PATH" zoneshift

echo "==> Done! Ubuntu packages created:"
echo "    DEB: $DEB_PATH"
echo "    TAR: $TAR_PATH"
