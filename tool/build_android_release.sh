#!/usr/bin/env bash
# Build the signed Android App Bundle for Google Play (README, "Release (Android)").
#
#   tool/build_android_release.sh [--check]
#
# --check runs every check below and stops before building: nothing is
# resolved from the password manager, built or signed, and dist/ is not touched.
#
# The keystore path comes from android/key.properties (git-ignored). The
# password stays in the password manager. The script names no vault, item or
# account: set BUSPILOT_CREW_UPLOAD_PASSWORD_REF to the password's 1Password
# secret reference (op://<vault>/<item>/<field>), e.g. once in your shell
# profile. `op run` (1Password CLI) resolves it into the Gradle process only,
# so the password is never written to disk or printed. If the CLI knows more
# than one account, set OP_ACCOUNT as well; `op` reads it, the script doesn't
# pick one. The script fails unless the bundle is signed with the upload key.
#
# Build config (README, "Build config"), both git-ignored: config/service.json,
# the Buspilot service crews sign in to with their email (vehicle-app#82;
# required), and config/review.json, the app review setup (README, "Sign-in
# for app review"; passed when it exists, and a Play build needs it).
set -euo pipefail

# SHA-256 of the upload key certificate (public; README, "Release (Android)").
upload_sha256="92:BD:D9:E1:54:59:32:90:A2:97:2F:CA:4A:19:83:39:F5:57:B0:94:C6:D7:22:A4:A4:9B:33:19:8E:FB:BC:A4"

check_only=false
for arg in "$@"; do
  case "$arg" in
    --check) check_only=true ;;
    *) echo "Usage: tool/build_android_release.sh [--check]" >&2; exit 1 ;;
  esac
done

# Only a reference is accepted, never the password itself; the value is not
# printed in either case.
case "${BUSPILOT_CREW_UPLOAD_PASSWORD_REF:-}" in
  op://?*/?*/?*) ;;
  "")
    echo "Set BUSPILOT_CREW_UPLOAD_PASSWORD_REF to the upload key password's 1Password secret reference, op://<vault>/<item>/<field> (README, \"Release (Android)\")." >&2
    exit 1 ;;
  *)
    echo "BUSPILOT_CREW_UPLOAD_PASSWORD_REF is not a secret reference (op://<vault>/<item>/<field>). Put the reference there, not the password." >&2
    exit 1 ;;
esac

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

[ -f android/app/google-services.json ] || echo "Note: no android/app/google-services.json, so this build has no push for notices from the office (README, \"Build config\")." >&2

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

if $check_only; then
  echo "Checks passed (version $version). Not building (--check)."
  exit 0
fi

mkdir -p dist
rm -f "$named"  # never leave an older bundle under this name if the build fails

# android/app/build.gradle.kts reads the store password from this variable;
# `op run` replaces the reference with the password for its child only.
# Any BUSPILOT_UPLOAD_STORE_PASSWORD already set is replaced on purpose. The
# reference variable is dropped so the build gets the password only once.
export BUSPILOT_UPLOAD_STORE_PASSWORD="$BUSPILOT_CREW_UPLOAD_PASSWORD_REF"
unset BUSPILOT_CREW_UPLOAD_PASSWORD_REF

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
