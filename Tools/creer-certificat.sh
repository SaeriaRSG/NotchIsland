#!/usr/bin/env bash
# Crée (une seule fois) un certificat de signature local « Notch Island Dev » dans le trousseau de session.
# Signée avec ce certificat plutôt qu'en « ad hoc », l'app garde la même identité d'une compilation
# à l'autre : macOS conserve alors les autorisations (Accessibilité, Calendrier, Bluetooth…).
# Le certificat ne sert qu'à ce Mac ; il n'est pas reconnu par Apple et ne remplace pas une notarisation.
set -euo pipefail

NAME="Notch Island Dev"
KEYCHAIN="$HOME/Library/Keychains/login.keychain-db"

if security find-certificate -c "$NAME" "$KEYCHAIN" >/dev/null 2>&1; then
  echo "✓ Le certificat « $NAME » existe déjà."
  exit 0
fi

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

cat > "$TMP/cert.cnf" <<EOF
[req]
distinguished_name = dn
prompt = no
x509_extensions = ext
[dn]
CN = $NAME
[ext]
basicConstraints = critical,CA:false
keyUsage = critical,digitalSignature
extendedKeyUsage = critical,codeSigning
EOF

# Valable 20 ans : pas besoin d'y repenser.
openssl req -x509 -newkey rsa:2048 -nodes -days 7300 \
  -keyout "$TMP/key.pem" -out "$TMP/cert.pem" -config "$TMP/cert.cnf" >/dev/null 2>&1

PASS="notchisland"
# -legacy n'existe que sous OpenSSL 3 ; LibreSSL (celui de macOS) chiffre déjà de façon compatible.
LEGACY=""
openssl version | grep -q "^OpenSSL 3" && LEGACY="-legacy"
openssl pkcs12 -export $LEGACY -inkey "$TMP/key.pem" -in "$TMP/cert.pem" \
  -name "$NAME" -out "$TMP/cert.p12" -passout "pass:$PASS"

# -T /usr/bin/codesign : codesign peut utiliser la clé sans fenêtre d'autorisation à chaque compilation.
security import "$TMP/cert.p12" -k "$KEYCHAIN" -P "$PASS" -T /usr/bin/codesign >/dev/null

echo "✓ Certificat « $NAME » ajouté au trousseau de session."
echo "  Recompile avec : bash build.sh --install"
echo "  Les autorisations seront à redonner une dernière fois, puis resteront acquises."
