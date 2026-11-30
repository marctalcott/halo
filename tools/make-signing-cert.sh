#!/bin/zsh
# Creates a self-signed "Halo Local Signing" code-signing certificate in your
# login keychain. Signing Halo with it lets macOS remember the Accessibility
# permission across rebuilds. The certificate exists only on this Mac.
#
# macOS will ask for your password (or Touch ID) to trust the certificate.
set -euo pipefail

NAME="Halo Local Signing"
KEYCHAIN="$HOME/Library/Keychains/login.keychain-db"

if security find-identity -v -p codesigning | grep -q "$NAME"; then
  echo "Certificate '$NAME' already exists."
  exit 0
fi

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

cat > "$TMP/cert.cnf" <<EOF
[req]
distinguished_name = dn
x509_extensions = ext
prompt = no
[dn]
CN = $NAME
[ext]
basicConstraints = critical,CA:false
keyUsage = critical,digitalSignature
extendedKeyUsage = critical,codeSigning
EOF

echo "Creating signing certificate '$NAME'..."
/usr/bin/openssl req -x509 -newkey rsa:2048 -nodes -days 3650 \
  -config "$TMP/cert.cnf" -keyout "$TMP/key.pem" -out "$TMP/cert.pem" 2>/dev/null

PW=$(/usr/bin/openssl rand -hex 16)
/usr/bin/openssl pkcs12 -export -inkey "$TMP/key.pem" -in "$TMP/cert.pem" \
  -name "$NAME" -out "$TMP/halo.p12" -passout "pass:$PW"

security import "$TMP/halo.p12" -k "$KEYCHAIN" -P "$PW" -T /usr/bin/codesign >/dev/null

echo "Trusting the certificate for code signing (macOS will ask for your password)..."
security add-trusted-cert -r trustRoot -p codeSign -k "$KEYCHAIN" "$TMP/cert.pem"

echo "Done. Certificate '$NAME' is ready."
