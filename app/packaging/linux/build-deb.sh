#!/usr/bin/env bash
# Build a .deb package from the Flutter Linux release bundle.
# Usage: build-deb.sh <version> <bundle-dir> <out-dir>
set -euo pipefail

VERSION="$1"
BUNDLE="$2"
OUT="$3"
PKG="veyak_${VERSION}_amd64"

ROOT="$(mktemp -d)/$PKG"
mkdir -p "$ROOT/DEBIAN" \
         "$ROOT/usr/lib/veyak" \
         "$ROOT/usr/bin" \
         "$ROOT/usr/share/applications" \
         "$ROOT/usr/share/icons/hicolor/256x256/apps"

cp -r "$BUNDLE"/* "$ROOT/usr/lib/veyak/"
ln -s ../lib/veyak/veyak "$ROOT/usr/bin/veyak"
cp "$(dirname "$0")/com.iamdhakrey.veyak.desktop" "$ROOT/usr/share/applications/com.iamdhakrey.veyak.desktop"
cp "$(dirname "$0")/../../assets/icon.png" "$ROOT/usr/share/icons/hicolor/256x256/apps/veyak.png"

INSTALLED_SIZE=$(du -sk "$ROOT/usr" | cut -f1)

cat > "$ROOT/DEBIAN/control" <<EOF
Package: veyak
Version: $VERSION
Section: devel
Priority: optional
Architecture: amd64
Installed-Size: $INSTALLED_SIZE
Maintainer: Hrithik Dhakrey <dhakreyhrithik@gmail.com>
Homepage: https://github.com/iamdhakrey/veyak
Description: Native multi-protocol API studio
 Blazing-fast, offline-first API studio for HTTP, WebSocket,
 GraphQL and gRPC — built with Flutter & Rust.
EOF

mkdir -p "$OUT"
dpkg-deb --build "$ROOT" "$OUT/$PKG.deb"
echo "Built $OUT/$PKG.deb"
