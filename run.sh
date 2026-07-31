#!/bin/bash
set -euo pipefail

APP_NAME="Aura"
BUNDLE="/tmp/${APP_NAME}.app"
BINARY=".build/debug/${APP_NAME}"
ENTITLEMENTS="Aura/Aura.entitlements"
ROOT="$(cd "$(dirname "$0")" && pwd)"
cd "$ROOT"

# Prefer Developer ID when available; fall back to ad-hoc.
SIGN_IDENTITY="${SIGN_IDENTITY:-}"
if [[ -z "$SIGN_IDENTITY" ]]; then
  if security find-identity -v -p codesigning 2>/dev/null | grep -q "Developer ID Application"; then
    SIGN_IDENTITY="$(security find-identity -v -p codesigning | grep "Developer ID Application" | head -1 | sed -E 's/.*"([^"]+)".*/\1/')"
  else
    SIGN_IDENTITY="-"
  fi
fi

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
        cp -R "$FRAMEWORK" "${BUNDLE}/Contents/PlugIns/AuraWidgets.appex/Contents/Frameworks/" 2>/dev/null || true
      fi
      echo "==> Embedded AuraWidgets.appex"
    fi
  fi
else
  echo "ℹ️  Full Xcode not selected (only Command Line Tools)."
  echo "   Floating glass widgets work now. For macOS Widget Gallery, install Xcode and re-run ./run.sh"
fi

echo "==> Signing with: ${SIGN_IDENTITY}"
CODESIGN_OPTS=(--force --deep --sign "${SIGN_IDENTITY}" --entitlements "${ENTITLEMENTS}")
if [[ "$SIGN_IDENTITY" != "-" ]]; then
  CODESIGN_OPTS+=(--options runtime)
fi
codesign "${CODESIGN_OPTS[@]}" "${BUNDLE}/Contents/MacOS/${APP_NAME}"
if [[ -d "${BUNDLE}/Contents/PlugIns/AuraWidgets.appex" ]]; then
  codesign --force --deep --sign "${SIGN_IDENTITY}" \
    --entitlements "AuraWidgets/AuraWidgets.entitlements" \
    "${BUNDLE}/Contents/PlugIns/AuraWidgets.appex" || true
fi
codesign "${CODESIGN_OPTS[@]}" "${BUNDLE}"

# Critical for local launches: strip quarantine so Gatekeeper doesn't block.
xattr -cr "${BUNDLE}" 2>/dev/null || true
./scripts/fix-gatekeeper.sh "${BUNDLE}" >/dev/null 2>&1 || xattr -cr "${BUNDLE}" || true

open "${BUNDLE}"

echo ""
echo "✅ Aura launched: ${BUNDLE}"
echo "Desktop widgets: right-click desktop → Edit Widgets → search “Aura”"
echo "If Gatekeeper still blocks: ./scripts/fix-gatekeeper.sh ${BUNDLE}"
echo "If music still doesn't appear: System Settings → Privacy & Security → Automation"
