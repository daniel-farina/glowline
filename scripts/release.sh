#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT="${OUT:-$ROOT/dist/release}"
WORK="${WORK:-$ROOT/.build/release-work}"
SCRATCH="${SCRATCH:-$ROOT/.build/release-universal}"
BUNDLE_ID="${BUNDLE_ID:-com.glowline.app}"
JOBS="${JOBS:-$(( $(sysctl -n hw.ncpu) * 2 / 3 ))}"

RELEASE_ENV="${RELEASE_ENV:-$HOME/.config/glowline/release.env}"
if [[ -f "$RELEASE_ENV" ]]; then set -a; . "$RELEASE_ENV"; set +a; fi

log() { printf '==> %s\n' "$*" >&2; }
die() { printf 'error: %s\n' "$*" >&2; exit 1; }

VERSION="$(sed -nE 's/^public let version = "([^"]+)"/\1/p' "$ROOT/Sources/GlowlineCore/Model.swift")"
[[ -n "$VERSION" ]] || die "no version in Sources/GlowlineCore/Model.swift"

if [[ -z "${SIGN_IDENTITY:-}" ]]; then
  found="$(security find-identity -v -p codesigning | sed -nE 's/.*"(Developer ID Application: [^"]+)".*/\1/p' | sort -u)"
  [[ -n "$found" ]] || die "no Developer ID Application identity in the keychain; set SIGN_IDENTITY"
  [[ "$(printf '%s\n' "$found" | wc -l | tr -d ' ')" == 1 ]] || die "several Developer ID Application identities found; set SIGN_IDENTITY to one of them"
  SIGN_IDENTITY="$found"
fi
security find-identity -v -p codesigning | grep -qF "\"$SIGN_IDENTITY\"" || die "signing identity not found in the keychain"

NOTARY_AUTH=()
notary_args() {
  if [[ -n "${NOTARY_PROFILE:-}" ]]; then
    NOTARY_AUTH=(--keychain-profile "$NOTARY_PROFILE"); return 0
  fi
  local f="${NOTARY_ENV:-$HOME/.config/glowline/notary.env}"
  if [[ -z "${APPLE_API_KEY:-}" && -f "$f" ]]; then set -a; . "$f"; set +a; fi
  if [[ -n "${APPLE_API_KEY:-}" && -n "${APPLE_API_KEY_ID:-}" && -n "${APPLE_API_ISSUER:-}" ]]; then
    [[ -f "$APPLE_API_KEY" ]] || die "APPLE_API_KEY does not point at a .p8 file"
    NOTARY_AUTH=(--key "$APPLE_API_KEY" --key-id "$APPLE_API_KEY_ID" --issuer "$APPLE_API_ISSUER"); return 0
  fi
  return 1
}
if [[ -z "${SKIP_NOTARIZE:-}" ]]; then
  notary_args || die "no notary credentials: set NOTARY_PROFILE, or APPLE_API_KEY, APPLE_API_KEY_ID and APPLE_API_ISSUER, or write $HOME/.config/glowline/notary.env"
fi

notarize() {
  local f="$1" json id status
  log "notarizing $(basename "$f")"
  json="$(xcrun notarytool submit "$f" "${NOTARY_AUTH[@]}" --output-format json)" || die "notarytool submit failed for $(basename "$f"): $json"
  id="$(printf '%s' "$json" | sed -nE 's/.*"id"[[:space:]]*:[[:space:]]*"([^"]+)".*/\1/p' | head -1)"
  [[ -n "$id" ]] || die "notarytool gave no submission id for $(basename "$f"): $json"
  xcrun notarytool wait "$id" "${NOTARY_AUTH[@]}" --timeout "${NOTARY_TIMEOUT:-1h}" >/dev/null || true
  json="$(xcrun notarytool info "$id" "${NOTARY_AUTH[@]}" --output-format json || true)"
  status="$(printf '%s' "$json" | sed -nE 's/.*"status"[[:space:]]*:[[:space:]]*"([^"]+)".*/\1/p' | head -1)"
  log "notarytool: ${status:-no status} $(basename "$f")"
  if [[ "$status" != "Accepted" ]]; then
    xcrun notarytool log "$id" "${NOTARY_AUTH[@]}" >&2 || true
    die "notarization of $(basename "$f") ended as ${status:-unknown}"
  fi
}

log "building Glowline $VERSION for arm64 and x86_64"
for product in GlowlineApp glowline; do
  swift build --package-path "$ROOT" --scratch-path "$SCRATCH" -c release -j "$JOBS" \
    --arch arm64 --arch x86_64 --product "$product" >&2
done
BIN="$SCRATCH/apple/Products/Release"
[[ -x "$BIN/GlowlineApp" && -x "$BIN/glowline" ]] || die "universal build products not found in $BIN"

rm -rf "$WORK"
mkdir -p "$WORK/app" "$OUT"
APP="$WORK/app/Glowline.app"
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
  <key>NSHumanReadableCopyright</key><string>MIT License</string>
  <key>NSCalendarsFullAccessUsageDescription</key><string>Glowline shows your next event today as a countdown in the menu bar. Event details stay on this Mac.</string>
  <key>NSCalendarsUsageDescription</key><string>Glowline shows your next event today as a countdown in the menu bar. Event details stay on this Mac.</string>
</dict>
</plist>
EOF
cat > "$WORK/app.entitlements" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>com.apple.security.personal-information.calendars</key><true/>
</dict>
</plist>
EOF

log "signing with Developer ID"
codesign --force --options runtime --timestamp --sign "$SIGN_IDENTITY" \
  --identifier "$BUNDLE_ID.cli" "$APP/Contents/Resources/bin/glowline"
codesign --force --options runtime --timestamp --sign "$SIGN_IDENTITY" \
  --identifier "$BUNDLE_ID" --entitlements "$WORK/app.entitlements" "$APP"
codesign --verify --deep --strict "$APP"

ZIP="$OUT/Glowline-$VERSION.zip"
DMG="$OUT/Glowline-$VERSION.dmg"
rm -f "$ZIP" "$DMG" "$OUT/SHA256SUMS"

if [[ -z "${SKIP_NOTARIZE:-}" ]]; then
  ditto -c -k --keepParent "$APP" "$WORK/notarize.zip"
  notarize "$WORK/notarize.zip"
  xcrun stapler staple -q "$APP"
fi
ditto -c -k --keepParent "$APP" "$ZIP"

log "building $(basename "$DMG")"
DMGROOT="$WORK/dmg"
mkdir -p "$DMGROOT"
ditto "$APP" "$DMGROOT/Glowline.app"
ln -s /Applications "$DMGROOT/Applications"
hdiutil create -quiet -volname "Glowline $VERSION" -srcfolder "$DMGROOT" -fs HFS+ -format UDZO -imagekey zlib-level=9 -ov "$DMG"
codesign --force --timestamp --sign "$SIGN_IDENTITY" --identifier "$BUNDLE_ID.dmg" "$DMG"
if [[ -z "${SKIP_NOTARIZE:-}" ]]; then
  notarize "$DMG"
  xcrun stapler staple -q "$DMG"
fi

(cd "$OUT" && shasum -a 256 "$(basename "$DMG")" "$(basename "$ZIP")" > SHA256SUMS)

log "verifying"
codesign --verify --deep --strict "$APP" && echo "codesign app: ok"
codesign --verify --strict "$DMG" && echo "codesign dmg: ok"
echo "archs app: $(lipo -archs "$APP/Contents/MacOS/Glowline")"
echo "archs cli: $(lipo -archs "$APP/Contents/Resources/bin/glowline")"
if [[ -z "${SKIP_NOTARIZE:-}" ]]; then
  spctl -a -vv "$APP" 2>&1 | sed -E 's/^origin=.*/origin=(Developer ID identity)/'
  spctl -a -t open --context context:primary-signature -vv "$DMG" 2>&1 | sed -E 's/^origin=.*/origin=(Developer ID identity)/'
  xcrun stapler validate -q "$APP" && echo "stapler app: ok"
  xcrun stapler validate -q "$DMG" && echo "stapler dmg: ok"
fi

rm -rf "$WORK"
ls -lh "$OUT"
