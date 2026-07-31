#!/bin/bash
# Clears macOS quarantine so a locally built Aura.app can launch without
# "unidentified developer" friction. For permanent trust on other Macs,
# use Developer ID + notarization (see scripts/notarize.sh).
set -euo pipefail

APP_PATH="${1:-/tmp/Aura.app}"

if [[ ! -d "$APP_PATH" ]]; then
  echo "App not found: $APP_PATH"
  echo "Usage: $0 /path/to/Aura.app"
  exit 1
fi

echo "==> Removing quarantine attributes from $APP_PATH"
xattr -cr "$APP_PATH" 2>/dev/null || true
xattr -d com.apple.quarantine "$APP_PATH" 2>/dev/null || true

# Clear quarantine on nested appex / frameworks too
find "$APP_PATH" -exec xattr -c {} \; 2>/dev/null || true

echo "==> Ad-hoc re-sign (keeps entitlements)"
ENTITLEMENTS="$(cd "$(dirname "$0")/.." && pwd)/Aura/Aura.entitlements"
if [[ -f "$ENTITLEMENTS" ]]; then
  codesign --force --deep --sign - --entitlements "$ENTITLEMENTS" "$APP_PATH"
else
  codesign --force --deep --sign - "$APP_PATH"
fi

echo ""
echo "✅ Gatekeeper quarantine cleared."
echo "   Open with: open \"$APP_PATH\""
echo ""
echo "Note: You currently have no Developer ID certificate installed."
echo "For a permanent fix that works after downloading a DMG on any Mac:"
echo "  1) Join Apple Developer Program"
echo "  2) Create a Developer ID Application certificate"
echo "  3) Run: SIGN_IDENTITY='Developer ID Application: Your Name (TEAMID)' ./build-release.sh"
echo "  4) Run: ./scripts/notarize.sh /tmp/Aura-release.dmg"
