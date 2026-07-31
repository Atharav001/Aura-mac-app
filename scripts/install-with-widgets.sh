#!/bin/bash
# Build Aura + WidgetKit extension, install to /Applications, register widgets.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

APP_NAME="Aura"
BUNDLE_TMP="/tmp/${APP_NAME}.app"
BUNDLE_APP="/Applications/${APP_NAME}.app"
ENTITLEMENTS="Aura/Aura.entitlements"
BINARY=".build/debug/${APP_NAME}"

echo "==> Building Aura (SPM)..."
swift build

echo "==> Building WidgetKit extension..."
if command -v xcodegen >/dev/null 2>&1; then
  xcodegen generate >/dev/null
fi
rm -rf .build/WidgetDerivedData
xcodebuild -project AuraWidgets.xcodeproj \
  -scheme AuraWidgets \
  -configuration Release \
  -derivedDataPath .build/WidgetDerivedData \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  ONLY_ACTIVE_ARCH=YES \
  build | tail -5

APPEX=$(find .build/WidgetDerivedData/Build/Products/Release -type d -name "AuraWidgets.appex" 2>/dev/null | head -1)
if [[ -z "$APPEX" || ! -d "$APPEX" ]]; then
  echo "❌ AuraWidgets.appex not found"
  exit 1
fi
echo "==> Found appex: $APPEX"

echo "==> Assembling app bundle..."
killall "${APP_NAME}" 2>/dev/null || true
rm -rf "${BUNDLE_TMP}"
mkdir -p "${BUNDLE_TMP}/Contents/MacOS"
mkdir -p "${BUNDLE_TMP}/Contents/Resources/Logos"
mkdir -p "${BUNDLE_TMP}/Contents/Resources/Sounds"
mkdir -p "${BUNDLE_TMP}/Contents/Frameworks"
mkdir -p "${BUNDLE_TMP}/Contents/PlugIns"

cp "${BINARY}" "${BUNDLE_TMP}/Contents/MacOS/${APP_NAME}"
cp "Aura/Info.plist" "${BUNDLE_TMP}/Contents/"

if [ -d "Aura/Resources/Logos" ]; then
  find Aura/Resources/Logos -maxdepth 1 -type f -exec cp {} "${BUNDLE_TMP}/Contents/Resources/Logos/" \;
fi
if [ -d "Aura/Resources/Sounds" ]; then
  find Aura/Resources/Sounds -maxdepth 1 -type f -exec cp {} "${BUNDLE_TMP}/Contents/Resources/Sounds/" \;
fi
if [ -f "Aura/Resources/Logos/AppIcon.icns" ]; then
  cp "Aura/Resources/Logos/AppIcon.icns" "${BUNDLE_TMP}/Contents/Resources/AppIcon.icns"
fi
SPM_RES=$(find .build -type d -path "*Aura_Aura.bundle*" 2>/dev/null | head -1)
if [ -n "$SPM_RES" ] && [ -d "$SPM_RES" ]; then
  cp -R "$SPM_RES"/. "${BUNDLE_TMP}/Contents/Resources/" 2>/dev/null || true
fi
if [ -f "Aura/Resources/Logos/AppIcon.icns" ]; then
  cp "Aura/Resources/Logos/AppIcon.icns" "${BUNDLE_TMP}/Contents/Resources/AppIcon.icns"
fi

# Embed extension (+ nested AuraShared.framework if present)
cp -R "$APPEX" "${BUNDLE_TMP}/Contents/PlugIns/AuraWidgets.appex"
FRAMEWORK=$(find .build/WidgetDerivedData/Build/Products/Release -type d -name "AuraShared.framework" 2>/dev/null | head -1)
if [[ -n "$FRAMEWORK" ]]; then
  mkdir -p "${BUNDLE_TMP}/Contents/Frameworks"
  rm -rf "${BUNDLE_TMP}/Contents/Frameworks/AuraShared.framework"
  cp -R "$FRAMEWORK" "${BUNDLE_TMP}/Contents/Frameworks/"
  mkdir -p "${BUNDLE_TMP}/Contents/PlugIns/AuraWidgets.appex/Contents/Frameworks"
  rm -rf "${BUNDLE_TMP}/Contents/PlugIns/AuraWidgets.appex/Contents/Frameworks/AuraShared.framework"
  cp -R "$FRAMEWORK" "${BUNDLE_TMP}/Contents/PlugIns/AuraWidgets.appex/Contents/Frameworks/"
fi

echo "==> Signing (ad-hoc)..."
# Sign deepest first
if [[ -d "${BUNDLE_TMP}/Contents/PlugIns/AuraWidgets.appex/Contents/Frameworks/AuraShared.framework" ]]; then
  codesign --force --sign - \
    "${BUNDLE_TMP}/Contents/PlugIns/AuraWidgets.appex/Contents/Frameworks/AuraShared.framework"
fi
if [[ -d "${BUNDLE_TMP}/Contents/Frameworks/AuraShared.framework" ]]; then
  codesign --force --sign - \
    "${BUNDLE_TMP}/Contents/Frameworks/AuraShared.framework"
fi
codesign --force --deep --sign - \
  --entitlements "AuraWidgets/AuraWidgets.entitlements" \
  "${BUNDLE_TMP}/Contents/PlugIns/AuraWidgets.appex"
codesign --force --deep --sign - \
  --entitlements "${ENTITLEMENTS}" \
  "${BUNDLE_TMP}/Contents/MacOS/${APP_NAME}"
codesign --force --deep --sign - \
  --entitlements "${ENTITLEMENTS}" \
  "${BUNDLE_TMP}"

xattr -cr "${BUNDLE_TMP}" 2>/dev/null || true

echo "==> Installing to ${BUNDLE_APP} (required for Widget Gallery)..."
rm -rf "${BUNDLE_APP}"
cp -R "${BUNDLE_TMP}" "${BUNDLE_APP}"
xattr -cr "${BUNDLE_APP}" 2>/dev/null || true

# Re-sign after copy to Applications
codesign --force --deep --sign - \
  --entitlements "${ENTITLEMENTS}" \
  "${BUNDLE_APP}"

echo "==> Launching Aura..."
open "${BUNDLE_APP}"
sleep 2

# Nudge WidgetKit to rescan
./scripts/reload-widgets.sh 2>/dev/null || true

echo ""
echo "✅ Installed: ${BUNDLE_APP}"
echo "   PlugIns: $(ls "${BUNDLE_APP}/Contents/PlugIns" 2>/dev/null || echo missing)"
echo ""
echo "Add widgets:"
echo "  1. Keep Aura running (menu bar icon)."
echo "  2. Right-click desktop → Edit Widgets"
echo "  3. Search: Aura"
echo ""
echo "If Aura still doesn't appear, sign into Xcode with your Apple ID"
echo "(Xcode → Settings → Accounts → +) so a development certificate is created,"
echo "then re-run this script."
