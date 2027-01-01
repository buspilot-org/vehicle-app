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

- "not offered": the car says that it does not share this. "nothing yet": it said nothing at all.
- Each value is held against the phone's position at the same moment, in between two fixes. **To the side** is how
  far the car's position is off the phone's way. **Ahead or behind** is mostly one of the two being late.
- "Its GPS alone" against "combined position": when the combined one sticks to the car's position and not to the
  phone's GPS, Android uses the car's already.
- Direction and compass count only from 3 m/s on: a phone that stands does not know where it points.
- In the file, `age_ms` says how old a value was when it came.

## What is known so far

From the car simulator (Desktop Head Unit 2.0, Android Auto 18.2, January 2027):

- It can play all four: `location = true`, `speed = true` and `compass = true` under `[sensors]` in its
  configuration, then the commands `location <lat> <lon> <accuracy> <altitude> <speed> <direction>`, `speed <m/s>`
  and `compass <direction>`. Each comes once per command.
- The car's data needs interface 3 of Android Auto (`carAppApiLevel`). An app can ask for less in its manifest and
  look at the level while it runs, so older cars go on working.
- Android counts the permission for the car's speed as location. Asked for alone, with location allowed, it is given
  without a question to the person. Asked for together with location, it is left out without a word. So Crew has to
  ask in a step of its own, and to say itself what it is for.
- `CarValue.getTimestampMillis` gives nanoseconds for some values, not milliseconds.
