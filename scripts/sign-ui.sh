#!/bin/bash
# Re-sign FrostscribeUI with a stable local certificate.
#
# macOS remembers file, volume, and notification permission by the app's
# signing identity. Xcode ad-hoc signs every build, and that identity changes
# on each install, so the prompts come back. This certificate stays the same,
# so grants made after the first launch of a signed build carry over.
#
# The first launch after switching off ad-hoc signing asks once. Later
# installs signed with this same certificate keep those answers.

set -euo pipefail

APP="${1:?path to FrostscribeUI.app}"
ENTITLEMENTS="${2:?path to FrostscribeUI.entitlements}"
CERT_NAME="Frostscribe Local"
KEYCHAIN="${HOME}/Library/Keychains/login.keychain-db"

identity_present() {
  # Capture the full listing. Piping to grep -q under pipefail dies with SIGPIPE
  # once grep finds a match, and the check comes back false.
  local listing
  listing=$(security find-identity -v -p codesigning || true)
  [[ "$listing" == *"\"${CERT_NAME}\""* ]]
}

trust_pem() {
  local pem="$1"
  # User trust, code signing only. trustAsRoot is rejected for this cert.
  # -d would write the system store and prompt for an admin password.
  security add-trusted-cert -r trustRoot -p codeSign -k "$KEYCHAIN" "$pem"
}

create_cert() {
  local work pass
  work=$(mktemp -d)
  trap "rm -rf '$work'" EXIT
  pass=$(openssl rand -hex 16)

  cat > "$work/ext.cnf" << EOF
[req]
distinguished_name = dn
x509_extensions = codesign_ext
prompt = no
[dn]
CN = ${CERT_NAME}
[codesign_ext]
basicConstraints = critical,CA:FALSE
keyUsage = critical,digitalSignature
extendedKeyUsage = critical,codeSigning
EOF

  openssl req -x509 -newkey rsa:2048 -nodes \
    -keyout "$work/key.pem" \
    -out "$work/cert.pem" \
    -days 3650 \
    -config "$work/ext.cnf" \
    -extensions codesign_ext

  # -legacy: OpenSSL 3's default PKCS#12 MAC is one macOS `security import` rejects.
  openssl pkcs12 -export -legacy \
    -inkey "$work/key.pem" \
    -in "$work/cert.pem" \
    -out "$work/cert.p12" \
    -name "$CERT_NAME" \
    -passout "pass:${pass}"

  security import "$work/cert.p12" -k "$KEYCHAIN" -P "$pass" -A \
    -T /usr/bin/codesign -T /usr/bin/security
  trust_pem "$work/cert.pem"
  echo "→ Created signing certificate \"${CERT_NAME}\"."
  echo "  The next launch asks for permissions once. Installs after that keep them."
}

if ! identity_present; then
  if security find-certificate -c "$CERT_NAME" "$KEYCHAIN" >/dev/null 2>&1; then
    pem=$(mktemp)
    security find-certificate -c "$CERT_NAME" -p "$KEYCHAIN" > "$pem"
    trust_pem "$pem"
    rm -f "$pem"
  else
    create_cert
  fi
fi

if ! identity_present; then
  echo "\"${CERT_NAME}\" is in the keychain but cannot sign code." >&2
  exit 1
fi

# Nested code first, then the bundle. This app usually has none.
while IFS= read -r nested; do
  codesign --force --sign "$CERT_NAME" --options runtime --timestamp=none "$nested"
done < <(find "$APP" -depth -type d \( -name '*.framework' -o -name '*.xpc' -o -name '*.app' \) ! -path "$APP")

codesign --force --sign "$CERT_NAME" \
  --options runtime \
  --timestamp=none \
  --entitlements "$ENTITLEMENTS" \
  "$APP"

codesign --verify --strict --verbose=2 "$APP"
echo "→ Signed with ${CERT_NAME}."
