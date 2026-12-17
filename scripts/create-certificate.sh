#!/bin/bash
# Create the self-signed "Prancheta Code Signing" certificate in the login keychain,
# used by scripts/build-dmg.sh to always sign the app with the same identity.
#
# Why: without a certificate, signing is ad-hoc and macOS identifies the app by its
# binary hash, which changes each build. Accessibility permission stays tied to the old
# hash: the Settings switch remains on, but the new app is not recognized. With
# a stable certificate, the requirement becomes "this identifier + this certificate",
# the same for every version.
#
# Keep this identity: the private key exists only on this Mac. If lost, users
# updating the app will need to grant permission again once.
set -euo pipefail

NAME="Prancheta Code Signing"
KEYCHAIN="$HOME/Library/Keychains/login.keychain-db"

if security find-identity -p codesigning | grep -q "\"$NAME\""; then
    echo "✔ Certificate \"$NAME\" already exists in the login keychain."
    exit 0
fi

WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
cd "$WORK"

cat > cert.cnf <<CNF
[req]
distinguished_name = dn
x509_extensions = ext
prompt = no
[dn]
CN = $NAME
O = Prancheta
[ext]
basicConstraints = critical,CA:false
keyUsage = critical,digitalSignature
extendedKeyUsage = critical,codeSigning
subjectKeyIdentifier = hash
CNF

PASS=$(openssl rand -hex 12)
openssl req -x509 -newkey rsa:2048 -nodes -keyout key.pem -out cert.pem -days 7300 -config cert.cnf 2>/dev/null
openssl pkcs12 -export -inkey key.pem -in cert.pem -name "$NAME" -out id.p12 -passout "pass:$PASS"
security import id.p12 -k "$KEYCHAIN" -P "$PASS" -T /usr/bin/codesign >/dev/null

echo "✔ Certificate \"$NAME\" created in the login keychain."
echo "  macOS marks it as untrusted (it is self-signed); codesign can still use it."
