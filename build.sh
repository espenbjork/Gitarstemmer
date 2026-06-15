#!/bin/bash
# Bygger Gitarstemmer.app fra Swift-kildene. Krever bare Command Line Tools.
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
APPNAME="Gitarstemmer"
OUT="$HERE/build"
APP="$OUT/$APPNAME.app"
MACOS="$APP/Contents/MacOS"

echo "==> Rydder"
rm -rf "$OUT"
mkdir -p "$MACOS"

echo "==> Kompilerer Swift"
swiftc -O -swift-version 5 -parse-as-library \
  -framework SwiftUI -framework AppKit -framework AVFoundation \
  -framework CoreAudio -framework AudioToolbox \
  -o "$MACOS/$APPNAME" \
  "$HERE/Sources/"*.swift

echo "==> Skriver Info.plist"
cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key><string>en</string>
  <key>CFBundleName</key><string>Gitarstemmer</string>
  <key>CFBundleDisplayName</key><string>Gitarstemmer</string>
  <key>CFBundleIdentifier</key><string>net.betulae.gitarstemmer</string>
  <key>CFBundleExecutable</key><string>Gitarstemmer</string>
  <key>CFBundleLocalizations</key>
  <array><string>en</string><string>nb</string></array>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSPrincipalClass</key><string>NSApplication</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.music</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>NSMicrophoneUsageDescription</key>
  <string>Gitarstemmer listens to your guitar through the selected input to show tuning.</string>
</dict>
</plist>
PLIST

printf 'APPL????' > "$APP/Contents/PkgInfo"

echo "==> Kopierer app-ikon"
mkdir -p "$APP/Contents/Resources"
if [ -f "$HERE/AppIcon.icns" ]; then
  cp "$HERE/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"
else
  echo "   (AppIcon.icns mangler – hopper over. Lag det med tools/MakeIcon.swift)"
fi

echo "==> Kopierer språkfiler (en, nb)"
if compgen -G "$HERE/Localization/*.lproj" > /dev/null; then
  cp -R "$HERE/Localization/"*.lproj "$APP/Contents/Resources/"
else
  echo "   (ingen Localization/*.lproj funnet)"
fi

echo "==> Signerer (ad-hoc)"
codesign --force --sign - --identifier net.betulae.gitarstemmer "$APP"

echo "==> Ferdig: $APP"
