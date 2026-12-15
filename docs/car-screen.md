# Crew on a car screen (AGL)

Crew can run on the centre screen of a car with Automotive Grade Linux, through the
[ivi-homescreen](https://github.com/toyota-connected/ivi-homescreen) Flutter embedder
(vehicle-app#137). This page covers what works today and how to build it.

## What is different on a car screen

`carScreen` (`lib/src/car/car_screen.dart`) is true on Linux. There Crew leaves out what only
Android has (vehicle-app#150):

- no Traccar Client SDK and no foreground service: the shift runs, and the device sends no
  positions of its own yet (the car's position comes over KUKSA, vehicle-app#151);
- no permission screen, no phone check, no screen lock control, no phone status and no position
  settings;
- no camera: a setup or join code is pasted or typed instead of scanned;
- no web view, so no captcha: the email sign-in only works against a project without captcha (a
  local stack). The real car screen signs in as its bus (vehicle-app#154);
- no "phone that stays in one bus" setup.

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
