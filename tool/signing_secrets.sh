#!/usr/bin/env bash
# Prints the four values to paste into GitHub → Settings → Secrets and
# variables → Actions, so CI signs every release with the same key.
#
#   tool/signing_secrets.sh            # makes a new key in ~/anruf-release.jks
#   tool/signing_secrets.sh --debug    # reuses this computer's Flutter debug key,
#                                      # so releases install over the copy you
#                                      # already built here (no uninstall)
set -euo pipefail
if [[ "${1:-}" == "--debug" ]]; then
  ks="$HOME/.android/debug.keystore"; alias=androiddebugkey; pass=android
else
  ks="$HOME/anruf-release.jks"; alias=anruf
  read -rsp "Choose a keystore password (6+ characters): " pass; echo
  [[ -f "$ks" ]] || keytool -genkeypair -keystore "$ks" -storetype PKCS12 -alias "$alias" -keyalg RSA \
    -keysize 2048 -validity 10000 -storepass "$pass" -keypass "$pass" -dname "CN=Anruf"
fi
echo
echo "ANRUF_KEYSTORE_BASE64 = (copied below)"
echo "ANRUF_KEYSTORE_PASSWORD = $pass"
echo "ANRUF_KEY_ALIAS = $alias"
echo "ANRUF_KEY_PASSWORD = $pass"
echo
base64 -w0 "$ks" 2>/dev/null || base64 -i "$ks"
echo
