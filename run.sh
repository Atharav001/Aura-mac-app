#!/bin/bash
set -euo pipefail

APP_NAME="Aura"
BUNDLE="/tmp/${APP_NAME}.app"
INSTALL="/Applications/${APP_NAME}.app"
BINARY=".build/debug/${APP_NAME}"
ENTITLEMENTS="Aura/Aura.entitlements"
ROOT="$(cd "$(dirname "$0")" && pwd)"
cd "$ROOT"

# Ensure a named local signing identity exists (better for WidgetKit than ad-hoc).
./scripts/setup-local-signing.sh >/tmp/aura-signing-setup.log 2>&1 || true

# Prefer Apple Development → Developer ID → Aura Local → ad-hoc.
# Same identity must sign the app AND widget for App Group sharing to work.
SIGN_IDENTITY="${SIGN_IDENTITY:-}"
if [[ -z "$SIGN_IDENTITY" ]]; then
  if security find-identity -v -p codesigning 2>/dev/null | grep -q "Apple Development"; then
    SIGN_IDENTITY="$(security find-identity -v -p codesigning | grep "Apple Development" | head -1 | sed -E 's/.*"([^"]+)".*/\1/')"
  elif security find-identity -v -p codesigning 2>/dev/null | grep -q "Developer ID Application"; then
    SIGN_IDENTITY="$(security find-identity -v -p codesigning | grep "Developer ID Application" | head -1 | sed -E 's/.*"([^"]+)".*/\1/')"
  elif security find-identity -v -p codesigning 2>/dev/null | grep -q "Aura Local"; then
    SIGN_IDENTITY="$(security find-identity -v -p codesigning | grep "Aura Local" | head -1 | sed -E 's/.*"([^"]+)".*/\1/')"
  else
    SIGN_IDENTITY="-"
  fi
fi
echo "==> Selected signing identity: ${SIGN_IDENTITY}"

swift build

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
mkdir -p "${BUNDLE}/Contents/Resources/Sounds"
if [ -d "Aura/Resources/Sounds" ]; then
  find Aura/Resources/Sounds -maxdepth 1 -type f -exec cp {} "${BUNDLE}/Contents/Resources/Sounds/" \;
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

# Build & embed WidgetKit extension when full Xcode is available.
if xcodebuild -version >/dev/null 2>&1; then
  if command -v xcodegen >/dev/null 2>&1 && [[ -f project.yml ]]; then
    xcodegen generate >/dev/null
  fi
  if [[ -f "AuraWidgets.xcodeproj/project.pbxproj" ]]; then
    echo "==> Building desktop widgets extension..."
    # Force AuraShared to rebuild so widget picks up shared-store changes (SPM vs Xcode split).
    rm -rf .build/WidgetDerivedData/Build/Products/Release/AuraShared.framework
    rm -rf .build/WidgetDerivedData/Build/Intermediates.noindex/AuraShared.build
    xcodebuild -project AuraWidgets.xcodeproj \
      -scheme AuraWidgets \
      -configuration Release \
      -derivedDataPath .build/WidgetDerivedData \
      CODE_SIGNING_ALLOWED=NO \
      CODE_SIGNING_REQUIRED=NO \
      ONLY_ACTIVE_ARCH=YES \
      build >/tmp/aura-widgets-build.log 2>&1 || {
        echo "⚠️  Widget extension build failed (see /tmp/aura-widgets-build.log). Overlay widgets still work."
      }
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
      echo "==> Embedded AuraWidgets.appex"
    fi
  fi
else
  echo "ℹ️  Full Xcode not selected — floating widgets still work."
fi

sign_path() {
  local path="$1"
  local ents="${2:-}"
  if [[ -n "$ents" && -f "$ents" ]]; then
    codesign --force --deep --sign "${SIGN_IDENTITY}" --entitlements "$ents" "$path" 2>/dev/null \
      || codesign --force --deep --sign - --entitlements "$ents" "$path"
  else
    codesign --force --deep --sign "${SIGN_IDENTITY}" "$path" 2>/dev/null \
      || codesign --force --deep --sign - "$path"
  fi
}

echo "==> Signing with: ${SIGN_IDENTITY}"
if [[ -d "${BUNDLE}/Contents/PlugIns/AuraWidgets.appex/Contents/Frameworks/AuraShared.framework" ]]; then
  sign_path "${BUNDLE}/Contents/PlugIns/AuraWidgets.appex/Contents/Frameworks/AuraShared.framework"
fi
if [[ -d "${BUNDLE}/Contents/Frameworks/AuraShared.framework" ]]; then
  sign_path "${BUNDLE}/Contents/Frameworks/AuraShared.framework"
fi
sign_path "${BUNDLE}/Contents/MacOS/${APP_NAME}" "${ENTITLEMENTS}"
# Sign outer app without --deep so we don't overwrite the appex entitlements.
codesign --force --sign "${SIGN_IDENTITY}" --entitlements "${ENTITLEMENTS}" "${BUNDLE}" 2>/dev/null \
  || codesign --force --sign - --entitlements "${ENTITLEMENTS}" "${BUNDLE}"
# Always re-sign the widget extension last with its own entitlements.
if [[ -d "${BUNDLE}/Contents/PlugIns/AuraWidgets.appex" ]]; then
  sign_path "${BUNDLE}/Contents/PlugIns/AuraWidgets.appex" "AuraWidgets/AuraWidgets.entitlements"
fi

xattr -cr "${BUNDLE}" 2>/dev/null || true

echo "==> Installing to ${INSTALL} (needed for Edit Widgets)..."
rm -rf "${INSTALL}"
cp -R "${BUNDLE}" "${INSTALL}"
xattr -cr "${INSTALL}" 2>/dev/null || true
codesign --force --sign "${SIGN_IDENTITY}" --entitlements "${ENTITLEMENTS}" "${INSTALL}" 2>/dev/null \
  || codesign --force --sign - --entitlements "${ENTITLEMENTS}" "${INSTALL}"
if [[ -d "${INSTALL}/Contents/PlugIns/AuraWidgets.appex" ]]; then
  sign_path "${INSTALL}/Contents/PlugIns/AuraWidgets.appex" "AuraWidgets/AuraWidgets.entitlements"
fi

# Verify app + widget share the same signing team / identity class (required for App Groups).
if [[ -d "${INSTALL}/Contents/PlugIns/AuraWidgets.appex" ]]; then
  echo "==> Verifying app/widget signing for App Group trust..."
  APP_TEAM="$(codesign -dv "${INSTALL}" 2>&1 | awk -F= '/TeamIdentifier/{print $2}')"
  WIDGET_TEAM="$(codesign -dv "${INSTALL}/Contents/PlugIns/AuraWidgets.appex" 2>&1 | awk -F= '/TeamIdentifier/{print $2}')"
  APP_SIG="$(codesign -dv "${INSTALL}" 2>&1 | awk -F= '/^Signature/{print $2}')"
  WIDGET_SIG="$(codesign -dv "${INSTALL}/Contents/PlugIns/AuraWidgets.appex" 2>&1 | awk -F= '/^Signature/{print $2}')"
  echo "   app:    Signature=${APP_SIG} Team=${APP_TEAM:-none}"
  echo "   widget: Signature=${WIDGET_SIG} Team=${WIDGET_TEAM:-none}"
  if [[ "${APP_SIG}" != "${WIDGET_SIG}" ]]; then
    echo "⚠️  App and widget Signature differ — App Group sync may fail."
  fi
  if codesign -d --entitlements :- "${INSTALL}" 2>/dev/null | grep -q "group.com.aura.macos" \
    && codesign -d --entitlements :- "${INSTALL}/Contents/PlugIns/AuraWidgets.appex" 2>/dev/null | grep -q "group.com.aura.macos"; then
    echo "   ✓ Both have App Group group.com.aura.macos"
  else
    echo "⚠️  App Group entitlement missing on app or widget."
  fi
fi

# Register extension with macOS
if [[ -d "${INSTALL}/Contents/PlugIns/AuraWidgets.appex" ]]; then
  echo "==> Registering WidgetKit extension..."
  pluginkit -a "${INSTALL}/Contents/PlugIns/AuraWidgets.appex" 2>/dev/null || true
  pluginkit -e use -i com.aura.macos.widgets 2>/dev/null || true
  /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "${INSTALL}" 2>/dev/null || true
  # Drop stale widget-only copy so older builds cannot keep showing empty lists.
  rm -f "${HOME}/Library/Containers/com.aura.macos.widgets/Data/Library/Application Support/Aura/aura_shared.json" 2>/dev/null || true
  killall -9 WidgetKit_Agent chronod 2>/dev/null || true
fi

open "${INSTALL}"

echo ""
echo "✅ Aura installed & launched: ${INSTALL}"
echo ""
echo "Desktop widgets: right-click desktop → Edit Widgets → search “Aura”"
echo "  • Aura To-Do (medium = 2 columns left/right)"
echo "  • Aura Pomodoro"
echo ""
echo "Tip: In Aura → To-Do Lists, pin 2 lists (eye icon) so both columns appear."
echo "After rebuild: remove + re-add the Aura To-Do widget so WidgetKit picks up this build."
echo ""
if [[ "$SIGN_IDENTITY" == "-" ]]; then
  echo "⚠️  Still ad-hoc signed (TeamIdentifier not set)."
  echo "   App Group sharing with WidgetKit is unreliable without a Development Team."
  echo "   1) Xcode → Settings → Accounts → add your Apple ID"
  echo "   2) ./run.sh again  (will prefer “Apple Development” identity)"
fi
