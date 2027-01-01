#!/usr/bin/env bash
# Builds and signs Crew for TestFlight (iPhone trial, vehicle-app#297).
#   tool/build_ios_release.sh            build, sign and check dist/ios/*.ipa
#   tool/build_ios_release.sh --upload   upload the archive built before
# SERVICE_CONFIG names another build config than config/service.json.
set -euo pipefail
cd "$(dirname "$0")/.."
archive=build/ios/archive/Runner.xcarchive
out=dist/ios
mkdir -p "$out"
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
  export_archive upload
  exit
fi

config="${SERVICE_CONFIG:-config/service.json}"
dart run tool/check_service.dart "$config"
rm -rf "$archive" "$out"/*.ipa
flutter build ipa --release --no-codesign --dart-define-from-file="$config"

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
done
echo "Signed and checked: $(ls "$out"/*.ipa)"
