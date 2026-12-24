#!/bin/bash
# Baut eine Notch-Variante als ad-hoc signierte .app und packt sie in eine DMG.
# Nur Apple Silicon (arm64), kein Intel.
#
# Aufruf: bash scripts/build.sh <Version> <stable|dev>
# Beispiel: bash scripts/build.sh 1.0.1 stable   -> dist/Notch.dmg
#           bash scripts/build.sh 1.0.1 dev      -> dist/Notch-DEV.dmg
set -euo pipefail

VERSION="${1:?Version fehlt, z. B. 1.0.1}"
CHANNEL="${2:?Kanal fehlt: stable oder dev}"

case "$CHANNEL" in
  stable) DMG_NAME="Notch.dmg"; DISPLAY_NAME="Notch" ;;
  dev)    DMG_NAME="Notch-DEV.dmg"; DISPLAY_NAME="Notch DEV" ;;
  *) echo "Unbekannter Kanal: $CHANNEL (stable oder dev)"; exit 1 ;;
esac

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DIST="$ROOT/dist"
BUILD="$ROOT/.build-$CHANNEL"
APP="$BUILD/Notch.app"

rm -rf "$BUILD"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$DIST"

# Icon erzeugen (optional, Build laeuft auch ohne weiter)
if python3 "$ROOT/scripts/make_icon.py" "$BUILD/AppIcon.iconset" >/dev/null 2>&1; then
  iconutil -c icns "$BUILD/AppIcon.iconset" -o "$APP/Contents/Resources/AppIcon.icns" || true
fi

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>CFBundleName</key>
	<string>Notch</string>
	<key>CFBundleDisplayName</key>
	<string>$DISPLAY_NAME</string>
	<key>CFBundleIdentifier</key>
	<string>com.github.8accuratebits.notch</string>
	<key>CFBundleVersion</key>
	<string>$VERSION</string>
	<key>CFBundleShortVersionString</key>
	<string>$VERSION</string>
	<key>CFBundleExecutable</key>
	<string>Notch</string>
	<key>CFBundleIconFile</key>
	<string>AppIcon</string>
	<key>CFBundlePackageType</key>
	<string>APPL</string>
	<key>LSMinimumSystemVersion</key>
	<string>12.0</string>
	<key>LSUIElement</key>
	<true/>
	<key>NSHighResolutionCapable</key>
	<true/>
	<key>NotchUpdateChannel</key>
	<string>$CHANNEL</string>
</dict>
</plist>
PLIST

echo "Kompiliere Notch $VERSION ($CHANNEL) fuer arm64..."
swiftc -O \
  -target arm64-apple-macos12.0 \
  -framework AppKit -framework Foundation \
  "$ROOT/Sources/Notch/main.swift" \
  -o "$APP/Contents/MacOS/Notch"

# Ad-hoc signieren, sonst meldet macOS die App als "beschaedigt".
codesign --force --deep --sign - "$APP"
codesign --verify --deep --strict "$APP"
echo "Signatur OK (ad-hoc)."

# DMG mit App + Programme-Verknuepfung
STAGING="$BUILD/dmg"
mkdir -p "$STAGING"
cp -R "$APP" "$STAGING/Notch.app"
ln -s /Applications "$STAGING/Applications"
hdiutil create -volname "Notch" -srcfolder "$STAGING" -ov -format UDZO "$DIST/$DMG_NAME"
echo "Fertig: $DIST/$DMG_NAME"
