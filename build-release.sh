#!/bin/bash
set -euo pipefail

APP_NAME="Aura"
CONFIG="${1:-release}"
BINARY=".build/${CONFIG}/${APP_NAME}"
BUNDLE="/tmp/${APP_NAME}.app"
ENTITLEMENTS="Aura/Aura.entitlements"
DMG_PATH="/tmp/${APP_NAME}-${CONFIG}.dmg"
VOLUME_NAME="${APP_NAME}"
ROOT="$(cd "$(dirname "$0")" && pwd)"
cd "$ROOT"

SIGN_IDENTITY="${SIGN_IDENTITY:-}"
if [[ -z "$SIGN_IDENTITY" ]]; then
  if security find-identity -v -p codesigning 2>/dev/null | grep -q "Developer ID Application"; then
    SIGN_IDENTITY="$(security find-identity -v -p codesigning | grep "Developer ID Application" | head -1 | sed -E 's/.*"([^"]+)".*/\1/')"
  else
    SIGN_IDENTITY="-"
  fi
fi

echo "==> Building ${CONFIG}..."
swift build -c "${CONFIG}"

echo "==> Creating .app bundle..."
killall "${APP_NAME}" 2>/dev/null || true
rm -rf "${BUNDLE}"

mkdir -p "${BUNDLE}/Contents/MacOS"
mkdir -p "${BUNDLE}/Contents/Resources/Logos"
mkdir -p "${BUNDLE}/Contents/Frameworks"
mkdir -p "${BUNDLE}/Contents/PlugIns"
cp "${BINARY}" "${BUNDLE}/Contents/MacOS/${APP_NAME}"
cp "Aura/Info.plist" "${BUNDLE}/Contents/"

if [ -d "Aura/Resources/Logos" ]; then
  find Aura/Resources/Logos -maxdepth 1 -type f -exec cp {} "${BUNDLE}/Contents/Resources/Logos/" \;
fi
if [ -f "Aura/Resources/Logos/AppIcon.icns" ]; then
  cp "Aura/Resources/Logos/AppIcon.icns" "${BUNDLE}/Contents/Resources/AppIcon.icns"
fi

SPM_RES=$(find .build -type d -path "*Aura_Aura.bundle*" 2>/dev/null | head -1)
if [ -n "$SPM_RES" ] && [ -d "$SPM_RES" ]; then
  cp -R "$SPM_RES"/. "${BUNDLE}/Contents/Resources/" 2>/dev/null || true
fi
if [ -f "Aura/Resources/Logos/AppIcon.icns" ]; then
  cp "Aura/Resources/Logos/AppIcon.icns" "${BUNDLE}/Contents/Resources/AppIcon.icns"
fi

if command -v xcodegen >/dev/null 2>&1 && [[ -f project.yml ]]; then
  xcodegen generate
fi
if [[ -f "AuraWidgets.xcodeproj/project.pbxproj" ]]; then
  echo "==> Building desktop widgets extension..."
  xcodebuild -project AuraWidgets.xcodeproj \
    -scheme AuraWidgets \
    -configuration Release \
    -derivedDataPath .build/WidgetDerivedData \
    CODE_SIGN_IDENTITY="-" \
    AD_HOC_CODE_SIGNING_ALLOWED=YES \
    ONLY_ACTIVE_ARCH=NO \
    build | tail -20 || echo "⚠️  Widget build failed — continuing without desktop widgets"
  APPEX=$(find .build/WidgetDerivedData -type d -name "AuraWidgets.appex" 2>/dev/null | head -1)
  if [[ -n "$APPEX" && -d "$APPEX" ]]; then
    rm -rf "${BUNDLE}/Contents/PlugIns/AuraWidgets.appex"
    cp -R "$APPEX" "${BUNDLE}/Contents/PlugIns/AuraWidgets.appex"
    # Also copy AuraShared.framework next to the appex if present
    FRAMEWORK=$(find .build/WidgetDerivedData -type d -name "AuraShared.framework" 2>/dev/null | head -1)
    if [[ -n "$FRAMEWORK" ]]; then
      mkdir -p "${BUNDLE}/Contents/Frameworks"
      rm -rf "${BUNDLE}/Contents/Frameworks/AuraShared.framework"
      cp -R "$FRAMEWORK" "${BUNDLE}/Contents/Frameworks/"
      mkdir -p "${BUNDLE}/Contents/PlugIns/AuraWidgets.appex/Contents/Frameworks"
      cp -R "$FRAMEWORK" "${BUNDLE}/Contents/PlugIns/AuraWidgets.appex/Contents/Frameworks/" 2>/dev/null || true
    fi
  fi
fi

echo "==> Signing with: ${SIGN_IDENTITY}"
CODESIGN_OPTS=(--force --deep --sign "${SIGN_IDENTITY}" --entitlements "${ENTITLEMENTS}")
if [[ "$SIGN_IDENTITY" != "-" ]]; then
  CODESIGN_OPTS+=(--options runtime --timestamp)
fi

if [[ -d "${BUNDLE}/Contents/Frameworks/AuraShared.framework" ]]; then
  codesign --force --sign "${SIGN_IDENTITY}" "${BUNDLE}/Contents/Frameworks/AuraShared.framework" || true
fi
if [[ -d "${BUNDLE}/Contents/PlugIns/AuraWidgets.appex" ]]; then
  codesign --force --deep --sign "${SIGN_IDENTITY}" \
    --entitlements "AuraWidgets/AuraWidgets.entitlements" \
    "${BUNDLE}/Contents/PlugIns/AuraWidgets.appex" || true
fi
codesign "${CODESIGN_OPTS[@]}" "${BUNDLE}/Contents/MacOS/${APP_NAME}"
codesign "${CODESIGN_OPTS[@]}" "${BUNDLE}"

xattr -cr "${BUNDLE}" 2>/dev/null || true
./scripts/fix-gatekeeper.sh "${BUNDLE}" >/dev/null 2>&1 || true

echo "==> Creating .dmg..."
rm -f "${DMG_PATH}"
hdiutil create -volname "${VOLUME_NAME}" -srcfolder "${BUNDLE}" -ov -format UDZO "${DMG_PATH}"
xattr -cr "${DMG_PATH}" 2>/dev/null || true

echo ""
echo "✅  .app: ${BUNDLE}"
echo "✅  .dmg: ${DMG_PATH}"
echo "Signed with: ${SIGN_IDENTITY}"
if [[ "$SIGN_IDENTITY" == "-" ]]; then
  echo ""
  echo "⚠️  Ad-hoc signature only. For Gatekeeper-trusted distribution:"
  echo "   export SIGN_IDENTITY='Developer ID Application: Your Name (TEAMID)'"
  echo "   ./build-release.sh && ./scripts/notarize.sh ${DMG_PATH}"
fi
