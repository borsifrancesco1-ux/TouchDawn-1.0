#!/bin/bash
# Costruisce TouchDawn.app (bundle macOS) e lo installa in /Applications.
# - Avviabile da Launchpad / cartella Applicazioni.
# - Nessuna icona nel Dock (LSUIElement), resta solo nella menu bar in alto.
#
# Uso:  ./Packaging/make_app.sh
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

APP_NAME="TouchDawn"
BUILD_DIR=".build/release"
PKG="Packaging"
APP="$BUILD_DIR/$APP_NAME.app"

echo "==> Build release universale (arm64 + x86_64)"
# Niente 'swift build --arch arm64 --arch x86_64': quella modalità richiede Xcode
# completo (XCBuild.framework). Con i soli Command Line Tools si compila ogni
# architettura separatamente (cross-compile via --triple) e si uniscono con lipo.
# Le triple sono senza versione: vale il minimo .macOS(.v12) di Package.swift.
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
cp "$PKG/Info.plist"                 "$APP/Contents/Info.plist"
cp "$PKG/AppIcon.icns"              "$APP/Contents/Resources/AppIcon.icns"

echo "==> Unisco le due architetture in un binario universale"
lipo -create -output "$APP/Contents/MacOS/$APP_NAME" \
    "$ARM_BIN/$APP_NAME" "$X86_BIN/$APP_NAME"
lipo -info "$APP/Contents/MacOS/$APP_NAME"

echo "==> Firma ad-hoc"
codesign --force --sign - "$APP" 2>/dev/null || echo "   (codesign non riuscito, l'app gira comunque in locale)"

echo "==> Installo in /Applications"
DEST="/Applications/$APP_NAME.app"
rm -rf "$DEST"
cp -R "$APP" "$DEST"
# Ricarica la cache delle icone/Launchpad.
touch "$DEST"

echo "Fatto: $DEST"
echo "Aprila da Launchpad o con: open -a $APP_NAME"
