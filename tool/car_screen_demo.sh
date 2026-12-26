#!/usr/bin/env bash
# The car-screen demo (docs/car-screen.md, "Two-screen demo"): builds Crew as
# an ivi-homescreen bundle and runs it on the centre display, with
# maplibre-ivi's cluster on a second display above it. Runs until stopped.
#
#   tool/car_screen_demo.sh              build Crew, then run
#   tool/car_screen_demo.sh --no-build   run the last build
#
# In the maplibre-ivi development container, with the KUKSA databroker and the
# simulated drive already running. maplibre-ivi's tools/run-two-screens.sh
# starts sway and both apps; its settings (VNC_PORT, CLUSTER_VNC_PORT,
# CENTRE_SIZE, CLUSTER_SIZE, OUT_DIR, SECONDS_RUN, ...) pass through.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
WORK="${WORK:-/work}"
MAPLIBRE_IVI="${MAPLIBRE_IVI:-$WORK/maplibre-ivi}"
case "$(uname -m)" in aarch64|arm64) ARCH=arm64 ;; *) ARCH=x64 ;; esac
# The cluster's bundle; Crew takes the Flutter engine from it too.
BUNDLE="${BUNDLE:-$WORK/ivi-homescreen/bundle/plugin-example-debug-$ARCH}"
CREW_BUNDLE="${CREW_BUNDLE:-$WORK/crew-bundle}"
CONFIG="${CONFIG:-$ROOT/config/service.json}"

if pgrep -x homescreen >/dev/null; then
  echo "homescreen already runs; stop it first (pkill -x homescreen; pkill -x sway)"
  exit 1
fi
build=1
case "${1:-}" in
  "") ;;
  --no-build) build=0 ;;
  *) echo "usage: tool/car_screen_demo.sh [--no-build]"; exit 2 ;;
esac
[ -x "$MAPLIBRE_IVI/tools/run-two-screens.sh" ] \
  || { echo "no maplibre-ivi checkout at $MAPLIBRE_IVI (set MAPLIBRE_IVI)"; exit 1; }
# Screen sizes and the cluster's VNC came with maplibre-ivi#75; an older
# script would ignore them.
grep -q CLUSTER_VNC_PORT "$MAPLIBRE_IVI/tools/run-two-screens.sh" \
  || { echo "maplibre-ivi at $MAPLIBRE_IVI is too old: update it (maplibre-ivi#75)"; exit 1; }
[ -f "$BUNDLE/lib/libflutter_engine.so" ] \
  || { echo "no cluster bundle at $BUNDLE (set BUNDLE)"; exit 1; }

if [ "$build" = 1 ]; then
  [ -f "$CONFIG" ] || { echo "no $CONFIG: copy config/service.example.json and fill it in"; exit 1; }
  # --target-platform keeps the build hooks from looking for an Android SDK.
  (cd "$ROOT" && flutter build bundle --debug --target-platform="linux-$ARCH" \
    --dart-define-from-file="$CONFIG")
fi
[ -d "$ROOT/build/flutter_assets" ] || { echo "no build yet: run without --no-build"; exit 1; }

# The bundle as ivi-homescreen expects it.
rm -rf "$CREW_BUNDLE"
mkdir -p "$CREW_BUNDLE/data" "$CREW_BUNDLE/lib"
cp "$BUNDLE/data/icudtl.dat" "$CREW_BUNDLE/data/"
cp "$BUNDLE/lib/libflutter_engine.so" "$CREW_BUNDLE/lib/"
cp -R "$ROOT/build/flutter_assets" "$CREW_BUNDLE/data/flutter_assets"

# Crew shows the time of the place where the bus drives: the demo bus is in
# Tokyo. The cluster gets the same time zone. Crew speaks the system's
# language (needs ivi-homescreen v3.2.0 or newer): Japanese unless LANG is set.
export TZ="${TZ:-Asia/Tokyo}" LANG="${LANG:-ja_JP.UTF-8}"
# Sized to watch both screens over VNC on a laptop. Crew at 1280x800 and a
# pixel ratio of 1.1 is 1163 dp wide: the on-the-road screen keeps its map
# column (from 1100 dp). For a car's own screens, for example
# CENTRE_SIZE=1920x1080 CENTRE_PIXEL_RATIO=1.5 CLUSTER_SIZE=1920x720.
export CENTRE_SIZE="${CENTRE_SIZE:-1280x800}" CLUSTER_SIZE="${CLUSTER_SIZE:-1280x480}"
export BUNDLE CENTRE_BUNDLE="$CREW_BUNDLE" CENTRE_PIXEL_RATIO="${CENTRE_PIXEL_RATIO:-1.1}"
exec "$MAPLIBRE_IVI/tools/run-two-screens.sh"
