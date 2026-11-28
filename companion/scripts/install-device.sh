#!/usr/bin/env bash
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/.." && pwd)"
CONFIG="$ROOT/Local.xcconfig"
BUILD="${BUILD_DIR:-$ROOT/build}"

[[ -f "$CONFIG" ]] || { echo "Missing $CONFIG. Copy Local.xcconfig.example to Local.xcconfig and fill it in." >&2; exit 1; }
setting() { sed -nE "s/^[[:space:]]*$1[[:space:]]*=[[:space:]]*([^[:space:]]+).*/\1/p" "$CONFIG" | tail -1; }
TEAM="$(setting DEVELOPMENT_TEAM)"
PREFIX="$(setting BUNDLE_PREFIX)"
[[ -n "$TEAM" && "$TEAM" != "ABCDE12345" ]] || { echo "Set DEVELOPMENT_TEAM in Local.xcconfig to your Apple team id." >&2; exit 1; }
[[ -n "$PREFIX" && "$PREFIX" != "com.example" ]] || { echo "Set BUNDLE_PREFIX in Local.xcconfig to a prefix you own, for example com.yourname." >&2; exit 1; }

DEVICE="${1:-}"
if [[ -z "$DEVICE" ]]; then
  LIST="$(mktemp)"
  xcrun devicectl list devices --json-output "$LIST" >/dev/null
  DEVICE="$(/usr/bin/python3 - "$LIST" <<'PY'
import json, sys
devices = json.load(open(sys.argv[1])).get("result", {}).get("devices", [])
phones = [d for d in devices
          if d.get("hardwareProperties", {}).get("deviceType") == "iPhone"
          and d.get("connectionProperties", {}).get("pairingState") == "paired"
          and d.get("connectionProperties", {}).get("tunnelState") != "unavailable"]
print(phones[0]["identifier"] if len(phones) == 1 else "")
PY
)"
  rm -f "$LIST"
  [[ -n "$DEVICE" ]] || { echo "Could not pick one connected iPhone. Run: xcrun devicectl list devices, then pass the identifier as the first argument." >&2; exit 1; }
fi

if command -v xcodegen >/dev/null; then (cd "$ROOT/iOS" && xcodegen generate --quiet); fi

build() {
  xcodebuild -project "$ROOT/iOS/GlowlineCompanion.xcodeproj" -scheme Glowline \
    -configuration Release -destination "generic/platform=iOS" \
    -derivedDataPath "$BUILD" -allowProvisioningUpdates "$@" build
}
echo "==> building for $PREFIX.glowline.companion, team $TEAM"
LOG="$(mktemp)"
PUSH=yes
if [[ -n "${NO_PUSH:-}" ]] || ! build > "$LOG" 2>&1; then
  if [[ -z "${NO_PUSH:-}" ]] && ! grep -q "aps-environment\|Push Notifications" "$LOG"; then
    cat "$LOG"
    rm -f "$LOG"
    exit 65
  fi
  PUSH=no
  echo "==> the signing profile has no push capability, building without the silent push"
  build CODE_SIGN_ENTITLEMENTS=Glowline/GlowlineNoPush.entitlements > "$LOG" 2>&1 || { cat "$LOG"; rm -f "$LOG"; exit 65; }
fi
rm -f "$LOG"

APP="$BUILD/Build/Products/Release-iphoneos/Glowline.app"
[[ -d "$APP" ]] || { echo "Build finished without $APP" >&2; exit 1; }
echo "==> installing on $DEVICE"
xcrun devicectl device install app --device "$DEVICE" "$APP"
echo "Installed. Open Glowline on the iPhone and tap Continue."
if [[ "$PUSH" == no ]]; then
  echo "Built without the silent push: water logged on the Mac is written to Health when the app next runs, not within seconds."
  echo "To add the push, sign in to your Apple account in Xcode, Settings, Accounts, and run this script again."
fi
