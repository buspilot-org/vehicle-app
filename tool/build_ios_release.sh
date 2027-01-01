#!/usr/bin/env bash
# Builds and signs Crew for TestFlight (iPhone trial, vehicle-app#297).
#   tool/build_ios_release.sh            build, sign and check dist/ios/*.ipa
#   tool/build_ios_release.sh --upload   upload that same archive; refuses one
#                                        that was not checked or is not this commit
# SERVICE_CONFIG and REVIEW_CONFIG name other build configs than
# config/service.json and config/review.json (README, "Build config").
set -euo pipefail
config="${SERVICE_CONFIG:-}"
[[ -z "$config" || "$config" == /* ]] || config="$PWD/$config"
review="${REVIEW_CONFIG:-}"
[[ -z "$review" || "$review" == /* ]] || review="$PWD/$review"
cd "$(dirname "$0")/.."
config="${config:-config/service.json}"
review="${review:-config/review.json}"
archive=build/ios/archive/Runner.xcarchive
out=dist/ios
mkdir -p "$out"
checked="$out/checked" # what the last build that passed every check was

source_id() { # the version and the commit
  sed -n 's/^version: //p' pubspec.yaml
  git rev-parse HEAD
  git status --porcelain -- lib ios packages assets pubspec.yaml pubspec.lock
}
program_id() { # the program and its libraries, with their signatures
  local app="$archive/Products/Applications/Runner.app" f
  shasum -a 256 "$app/Runner" | cut -d' ' -f1
  for f in "$app"/Frameworks/*.framework; do
    shasum -a 256 "$f/$(basename "$f" .framework)" | cut -d' ' -f1
  done
}
team=$(sed -n 's/.*DEVELOPMENT_TEAM = \(.*\);/\1/p' ios/Runner.xcodeproj/project.pbxproj | head -1)

export_archive() { # destination
  local plist="$out/$1.plist"
  cat > "$plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>method</key><string>app-store-connect</string>
<key>destination</key><string>$1</string>
<key>teamID</key><string>$team</string>
<key>signingStyle</key><string>automatic</string>
<key>manageAppVersionAndBuildNumber</key><false/>
</dict></plist>
PLIST
  xcodebuild -exportArchive -archivePath "$archive" -exportOptionsPlist "$plist" \
    -exportPath "$out" -allowProvisioningUpdates
}

if [[ "${1:-}" == --upload ]]; then
  if [[ ! -f "$checked" ]] || [[ "$(source_id; program_id)" != "$(cat "$checked")" ]]; then
    echo "Not the build that was checked: run tool/build_ios_release.sh first." >&2
    exit 1
  fi
  echo "Uploading $(head -2 "$checked" | tr '\n' ' ')"
  export_archive upload
  exit
fi

source=$(source_id)
rm -rf "$archive" "$out"/*.ipa "$checked" # a failed build leaves none to upload
dart run tool/check_service.dart "$config"
defines=(--dart-define-from-file="$config")
if [[ -f "$review" ]]; then
  dart run tool/check_review_setup.dart "$review"
  defines+=(--dart-define-from-file="$review")
elif [[ -n "${REVIEW_CONFIG:-}" ]]; then
  echo "No such file: $review" >&2
  exit 1
else
  echo "Note: no $review, so this build has no sign-in for Apple's reviewers." >&2
fi
flutter build ipa --release --no-codesign "${defines[@]}"

# The linker leaves a library built from source with a bare signature whose
# identifier is not its bundle ID. The export keeps that name, and Apple then
# refuses the upload ("not properly signed"). So each gets a proper one first.
for f in "$archive"/Products/Applications/Runner.app/Frameworks/*.framework; do
  id=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$f/Info.plist")
  codesign --force --sign - --identifier "$id" "$f"
done
export_archive export

check=$(mktemp -d)
trap 'rm -rf "$check"' EXIT
unzip -q "$out"/*.ipa -d "$check"
for f in "$check"/Payload/Runner.app/Frameworks/*.framework "$check"/Payload/Runner.app; do
  codesign --verify --strict "$f"
  # Valid is not enough for Apple: the name and the team must be right, too.
  id=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$f/Info.plist")
  signed=$(codesign -dv "$f" 2>&1)
  for line in "Identifier=$id" "TeamIdentifier=$team"; do
    grep -qxF "$line" <<< "$signed" || { echo "$(basename "$f"): expected $line" >&2; exit 1; }
  done
done
{ echo "$source"; program_id; } > "$checked"
echo "Signed and checked: $(ls "$out"/*.ipa)"
