#!/bin/bash
# Notarize a signed Aura DMG with Apple. Requires:
#   - Developer ID Application signature already applied
#   - App-specific password + team ID
#
# Usage:
#   APPLE_ID=you@example.com TEAM_ID=XXXXXXXXXX APP_PASSWORD=xxxx-xxxx-xxxx-xxxx \
#     ./scripts/notarize.sh /tmp/Aura-release.dmg
set -euo pipefail

DMG_PATH="${1:-}"
if [[ -z "$DMG_PATH" || ! -f "$DMG_PATH" ]]; then
  echo "Usage: APPLE_ID=... TEAM_ID=... APP_PASSWORD=... $0 /path/to/Aura.dmg"
  exit 1
fi

: "${APPLE_ID:?Set APPLE_ID}"
: "${TEAM_ID:?Set TEAM_ID}"
: "${APP_PASSWORD:?Set APP_PASSWORD (app-specific password)}"

echo "==> Submitting for notarization: $DMG_PATH"
xcrun notarytool submit "$DMG_PATH" \
  --apple-id "$APPLE_ID" \
  --team-id "$TEAM_ID" \
  --password "$APP_PASSWORD" \
  --wait

echo "==> Stapling ticket"
xcrun stapler staple "$DMG_PATH"

echo "==> Assessing Gatekeeper"
spctl --assess --type open --context context:primary-signature -v "$DMG_PATH" || true

echo "✅ Notarization complete: $DMG_PATH"
