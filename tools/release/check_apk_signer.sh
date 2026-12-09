#!/bin/bash
# Refuse an Android app not signed with enzimOS Mobile's release key (a debug-signed local build):
#   tools/release/check_apk_signer.sh <apk>
set -euo pipefail
# the release key's certificate (SHA-256); its key stays with the release operator
RELEASE_CERT=b682993c7f2f70d45ab2d08d26341e62dbf5aa81432d06327d51516b4f79c252
APK=${1:?usage: check_apk_signer.sh <apk>}
SDK=${ANDROID_HOME:-$HOME/Android/Sdk}
SIGNER=$(ls -d "$SDK"/build-tools/*/apksigner 2>/dev/null | sort -V | tail -1)
[ -x "$SIGNER" ] || { echo "error: no apksigner in $SDK/build-tools" >&2; exit 1; }
got=$("$SIGNER" verify --print-certs "$APK" | sed -n 's/^Signer #1 certificate SHA-256 digest: //p' | head -1)
[ "$got" = $RELEASE_CERT ] || { echo "error: $APK isn't signed with the release key (${got:-unsigned}); set ENZ_ANDROID_SIGNING" >&2; exit 1; }
echo "  app signed with the release key"
