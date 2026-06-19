#!/bin/bash
# Costruisce TouchDawn.app (universale arm64 + x86_64) e lo impacchetta in un
# .dmg pronto per la distribuzione/download (es. GitHub Releases).
#
# A differenza di make_app.sh, NON installa in /Applications: produce solo
# l'artefatto scaricabile in Packaging/dist/.
#
# Uso:  ./Packaging/make_dmg.sh
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

APP_NAME="TouchDawn"
PKG="Packaging"
DIST="$PKG/dist"
BUILD_DIR=".build/release"
APP="$BUILD_DIR/$APP_NAME.app"
DMG="$DIST/$APP_NAME.dmg"

echo "==> Build release universale (arm64 + x86_64)"
swift build -c release --triple arm64-apple-macosx
swift build -c release --triple x86_64-apple-macosx
ARM_BIN="$(swift build -c release --triple arm64-apple-macosx --show-bin-path)"
X86_BIN="$(swift build -c release --triple x86_64-apple-macosx --show-bin-path)"

echo "==> Genero l'icona"
ICONSET="$PKG/$APP_NAME.iconset"
rm -rf "$ICONSET"
swift "$PKG/make_icon.swift" "$ICONSET" >/dev/null
iconutil -c icns "$ICONSET" -o "$PKG/AppIcon.icns"

echo "==> Assemblo il bundle"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$PKG/Info.plist"   "$APP/Contents/Info.plist"
cp "$PKG/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"

echo "==> Unisco le due architetture in un binario universale"
lipo -create -output "$APP/Contents/MacOS/$APP_NAME" \
    "$ARM_BIN/$APP_NAME" "$X86_BIN/$APP_NAME"
lipo -info "$APP/Contents/MacOS/$APP_NAME"

echo "==> Firma ad-hoc"
codesign --force --deep --sign - "$APP" 2>/dev/null \
    || echo "   (codesign non riuscito, l'app gira comunque in locale)"

echo "==> Creo il .dmg"
mkdir -p "$DIST"
rm -f "$DMG"
STAGING="$(mktemp -d)"
cp -R "$APP" "$STAGING/"
ln -s /Applications "$STAGING/Applications"
hdiutil create \
    -volname "$APP_NAME" \
    -srcfolder "$STAGING" \
    -fs HFS+ \
    -format UDZO \
    -ov \
    "$DMG" >/dev/null
rm -rf "$STAGING"

echo ""
echo "Fatto: $DMG"
du -h "$DMG" | cut -f1 | sed 's/^/   Dimensione: /'
