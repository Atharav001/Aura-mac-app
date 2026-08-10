#!/bin/bash
set -euo pipefail

APP_NAME="Aura"
CONFIG="${1:-release}"
BINARY=".build/${CONFIG}/${APP_NAME}"
BUNDLE="/tmp/${APP_NAME}.app"
ENTITLEMENTS="Aura/Aura.entitlements"
VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Aura/Info.plist 2>/dev/null || echo "release")"
DMG_PATH="/tmp/${APP_NAME}-${VERSION}.dmg"
ZIP_PATH="/tmp/${APP_NAME}-${VERSION}.zip"
VOLUME_NAME="${APP_NAME}"
ROOT="$(cd "$(dirname "$0")" && pwd)"
cd "$ROOT"

# Ensure a named local signing identity exists (better than bare ad-hoc for local builds).
./scripts/setup-local-signing.sh >/tmp/aura-signing-setup.log 2>&1 || true

SIGN_IDENTITY="${SIGN_IDENTITY:-}"
if [[ -z "$SIGN_IDENTITY" ]]; then
  if security find-identity -v -p codesigning 2>/dev/null | grep -q "Developer ID Application"; then
    SIGN_IDENTITY="$(security find-identity -v -p codesigning | grep "Developer ID Application" | head -1 | sed -E 's/.*"([^"]+)".*/\1/')"
  elif security find-identity -v -p codesigning 2>/dev/null | grep -q "Apple Development"; then
    SIGN_IDENTITY="$(security find-identity -v -p codesigning | grep "Apple Development" | head -1 | sed -E 's/.*"([^"]+)".*/\1/')"
  elif security find-identity -v -p codesigning 2>/dev/null | grep -q "Aura Local"; then
    SIGN_IDENTITY="$(security find-identity -v -p codesigning | grep "Aura Local" | head -1 | sed -E 's/.*"([^"]+)".*/\1/')"
  else
    SIGN_IDENTITY="-"
  fi
fi

sign_path() {
  local path="$1"
  local ents="${2:-}"
  local opts=(--force --sign "${SIGN_IDENTITY}")
  if [[ "$SIGN_IDENTITY" != "-" ]]; then
    opts+=(--options runtime --timestamp)
  fi
  if [[ -n "$ents" && -f "$ents" ]]; then
    opts+=(--entitlements "$ents")
  fi
  codesign "${opts[@]}" "$path" 2>/dev/null \
    || codesign --force --sign - ${ents:+--entitlements "$ents"} "$path"
}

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
if [ -d "Aura/Resources/Sounds" ]; then
  find Aura/Resources/Sounds -maxdepth 1 -type f -exec cp {} "${BUNDLE}/Contents/Resources/" \;
fi

SPM_RES=$(find .build -type d -path "*Aura_Aura.bundle*" 2>/dev/null | head -1)
if [ -n "$SPM_RES" ] && [ -d "$SPM_RES" ]; then
  cp -R "$SPM_RES"/. "${BUNDLE}/Contents/Resources/" 2>/dev/null || true
fi

if command -v xcodegen >/dev/null 2>&1 && [[ -f project.yml ]]; then
  xcodegen generate >/dev/null
fi
if [[ -f "AuraWidgets.xcodeproj/project.pbxproj" ]] && xcodebuild -version >/dev/null 2>&1; then
  echo "==> Building desktop widgets extension..."
  rm -rf .build/WidgetDerivedData/Build/Products/Release/AuraShared.framework
  xcodebuild -project AuraWidgets.xcodeproj \
    -scheme AuraWidgets \
    -configuration Release \
    -derivedDataPath .build/WidgetDerivedData \
    CODE_SIGNING_ALLOWED=NO \
    CODE_SIGNING_REQUIRED=NO \
    ONLY_ACTIVE_ARCH=YES \
    build >/tmp/aura-widgets-release.log 2>&1 || echo "⚠️  Widget build failed — continuing without desktop widgets"
  APPEX=$(find .build/WidgetDerivedData/Build/Products/Release -type d -name "AuraWidgets.appex" 2>/dev/null | head -1)
  if [[ -n "$APPEX" && -d "$APPEX" ]]; then
    rm -rf "${BUNDLE}/Contents/PlugIns/AuraWidgets.appex"
    cp -R "$APPEX" "${BUNDLE}/Contents/PlugIns/AuraWidgets.appex"
    FRAMEWORK=$(find .build/WidgetDerivedData/Build/Products/Release -type d -name "AuraShared.framework" 2>/dev/null | head -1)
    if [[ -n "$FRAMEWORK" ]]; then
      mkdir -p "${BUNDLE}/Contents/Frameworks"
      rm -rf "${BUNDLE}/Contents/Frameworks/AuraShared.framework"
      cp -R "$FRAMEWORK" "${BUNDLE}/Contents/Frameworks/"
      mkdir -p "${BUNDLE}/Contents/PlugIns/AuraWidgets.appex/Contents/Frameworks"
      rm -rf "${BUNDLE}/Contents/PlugIns/AuraWidgets.appex/Contents/Frameworks/AuraShared.framework"
      cp -R "$FRAMEWORK" "${BUNDLE}/Contents/PlugIns/AuraWidgets.appex/Contents/Frameworks/"
    fi
  fi
fi

echo "==> Signing with: ${SIGN_IDENTITY}"
if [[ -d "${BUNDLE}/Contents/PlugIns/AuraWidgets.appex/Contents/Frameworks/AuraShared.framework" ]]; then
  sign_path "${BUNDLE}/Contents/PlugIns/AuraWidgets.appex/Contents/Frameworks/AuraShared.framework"
fi
if [[ -d "${BUNDLE}/Contents/Frameworks/AuraShared.framework" ]]; then
  sign_path "${BUNDLE}/Contents/Frameworks/AuraShared.framework"
fi
sign_path "${BUNDLE}/Contents/MacOS/${APP_NAME}" "${ENTITLEMENTS}"
codesign --force --sign "${SIGN_IDENTITY}" --entitlements "${ENTITLEMENTS}" "${BUNDLE}" 2>/dev/null \
  || codesign --force --sign - --entitlements "${ENTITLEMENTS}" "${BUNDLE}"
if [[ -d "${BUNDLE}/Contents/PlugIns/AuraWidgets.appex" ]]; then
  sign_path "${BUNDLE}/Contents/PlugIns/AuraWidgets.appex" "AuraWidgets/AuraWidgets.entitlements"
fi

xattr -cr "${BUNDLE}" 2>/dev/null || true

echo "==> Creating installer .dmg (Aura.app + Applications folder)..."
chmod +x scripts/create-installer-dmg.sh
DMG_PATH="$(./scripts/create-installer-dmg.sh "${BUNDLE}" "${VOLUME_NAME}" "${DMG_PATH}")"

echo "==> Creating .zip..."
rm -f "${ZIP_PATH}"
ditto -c -k --sequesterRsrc --keepParent "${BUNDLE}" "${ZIP_PATH}"
xattr -cr "${ZIP_PATH}" 2>/dev/null || true

NOTARIZED=false
if [[ "$SIGN_IDENTITY" == *"Developer ID Application"* ]] \
  && [[ -n "${APPLE_ID:-}" && -n "${TEAM_ID:-}" && -n "${APP_PASSWORD:-}" ]]; then
  echo "==> Notarizing (Developer ID + credentials found)..."
  if ./scripts/notarize.sh "${DMG_PATH}"; then
    NOTARIZED=true
  fi
fi

echo ""
echo "✅  .app: ${BUNDLE}"
echo "✅  .dmg: ${DMG_PATH}"
echo "✅  .zip: ${ZIP_PATH}"
echo "Signed with: ${SIGN_IDENTITY}"
if [[ "$NOTARIZED" == true ]]; then
  echo "✅  Notarized and stapled — opens without Gatekeeper warnings."
elif [[ "$SIGN_IDENTITY" == "-" || "$SIGN_IDENTITY" == *"Aura Local"* ]]; then
  echo ""
  echo "⚠️  Ad-hoc / local signature — macOS will show “unidentified developer” after download."
  echo "   For a trusted release that opens without Settings → Open Anyway:"
  echo "   1) Apple Developer Program → create Developer ID Application certificate"
  echo "   2) export SIGN_IDENTITY='Developer ID Application: Your Name (TEAMID)'"
  echo "   3) export APPLE_ID=... TEAM_ID=... APP_PASSWORD=... (app-specific password)"
  echo "   4) ./build-release.sh"
fi
