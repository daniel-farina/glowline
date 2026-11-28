#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT="${OUT:-$ROOT/dist}"
APP="$OUT/Glowline.app"
VERSION="$(sed -nE 's/^public let version = "([^"]+)"/\1/p' "$ROOT/Sources/GlowlineCore/Model.swift")"
[[ -n "$VERSION" ]] || { echo "no version in Model.swift" >&2; exit 1; }
BUNDLE_ID="${BUNDLE_ID:-com.glowline.app}"
JOBS="${JOBS:-$(( $(sysctl -n hw.ncpu) * 2 / 3 ))}"

swift build --package-path "$ROOT" -c release -j "$JOBS" --product GlowlineApp
swift build --package-path "$ROOT" -c release -j "$JOBS" --product glowline
BIN="$(swift build --package-path "$ROOT" -c release --show-bin-path)"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources/bin"
cp "$BIN/GlowlineApp" "$APP/Contents/MacOS/Glowline"
cp "$BIN/glowline" "$APP/Contents/Resources/bin/glowline"
cat > "$APP/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleIdentifier</key><string>$BUNDLE_ID</string>
  <key>CFBundleName</key><string>Glowline</string>
  <key>CFBundleDisplayName</key><string>Glowline</string>
  <key>CFBundleExecutable</key><string>Glowline</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$VERSION</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSCalendarsFullAccessUsageDescription</key><string>Glowline shows your next event today as a countdown in the menu bar. Event details stay on this Mac.</string>
  <key>NSCalendarsUsageDescription</key><string>Glowline shows your next event today as a countdown in the menu bar. Event details stay on this Mac.</string>
</dict>
</plist>
EOF
codesign --force --sign - "$APP/Contents/Resources/bin/glowline" 2>/dev/null
codesign --force --sign - "$APP" 2>/dev/null
codesign --verify --strict "$APP"
echo "$APP"
echo "$APP/Contents/Resources/bin/glowline"
