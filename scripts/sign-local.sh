#!/bin/bash
# Signs code with one certificate that stays the same from build to build.
#
#   scripts/sign-local.sh [codesign options] <path>...
#
# macOS ties permissions (Accessibility, Screen Recording, login items...) to how an app is
# signed. An ad hoc signature is different after every build, so each update would lose them.
# This one names the app and a certificate, and neither changes.
#
# The certificate is made on first use, for this Mac only, and kept in
#   ~/Library/Application Support/Local App Signing
# Keep that folder: with a new certificate, permissions have to be granted once more. It holds
# a private key, so never share or commit it. It is not trusted by any other Mac, and nothing
# here changes your keychain list or trust settings.
set -euo pipefail

folder="${LOCAL_SIGNING_FOLDER:-$HOME/Library/Application Support/Local App Signing}"

if [ ! -f "$folder/certificate.sha1" ]; then
  if [ -e "$folder" ]; then
    echo "sign-local: $folder exists but is incomplete. Restore it from a backup, or move it away to start over." >&2
    exit 1
  fi
  umask 077
  mkdir -p "$(dirname "$folder")"
  # Made aside and moved into place, so an interrupted run leaves nothing half finished.
  new="$(mktemp -d "$(dirname "$folder")/.local-app-signing.XXXXXX")"
  trap 'rm -rf "$new"' EXIT
  /usr/bin/openssl rand -hex 24 > "$new/password"
  cat > "$new/request.cnf" <<'CNF'
[req]
distinguished_name = name
x509_extensions = extensions
prompt = no
[name]
CN = Local App Signing
[extensions]
basicConstraints = critical,CA:false
keyUsage = critical,digitalSignature
extendedKeyUsage = critical,codeSigning
CNF
  /usr/bin/openssl req -x509 -newkey rsa:2048 -nodes -days 7300 -config "$new/request.cnf" \
    -keyout "$new/key.pem" -out "$new/certificate.pem" 2>/dev/null
  /usr/bin/openssl pkcs12 -export -inkey "$new/key.pem" -in "$new/certificate.pem" \
    -out "$new/identity.p12" -passout "file:$new/password"
  password="$(cat "$new/password")"
  security create-keychain -p "$password" "$new/signing.keychain-db"
  security set-keychain-settings "$new/signing.keychain-db"
  security unlock-keychain -p "$password" "$new/signing.keychain-db"
  security import "$new/identity.p12" -k "$new/signing.keychain-db" -P "$password" -T /usr/bin/codesign >/dev/null
  security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k "$password" "$new/signing.keychain-db" >/dev/null
  /usr/bin/openssl x509 -in "$new/certificate.pem" -noout -fingerprint -sha1 | sed 's/.*=//; s/://g' > "$new/certificate.sha1"
  rm "$new/key.pem" "$new/identity.p12" "$new/request.cnf"
  mv "$new" "$folder"
  trap - EXIT
  echo "sign-local: made this Mac's signing certificate in $folder" >&2
fi

# codesign only looks in the keychains on the user's search list. A home folder of its own gives
# it a list holding just this one, so the real list is never touched.
home="$(mktemp -d)"
trap 'rm -rf "$home"' EXIT
mkdir -p "$home/Library/Preferences"
keychain="$folder/signing.keychain-db"
HOME="$home" security list-keychains -d user -s "$keychain"
HOME="$home" security unlock-keychain -p "$(cat "$folder/password")" "$keychain"
HOME="$home" codesign --force --timestamp=none --sign "$(cat "$folder/certificate.sha1")" "$@"
