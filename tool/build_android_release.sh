#!/usr/bin/env bash
# Build the signed Android App Bundle for Google Play (README, "Release (Android)").
#
#   tool/build_android_release.sh
#
# The keystore path comes from android/key.properties (git-ignored). The
# password stays in the password manager: `op run` (1Password CLI) resolves
# the secret reference in BUSPILOT_CREW_UPLOAD_PASSWORD_REF into the Gradle process only, so it is never
# written to disk or printed. Set BUSPILOT_CREW_UPLOAD_PASSWORD_REF once in your shell
# (e.g. ~/.zshrc) to the item's reference, op://<vault>/<item>/password.
# The script fails unless the bundle is signed with the upload key.
#
# The crew app needs no build-time configuration: a phone is set up by the
# QR code from Office (README, "Phone setup QR code"). The one exception is the
# app review setup (README, "Sign-in for app review"): config/review.json
# (git-ignored) is passed when it exists, and a Play build needs it.
set -euo pipefail

# SHA-256 of the upload key certificate (public; README, "Release (Android)").
upload_sha256="92:BD:D9:E1:54:59:32:90:A2:97:2F:CA:4A:19:83:39:F5:57:B0:94:C6:D7:22:A4:A4:9B:33:19:8E:FB:BC:A4"

cd "$(dirname "$0")/.."

[ -f android/key.properties ] || [ -n "${BUSPILOT_UPLOAD_STORE_FILE:-}" ] || {
  echo "Missing android/key.properties (see README, \"Release (Android)\")." >&2; exit 1; }
command -v op >/dev/null || { echo "The 1Password CLI (op) is needed." >&2; exit 1; }
command -v keytool >/dev/null || { echo "keytool (a JDK) is needed on PATH." >&2; exit 1; }

# A clear name per app and version, so the other app's bundle can't be
# picked by mistake when uploading (both apps build app-release.aab).
version="$(awk '/^version:/ {print $2; exit}' pubspec.yaml)"
[ -n "$version" ] || { echo "No version: line in pubspec.yaml." >&2; exit 1; }
named="dist/buspilot-crew-${version}.aab"
mkdir -p dist
rm -f "$named"  # never leave an older bundle under this name if the build fails

[ -n "${BUSPILOT_CREW_UPLOAD_PASSWORD_REF:-}" ] || {
  echo "Set BUSPILOT_CREW_UPLOAD_PASSWORD_REF to the upload key's secret reference (op://<vault>/<item>/password); README, \"Release\"." >&2
  exit 1; }
export BUSPILOT_UPLOAD_STORE_PASSWORD="$BUSPILOT_CREW_UPLOAD_PASSWORD_REF"

review_args=()
if [ -f config/review.json ]; then
  dart run tool/check_review_setup.dart config/review.json
  review_args=(--dart-define-from-file=config/review.json)
else
  echo "Note: no config/review.json, so this bundle has no sign-in for app review (Play's App access needs it)." >&2
fi

op run -- flutter build appbundle --release ${review_args[@]+"${review_args[@]}"}

aab=build/app/outputs/bundle/release/app-release.aab
signer="$(keytool -printcert -jarfile "$aab" | awk '/SHA256:/ {print $2; exit}')"
if [ "$signer" != "$upload_sha256" ]; then
  mv "$aab" "$aab.not-upload-signed"
  echo "The bundle is NOT signed with the upload key (signer SHA-256: ${signer:-none})." >&2
  echo "Moved it to $aab.not-upload-signed; do not upload it." >&2
  exit 1
fi
cp "$aab" "$named"
echo
echo "Bundle: $named (version $version), signed with the upload key."
if command -v open >/dev/null && [ "$(uname)" = Darwin ]; then open -R "$named" || true; fi
