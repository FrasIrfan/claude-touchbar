#!/bin/bash
# Creates a free, self-signed code-signing certificate in your login keychain
# (no Apple account needed) and keeps a backup copy.
#
# Why: macOS ties the Accessibility permission to the app's signature. Built
# with a throwaway (ad-hoc) signature, every build looks like a new app and
# loses the permission. Signed with the same certificate every time, macOS
# knows it's the same app, so the permission survives rebuilds and updates.
#
# Usage: scripts/make-signing-cert.sh ["Certificate Name"]
set -euo pipefail
NAME="${1:-Claude Touchbar Signing}"
BACKUP="$HOME/Library/Application Support/Claude Touchbar Signing"

if security find-certificate -c "$NAME" >/dev/null 2>&1; then
  echo "\"$NAME\" is already in your keychain. Nothing to do."
  exit 0
fi

mkdir -p "$BACKUP" && chmod 700 "$BACKUP"
WORK=$(mktemp -d) && trap 'rm -rf "$WORK"' EXIT

cat > "$WORK/openssl.cnf" <<CNF
[req]
distinguished_name = dn
x509_extensions = ext
prompt = no
[dn]
CN = $NAME
[ext]
basicConstraints = critical, CA:false
keyUsage = critical, digitalSignature
extendedKeyUsage = critical, codeSigning
CNF

openssl req -x509 -newkey rsa:2048 -nodes -days 3650 -config "$WORK/openssl.cnf" \
  -keyout "$WORK/key.pem" -out "$WORK/cert.pem" 2>/dev/null
PASS=$(openssl rand -hex 16)
# OpenSSL 3's default PKCS#12 uses a MAC that `security import` rejects, so
# ask for the legacy format. macOS's own LibreSSL has no -legacy flag and
# already writes the old format.
LEGACY=""
openssl pkcs12 -help 2>&1 | grep -q -- '-legacy' && LEGACY="-legacy"
openssl pkcs12 -export $LEGACY -name "$NAME" -inkey "$WORK/key.pem" -in "$WORK/cert.pem" \
  -out "$BACKUP/signing.p12" -passout "pass:$PASS"
printf '%s\n' "$PASS" > "$BACKUP/signing.p12.password"
chmod 600 "$BACKUP"/*

# -T lets codesign use the key without asking each time.
security import "$BACKUP/signing.p12" -k "$HOME/Library/Keychains/login.keychain-db" \
  -P "$PASS" -T /usr/bin/codesign >/dev/null

echo "Created \"$NAME\" (valid 10 years) in your login keychain."
echo "Backup: $BACKUP/signing.p12 (password in signing.p12.password)."
echo "Keep that backup safe and private: releases must keep using this same certificate."
