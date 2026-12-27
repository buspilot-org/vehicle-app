# Crew on a car screen (AGL)

Crew can run on the centre screen of a car with Automotive Grade Linux, through the
[ivi-homescreen](https://github.com/toyota-connected/ivi-homescreen) Flutter embedder
(vehicle-app#137). This page covers what works today and how to build it.

## What is different on a car screen

`carScreen` (`lib/src/car/car_screen.dart`) is true on Linux. There Crew leaves out what only
Android has (vehicle-app#150):

- no Traccar Client SDK and no foreground service. The bus's position comes from the car over
  the KUKSA Databroker instead (vehicle-app#151), see below;
- no permission screen, no phone check, no screen lock control, no phone status and no position
  settings;
- no camera: a setup or join code is pasted or typed instead of scanned;
- no web view, so no captcha: the email sign-in only works against a project without captcha (a
  local stack). The real car screen signs in as its bus (vehicle-app#154);
- no "phone that stays in one bus" setup;
- the language, and with it the map's labels, comes from the system's `LANGUAGE`, `LC_ALL`,
  `LC_MESSAGES` and `LANG`. ivi-homescreen has passed them to Flutter since v3.2.0; with an older version,
  Crew is always in English (vehicle-app#241).

## The map

`maplibre_gl` has no Linux version, so on a car screen the on-the-road map (#127) is drawn with
maplibre-ivi's `MapLibreMap` (`lib/src/car/car_road_map.dart`, vehicle-app#153), from the same
plain data as on phones (`RoadMapData`, `roadLineGeoJson` and the other two):

- maplibre-ivi takes its sources from the style, so Crew fetches the map style once, adds the
  route's GeoJSON sources and the layers in the phone's colours on top, makes the style's
  relative URLs absolute and loads it from a file in the app's cache folder. Without a connection
  it tries again every 30 s; meanwhile the map column stays empty. A new style (theme, language)
  is set on the same map once it is ready;
- the bus is drawn where the car says it is (a new place once a second, to which it glides with
  the camera, so it is up to a second behind), so that Crew's map and the driver's
  screen show the same place (vehicle-app#245). While the car sends nothing, it is drawn where the
  engine last saw it, as on phones, so it may move back a little when the car falls silent;
  a tablet that sends the bus's positions does the same with its own place while the trip runs
  (`OwnPosition`, vehicle-app#249);
- on the trip the camera follows the bus; before it, or off the route, it shows the whole line
  with the bus, flat and north up;
- a button on the map changes how it follows (`MapViewMode`, vehicle-app#247; tablets have it too,
  phones do not): direction of travel up (the default), north up, 3D wide and 3D close. The choice
  is kept on the device. An arrow on the bus shows its direction; while the bus stands, the map
  keeps the last one;
- no gestures; the attribution of the style's sources is shown in a small line;
- the tile cache is a file in the app's cache folder (per user, `XDG_CACHE_HOME`);
- the native library comes from `MAPLIBRE_IVI_LIBRARY`, else `libmaplibre_ivi.so` on the library
  path. When it does not load, or lacks a call the map needs, the on-the-road screen has no map
  column. The library bundles MapLibre Native and its dependencies: their licence notices ship
  with it on the car's image, not with Crew.

## The bus's position from the car

During a shift, `CarScreenTracking` (`lib/src/car/car_tracking.dart`) reads
`Vehicle.CurrentLocation.Latitude`, `.Longitude`, `.Heading` and `Vehicle.Speed` from the KUKSA
Databroker, with the Dart client of [maplibre-ivi](https://github.com/dkastl/maplibre-ivi)
(`maplibre_ivi_vehicle`, BSD-2-Clause, pinned to a commit). It sends them to the engine like a
phone does: OsmAnd to `/v1/positions` with the shift's device ID, every 10 s.

- The broker's address is `KUKSA_ADDRESS`, else `127.0.0.1:55555`.
- The broker keeps a signal's last value after its writer has gone. So before each send Crew asks
  whether the car writes its position right now (a new latitude timestamp within 2.5 s). The
  car's position source must therefore write at least once a second, also while standing still;
  then a standing bus stays live and its position goes out again with the current time.
- When the car writes nothing, or there is no broker, nothing is sent. The shift screen says
  calmly that the car is not sending its location right now, and Office shows the bus as
  "position missing". It goes on by itself once the car sends again.
- As soon as the engine has taken a position, Crew asks it for the trip: the stops then follow the
  bus within about 10 s. The engine alone decides which stops were reached.
- Positions that cannot be sent (offline) are not kept: the next one is newer.

## The trip on the driver's screen

While a trip of the shift's bus runs or is due, `CarRouteHandover` (`lib/src/car/car_route.dart`,
vehicle-app#152) hands it to the driver's screen of maplibre-ivi over the same broker:

- `Vehicle.Cabin.Infotainment.Demo.Mode` is set to `shuttle`, once;
- `Vehicle.Cabin.Infotainment.Navigation.Route.GeoJSON` gets a FeatureCollection: the trip's
  route line (`/v1/live/trips/:id/shape`; the stops joined when the engine has none), then the
  stops in order as Points with `kind: "stop"`, `name` (ja) and `name_en`;
- a stop without a place is left out;
- a stop more than 38 m from the line is left out and logged (the driver's screen refuses a
  route with a stop more than 40 m away, measured a little differently); without a line of two
  points, no route is sent;
- it is written when it changes (another trip, or the line arriving) and again every 5 minutes, so
  a restarted broker gets it back. It is cleared (an empty text) when the trip ends or goes away
  and when the shift ends. Without a route of Crew's since it started, the driver's screen is left
  as it is;
- the trip is followed also while another app is in front of Crew on the car screen.

## Build and run

With the Flutter version of ivi-homescreen (see `.flutter-version` there):

```sh
flutter build bundle --debug --target-platform=linux-arm64   # or linux-x64
```

Pass `--target-platform`: without it the build hooks expect an Android SDK. Then put the bundle
together as ivi-homescreen expects it:

```text
<bundle>/data/flutter_assets/   # build/flutter_assets
<bundle>/data/icudtl.dat        # from the Flutter engine
<bundle>/lib/libflutter_engine.so
```

and start it with `homescreen -b <bundle> --backend=wayland-egl -w 1280 --height 800`.

When the sources are copied from macOS with `tar`, leave out the `._*` metadata files
(`COPYFILE_DISABLE=1`), or `gen_localizations` fails to read them.

## Two-screen demo

The demo for vehicle-app#155: Crew on the centre display, and maplibre-ivi's cluster (the driver's
view) on a second display above it. Crew is the bus screen of a demo bus in Tokyo. The car drives a
6.6 km loop around the Imperial Palace, simulated and fed into the KUKSA Databroker. Crew sends the
car's position to the engine and hands each trip to the cluster, which shows the route and its
stops among PLATEAU buildings.

![The cluster above, Crew on the centre display below](screenshots/car-screen-two-screens.png)

Everything runs in maplibre-ivi's development container (`spike/wl-server` there), on two
headless outputs, with the CPU drawing (llvmpipe).

1. **The container and the cluster.** Set up the container and build the plugin and the example
   app as maplibre-ivi's `docs/texture-plugin.md` says, with ivi-homescreen v3.2.0 or newer (for
   Crew's language) and maplibre-ivi checked out at `/work/maplibre-ivi` (else set `MAPLIBRE_IVI`). Publish two VNC ports when you create the
   container, on the host's loopback only: `-p 127.0.0.1:5901:5900 -p 127.0.0.1:5902:5901`. The plugin must have its own C++ runtime
   (maplibre-ivi#72); with an older one Crew stops within minutes when map fonts fail to load.
2. **A bus to drive.** On the project Crew connects to, the Tokyo demo operator from the server's
   `supabase/scripts/demo-car-screen.sql` (server#296): one bus, 1号車, with sign-in on, two drivers planned for
   the whole day and a trip every 30 minutes around the clock.
3. **The broker and the drive.** Start the KUKSA Databroker with maplibre-ivi's VSS overlay, and the
   simulated drive in shuttle mode, as maplibre-ivi's `docs/simulated-drive.md` ("Running it")
   says:

   ```sh
   tools/drive-feeder.sh --mode shuttle --hazard-at-stops   # in maplibre-ivi, in the container
   ```

4. **Both screens.** With `config/service.json` for that project, in this repository in the
   container:

   ```sh
   VNC_PORT=5900 CLUSTER_VNC_PORT=5901 tool/car_screen_demo.sh
   ```

   It builds Crew, puts its bundle together (`/work/crew-bundle`) and starts both screens with
   maplibre-ivi's `tools/run-two-screens.sh`; `--no-build` starts the last build. Crew shows Tokyo
   time and speaks Japanese (`TZ` and `LANG`, `Asia/Tokyo` and `ja_JP.UTF-8` unless set;
   `LANG=en_US.UTF-8` for English). The screens are sized to fit both VNC windows on a laptop:
   Crew 1280x800 at a pixel ratio of 1.1 (wide enough for the on-the-road screen's map column),
   the cockpit 1280x480. For a car's sizes, set `CENTRE_SIZE=1920x1080 CENTRE_PIXEL_RATIO=1.5
   CLUSTER_SIZE=1920x720`.
5. **Connect the bus screen.** Make a code for the bus's screen in Office: Vehicles, the bus's "Bus
   screen" (as an owner or editor). The code works once, for 30 minutes. Open two VNC viewers:
   Crew's screen on the host's port 5901 and the cockpit (maplibre-ivi's cluster) on 5902 (with TigerVNC,
   `127.0.0.1::5901` and `127.0.0.1::5902`). In Crew's, tap "Use as the bus screen", type the
   code and connect, then tap a driver's name and start the drive. Until vehicle-app#174 is fixed,
   Crew forgets the connection when it restarts; make a new code then.
6. **Watch.** Crew shares the car's position. When a trip of the bus is due, Crew hands its route
   and stops to the cluster (the cluster's log says "route set over KUKSA"), and the shift screen
   offers "On-the-road screen" with the map and the stops. The trip starts when the bus reaches its
   first stop. A lap took 10 to 12 minutes in our runs, so the bus is on a trip for about a third
   of every 30 minutes.

To record a video, stream screenshots of both screens from the container into a file on the host.
Replace `wayland-1` with the display name the script printed first (`sway display: …`):

```sh
podman exec maplibre-ivi-spike bash -c 'end=$(( $(date +%s) + 120 )); \
  while [ $(date +%s) -lt $end ]; do \
    XDG_RUNTIME_DIR=/run/user/0 WAYLAND_DISPLAY=wayland-1 grim -t ppm -; done' \
  | ffmpeg -loglevel error -use_wallclock_as_timestamps 1 -f image2pipe -c:v ppm -i - \
      -vf fps=30 -c:v libx264 -pix_fmt yuv420p -crf 20 car-screen-demo.mp4
```
