#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CONFIG="${CONFIG:-$ROOT/companion/Local.xcconfig}"
OUT="${OUT:-$ROOT/dist}"
APP="$OUT/Glowline.app"
WORK="${WORK:-$ROOT/.build/signing}"

[[ -f "$CONFIG" ]] || { echo "Missing $CONFIG. Copy companion/Local.xcconfig.example to companion/Local.xcconfig and fill it in." >&2; exit 1; }
setting() { sed -nE "s/^[[:space:]]*$1[[:space:]]*=[[:space:]]*([^[:space:]]+).*/\1/p" "$CONFIG" | tail -1; }
TEAM="$(setting DEVELOPMENT_TEAM)"
PREFIX="$(setting BUNDLE_PREFIX)"
[[ -n "$TEAM" && "$TEAM" != "ABCDE12345" ]] || { echo "Set DEVELOPMENT_TEAM in $CONFIG to your Apple team id." >&2; exit 1; }
[[ -n "$PREFIX" && "$PREFIX" != "com.example" ]] || { echo "Set BUNDLE_PREFIX in $CONFIG to a prefix you own, for example com.yourname." >&2; exit 1; }
command -v xcodegen >/dev/null || { echo "xcodegen is needed to ask Xcode for a signing profile (brew install xcodegen)." >&2; exit 1; }
BUNDLE_ID="$PREFIX.glowline"
CONTAINER="iCloud.$PREFIX.glowline"

rm -rf "$WORK"
mkdir -p "$WORK/Stub"
cat > "$WORK/Stub/main.swift" <<'SWIFT'
import AppKit

NSApplication.shared.run()
SWIFT
cat > "$WORK/Glowline.entitlements" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>com.apple.developer.icloud-container-identifiers</key>
  <array><string>$CONTAINER</string></array>
  <key>com.apple.developer.icloud-services</key>
  <array><string>CloudKit</string></array>
  <key>com.apple.developer.aps-environment</key>
  <string>development</string>
</dict>
</plist>
PLIST
cat > "$WORK/project.yml" <<YML
name: GlowlineSigning
options:
  deploymentTarget:
    macOS: "14.0"
targets:
  Glowline:
    type: application
    platform: macOS
    sources: [Stub]
    settings:
      base:
        PRODUCT_NAME: Glowline
        PRODUCT_BUNDLE_IDENTIFIER: $BUNDLE_ID
        DEVELOPMENT_TEAM: $TEAM
        CODE_SIGN_STYLE: Automatic
        CODE_SIGN_ENTITLEMENTS: Glowline.entitlements
        GENERATE_INFOPLIST_FILE: YES
        ENABLE_HARDENED_RUNTIME: NO
        SWIFT_VERSION: "5.0"
YML
(cd "$WORK" && xcodegen generate --quiet)

echo "==> asking Xcode for a signing profile for $BUNDLE_ID with $CONTAINER"
xcodebuild -project "$WORK/GlowlineSigning.xcodeproj" -scheme Glowline -configuration Debug \
  -destination "platform=macOS" -derivedDataPath "$WORK/derived" \
  -allowProvisioningUpdates -allowProvisioningDeviceRegistration build > "$WORK/xcodebuild.log" 2>&1 \
  || { grep -E "error:" "$WORK/xcodebuild.log" >&2 || tail -20 "$WORK/xcodebuild.log" >&2; exit 1; }
STUB="$WORK/derived/Build/Products/Debug/Glowline.app"
PROFILE="$STUB/Contents/embedded.provisionprofile"
[[ -f "$PROFILE" ]] || { echo "Xcode signed the stub without a provisioning profile; cannot continue." >&2; exit 1; }
codesign -d --entitlements - --xml "$STUB" 2>/dev/null > "$WORK/signed.entitlements"
plutil -remove "com\.apple\.security\.get-task-allow" "$WORK/signed.entitlements" 2>/dev/null || true
grep -q "$CONTAINER" "$WORK/signed.entitlements" || { echo "The profile does not carry $CONTAINER." >&2; exit 1; }
(cd "$WORK" && codesign -d --extract-certificates=cert "$STUB" 2>/dev/null)
IDENTITY="$(shasum -a 1 "$WORK/cert0" | awk '{print toupper($1)}')"

echo "==> building Glowline"
BUNDLE_ID="$BUNDLE_ID" OUT="$OUT" "$ROOT/scripts/bundle.sh" >/dev/null
cp "$PROFILE" "$APP/Contents/embedded.provisionprofile"
codesign --force --sign "$IDENTITY" --timestamp=none "$APP/Contents/Resources/bin/glowline" 2>/dev/null
codesign --force --sign "$IDENTITY" --timestamp=none --entitlements "$WORK/signed.entitlements" "$APP" 2>/dev/null
codesign --verify --strict "$APP"
rm -rf "$WORK"
echo "$APP"
echo "$APP/Contents/Resources/bin/glowline"
