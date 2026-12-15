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
- no "phone that stays in one bus" setup.

## The map

`maplibre_gl` has no Linux version, so on a car screen the on-the-road map (#127) is drawn with
maplibre-ivi's `MapLibreMap` (`lib/src/car/car_road_map.dart`, vehicle-app#153), from the same
plain data as on phones (`RoadMapData`, `roadLineGeoJson` and the other two):

- maplibre-ivi takes its sources from the style, so Crew fetches the map style once, adds the
  route's three GeoJSON sources and the layers in the phone's colours on top, makes the style's
  relative URLs absolute and loads it from a file in the app's cache folder. Without a connection
  it tries again every 30 s; meanwhile the map column stays empty. A new style (theme, language)
  is set on the same map once it is ready;
- the bus is followed at zoom 16; without a bus the camera shows the whole line;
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
