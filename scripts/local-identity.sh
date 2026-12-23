#!/bin/sh
# Print the SHA-1 of a stable, self-signed XYZLCU code-signing identity,
# creating it on first use.
#
# Ad-hoc signatures change with every rebuild. macOS ties Accessibility and
# Screen Recording grants to the designated requirement, so an ad-hoc rebuild
# silently drops those grants. A fixed local certificate keeps
# "identifier + certificate" stable across rebuilds on this Mac.
#
# The identity lives in its own keychain, never in the login keychain, and
# never leaves this Mac. It is not a Developer ID and is not notarization.
# Switching an existing ad-hoc install to this identity needs one last grant.
#
# Remove with:
#   security delete-keychain ~/Library/Keychains/xyzlcu-signing.keychain-db
#   rm "$HOME/Library/Application Support/XYZLCU/signing-keychain.pass"
set -eu

if [ "$(uname -s)" != "Darwin" ]; then
  echo "error: local signing identity helper requires macOS" >&2
  exit 2
fi

NAME="XYZLCU Local Signing"
KC="$HOME/Library/Keychains/xyzlcu-signing.keychain-db"
SUPPORT="$HOME/Library/Application Support/XYZLCU"
PASSFILE="$SUPPORT/signing-keychain.pass"
# The protected-app policy loader refuses this directory unless it is private (0700).
if [ -d "$SUPPORT" ]; then chmod 700 "$SUPPORT"; fi

identity() { security find-certificate -c "$NAME" -Z "$KC" 2>/dev/null | awk '/SHA-1/{print $3; exit}'; }

if [ -f "$KC" ] && [ -f "$PASSFILE" ]; then
  security unlock-keychain -p "$(cat "$PASSFILE")" "$KC"
  id="$(identity)"
  if [ -n "$id" ]; then echo "$id"; exit 0; fi
fi
[ ! -f "$KC" ] || { echo "error: $KC exists but its password file or identity is missing; delete it to start over" >&2; exit 1; }

command -v openssl >/dev/null 2>&1 || { echo "error: openssl is needed to create the local signing identity" >&2; exit 1; }
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
cat > "$WORK/cs.cnf" <<EOF
[req]
distinguished_name=dn
x509_extensions=ext
prompt=no
[dn]
CN=$NAME
[ext]
basicConstraints=critical,CA:false
keyUsage=critical,digitalSignature
extendedKeyUsage=critical,codeSigning
EOF
openssl req -x509 -newkey rsa:2048 -nodes -days 3650 -config "$WORK/cs.cnf" \
  -keyout "$WORK/key.pem" -out "$WORK/cert.pem" 2>/dev/null
P12PASS="$(openssl rand -hex 16)"
openssl pkcs12 -export -legacy -inkey "$WORK/key.pem" -in "$WORK/cert.pem" -name "$NAME" \
    -out "$WORK/id.p12" -passout "pass:$P12PASS" 2>/dev/null \
  || openssl pkcs12 -export -inkey "$WORK/key.pem" -in "$WORK/cert.pem" -name "$NAME" \
    -out "$WORK/id.p12" -passout "pass:$P12PASS"

mkdir -p "$SUPPORT"
chmod 700 "$SUPPORT"
( umask 077; openssl rand -hex 24 > "$PASSFILE" )
KCPASS="$(cat "$PASSFILE")"
security create-keychain -p "$KCPASS" "$KC"
security set-keychain-settings "$KC"
security unlock-keychain -p "$KCPASS" "$KC"
security import "$WORK/id.p12" -k "$KC" -P "$P12PASS" -T /usr/bin/codesign >/dev/null
security set-key-partition-list -S apple-tool:,apple: -s -k "$KCPASS" "$KC" >/dev/null
echo "    created the local signing identity \"$NAME\" in $KC" >&2
identity
