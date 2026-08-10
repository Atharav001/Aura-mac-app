#!/bin/bash
# Build a macOS installer DMG with Aura.app + Applications symlink.
set -euo pipefail

APP_PATH="${1:-}"
VOLUME_NAME="${2:-Aura}"
OUTPUT_DMG="${3:-}"

if [[ -z "$APP_PATH" || ! -d "$APP_PATH" ]]; then
  echo "Usage: $0 /path/to/Aura.app [VolumeName] [/path/to/output.dmg]"
  exit 1
fi

if [[ -z "$OUTPUT_DMG" ]]; then
  OUTPUT_DMG="/tmp/${VOLUME_NAME}-installer.dmg"
fi

STAGING="$(mktemp -d /tmp/aura-dmg-staging.XXXXXX)"
trap 'rm -rf "$STAGING" 2>/dev/null || true' EXIT

cp -R "$APP_PATH" "${STAGING}/Aura.app"
ln -s /Applications "${STAGING}/Applications"

rm -f "$OUTPUT_DMG"
hdiutil create \
  -volname "$VOLUME_NAME" \
  -srcfolder "$STAGING" \
  -ov \
  -format UDZO \
  -imagekey zlib-level=9 \
  "$OUTPUT_DMG" >/dev/null

xattr -cr "$OUTPUT_DMG" 2>/dev/null || true
echo "$OUTPUT_DMG"
