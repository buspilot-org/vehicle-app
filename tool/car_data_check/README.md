# Car data check

A small Android app for one question (vehicle-app#267): what does a car share over Android Auto, and is it
better than what the phone knows itself? It records the car's speed, position, direction and compass next to the
phone's own positions. It is a tool for a test, not a part of Crew: a project and an app ID of its own
(`org.buspilot.cardata`), so that it stands next to Crew on the phone and nothing of it, such as the permission for
the car's speed, gets into Crew.

## Build and install

```sh
export ANDROID_HOME=...   # the Android SDK
android/gradlew -p tool/car_data_check testDebugUnitTest assembleDebug
adb install -r tool/car_data_check/build/outputs/apk/debug/car_data_check-debug.apk
```

The pull request check does not build it or run its tests. An app that does not come from Google Play shows up in
the car only with "Unknown sources" on in Android Auto's developer settings.

## Use in a car

1. While parked: open **Car data check** on the phone, tap **Start** and allow the precise location.
2. Connect the phone, open **Car data check** on the car's screen. It says "The check is running".
3. Drive a while, if possible also between tall buildings or through a tunnel. Nothing to do or read on the way.
   Another app, also Crew, can come to the front in the car. If the car's gaps get long then, it stopped for that.
4. Parked again: tap **Stop** on the phone. The summary has no places in it and can go into an issue. The file with
   all values shows where the phone was: share it only with people who may know that.

Everything stays on the phone until it is shared or deleted there. The app has no internet permission.

## Reading the summary

- "not offered": the car says that it does not share this. "nothing yet": it said nothing at all. "NOTHING FOR": it
  came, and then stopped.
- Each value is held against the phone's combined position, in between two fixes. Holes of over 3 s in the phone's
  positions are left out, so a tunnel may be missing: look for it in the file.
- The summary says how far the two are apart, not which one is right. That takes a look at the file on a map.
- **To the side** is how far the car's position is off the phone's way. **Along the way** is mostly delay: the phone's
  fixes have the time they were measured at, the car's values only the time they came. A car that is right but half a
  second late is 5 m behind at 36 km/h. Its direction in bends and its speed while braking are late in the same way.
- The speed on the dashboard is a value of its own: dashboards often show a little more than the car drives.
- "Its GPS alone" against the combined position: when the combined one sticks to the car's position and not to the
  phone's GPS, Android uses the car's already.
- Direction and compass count only from 3 m/s on: a phone that stands does not know where it points. A compass that
  is off by the same few degrees all the way may mean the magnetic north (in Japan 5 to 10 degrees to the west).
- In the file, `age_ms` is how old the value is by the time Android Auto gave it, which need not be when the car
  measured it.

## What is known so far

From the car simulator (Desktop Head Unit 2.0, Android Auto 18.2, January 2027):

- It can play all four: `location = true`, `speed = true` and `compass = true` under `[sensors]` in its
  configuration, then the commands `location <lat> <lon> <accuracy> <altitude> <speed> <direction>`, `speed <m/s>`
  and `compass <direction>`. Each comes once per command.
- Android Auto hands the simulator's speed on as the one on the dashboard, and says "not offered" for the raw one. If
  real cars do the same, Crew has to read the dashboard's.
- The car's data needs interface 3 of Android Auto (`carAppApiLevel`). An app can ask for less in its manifest and
  look at the level while it runs, so older cars go on working.
- Android counts the permission for the car's speed as location. Asked for alone, with location allowed, it is given
  without a question to the person. Asked for together with location, it is left out without a word. So Crew has to
  ask in a step of its own, and to say itself what it is for.
- `CarValue.getTimestampMillis` gives nanoseconds for some values, not milliseconds.
