#!/bin/bash
# Cria, no chaveiro de login, o certificado autoassinado "Prancheta Code Signing",
# usado por scripts/gerar-dmg.sh para assinar o app sempre com a mesma identidade.
#
# Por quê: sem certificado, a assinatura é ad-hoc e o macOS identifica o app pelo hash
# do binário, que muda a cada build. A permissão de Acessibilidade fica amarrada ao hash
# antigo: em Ajustes a chave continua ligada, mas o app novo não é reconhecido. Com
# um certificado fixo, o requisito passa a ser "este identificador + este certificado",
# igual em toda versão.
#
# Guarde esta identidade: a chave privada fica só neste Mac. Se ela se perder, quem
# atualizar terá de refazer a permissão uma vez.
set -euo pipefail

NAME="Prancheta Code Signing"
KEYCHAIN="$HOME/Library/Keychains/login.keychain-db"

if security find-identity -p codesigning | grep -q "\"$NAME\""; then
    echo "✔ O certificado \"$NAME\" já existe no chaveiro de login."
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

echo "✔ Certificado \"$NAME\" criado no chaveiro de login."
echo "  O macOS o marca como não confiável (é autoassinado); o codesign usa mesmo assim."
