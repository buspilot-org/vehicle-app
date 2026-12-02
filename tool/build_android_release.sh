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
# Build config (README, "Build config"), both git-ignored: config/service.json,
# the Buspilot service crews sign in to with their email (vehicle-app#82;
# required), and config/review.json, the app review setup (README, "Sign-in
# for app review"; passed when it exists, and a Play build needs it).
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

export BUSPILOT_UPLOAD_STORE_PASSWORD="${BUSPILOT_UPLOAD_STORE_PASSWORD:-op://Private/Buspilot crew upload key/password}"

[ -f config/service.json ] || {
  echo "Missing config/service.json (copy config/service.example.json; README, \"Build config\")." >&2; exit 1; }
dart run tool/check_service.dart config/service.json
define_args=(--dart-define-from-file=config/service.json)
if [ -f config/review.json ]; then
  dart run tool/check_review_setup.dart config/review.json
  define_args+=(--dart-define-from-file=config/review.json)
else
  echo "Note: no config/review.json, so this bundle has no sign-in for app review (Play's App access needs it)." >&2
fi

op run -- flutter build appbundle --release "${define_args[@]}"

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
