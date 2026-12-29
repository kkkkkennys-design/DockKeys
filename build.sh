#!/bin/zsh
set -euo pipefail
cd "${0:A:h}"
OUT="$PWD/build"
APP="$OUT/DockKeys.app"
TARGET="$(uname -m)-apple-macosx26.0"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Integrations/Blender/DockKeysScene.py "$APP/Contents/Resources/"
plutil -lint "$APP/Contents/Info.plist"
if [[ ! -f "$APP/Contents/Resources/AppIcon.icns" || Tools/Icon.swift -nt "$APP/Contents/Resources/AppIcon.icns" ]]; then
  xcrun swift Tools/Icon.swift "$OUT/AppIcon.iconset"
  iconutil -c icns "$OUT/AppIcon.iconset" -o "$APP/Contents/Resources/AppIcon.icns"
fi
xcrun swiftc -swift-version 5 -O -whole-module-optimization -target "$TARGET" -warnings-as-errors Sources/*.swift -o "$APP/Contents/MacOS/DockKeys"
codesign --force --sign - --identifier org.dockkeys.DockKeys "$APP"
codesign --verify --strict --verbose=2 "$APP"
echo "$APP"
