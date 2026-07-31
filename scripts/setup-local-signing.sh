#!/bin/bash
# Creates a local code-signing identity named "Aura Local" if none exist.
# This is NOT notarization — but WidgetKit / PluginKit often treat a named
# identity better than ad-hoc (-) signing for local gallery discovery.
set -euo pipefail

if security find-identity -v -p codesigning 2>/dev/null | grep -q "Aura Local"; then
  echo "✅ Signing identity 'Aura Local' already exists."
  security find-identity -v -p codesigning | grep "Aura Local"
  exit 0
fi

TMPDIR_CERT="$(mktemp -d)"
KEY="$TMPDIR_CERT/aura.key"
CSR="$TMPDIR_CERT/aura.csr"
CRT="$TMPDIR_CERT/aura.crt"
P12="$TMPDIR_CERT/aura.p12"
CONF="$TMPDIR_CERT/openssl.cnf"

cat > "$CONF" <<'EOF'
[ req ]
distinguished_name = req_distinguished_name
prompt = no
x509_extensions = ext

[ req_distinguished_name ]
CN = Aura Local
O = Aura Local Signing
C = US

[ ext ]
basicConstraints = CA:FALSE
keyUsage = digitalSignature
extendedKeyUsage = codeSigning
EOF

openssl req -new -newkey rsa:2048 -nodes -keyout "$KEY" -out "$CSR" -config "$CONF" >/dev/null 2>&1
openssl x509 -req -in "$CSR" -signkey "$KEY" -out "$CRT" -days 3650 -extfile "$CONF" -extensions ext >/dev/null 2>&1
openssl pkcs12 -export -inkey "$KEY" -in "$CRT" -out "$P12" -passout pass:aura -name "Aura Local" >/dev/null 2>&1

security import "$P12" -k ~/Library/Keychains/login.keychain-db -P aura -T /usr/bin/codesign -T /usr/bin/security >/dev/null 2>&1 || \
security import "$P12" -k ~/Library/Keychains/login.keychain -P aura -T /usr/bin/codesign -T /usr/bin/security >/dev/null 2>&1

# Allow codesign to use the identity without UI prompts
security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k "" ~/Library/Keychains/login.keychain-db >/dev/null 2>&1 || true

rm -rf "$TMPDIR_CERT"

if security find-identity -v -p codesigning 2>/dev/null | grep -q "Aura Local"; then
  echo "✅ Created local signing identity: Aura Local"
  security find-identity -v -p codesigning | grep "Aura Local"
else
  echo "⚠️  Could not create identity automatically."
  echo "   Open Keychain Access → create a Code Signing certificate named 'Aura Local',"
  echo "   or sign into Xcode → Settings → Accounts with your Apple ID."
  exit 1
fi
