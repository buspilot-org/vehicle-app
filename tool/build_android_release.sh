#!/usr/bin/env bash
# Build the signed Android App Bundle for Google Play (README, "Release (Android)").
#
#   tool/build_android_release.sh
#
# The keystore path comes from android/key.properties (git-ignored). The
# password stays in 1Password: `op run` resolves the secret reference below
# into the Gradle process only, so it is never written to disk or printed.
# Override the reference with BUSPILOT_UPLOAD_STORE_PASSWORD if the item lives
# elsewhere. The script fails unless the bundle is signed with the upload key.
#
# The crew app needs no build-time configuration: a phone is set up by the
# QR code from Office (README, "Phone setup QR code").
set -euo pipefail

# SHA-256 of the upload key certificate (public; README, "Release (Android)").
upload_sha256="92:BD:D9:E1:54:59:32:90:A2:97:2F:CA:4A:19:83:39:F5:57:B0:94:C6:D7:22:A4:A4:9B:33:19:8E:FB:BC:A4"

cd "$(dirname "$0")/.."

[ -f android/key.properties ] || [ -n "${BUSPILOT_UPLOAD_STORE_FILE:-}" ] || {
  echo "Missing android/key.properties (see README, \"Release (Android)\")." >&2; exit 1; }
command -v op >/dev/null || { echo "The 1Password CLI (op) is needed." >&2; exit 1; }
command -v keytool >/dev/null || { echo "keytool (a JDK) is needed on PATH." >&2; exit 1; }

export BUSPILOT_UPLOAD_STORE_PASSWORD="${BUSPILOT_UPLOAD_STORE_PASSWORD:-op://Private/Buspilot crew upload key/password}"

op run -- flutter build appbundle --release

aab=build/app/outputs/bundle/release/app-release.aab
signer="$(keytool -printcert -jarfile "$aab" | awk '/SHA256:/ {print $2; exit}')"
if [ "$signer" != "$upload_sha256" ]; then
  mv "$aab" "$aab.not-upload-signed"
  echo "The bundle is NOT signed with the upload key (signer SHA-256: ${signer:-none})." >&2
  echo "Moved it to $aab.not-upload-signed; do not upload it." >&2
  exit 1
fi
echo
echo "Bundle: $aab ($(grep -E '^version:' pubspec.yaml)), signed with the upload key."
