# Buspilot vehicle app

Android app that runs on a phone in the bus. It is part of [Buspilot](https://buspilot.org), a bus tracking service for privately operated buses (schools, kindergartens, driving schools, hotel shuttles, sports clubs).

What it does (planned):

- Sends the bus position straight to the Buspilot engine with the [Traccar Client SDK](https://www.traccar.org/traccar-client-sdk-flutter/) (OsmAnd protocol; no Traccar server), also while the screen is off. GPS pauses while the bus is parked.
- Sends tag sightings and device health to the Buspilot engine as vehicle events (the SDK cannot attach extra data to positions).
- Starts and ends trips automatically from the schedule, so nobody in the bus has to press a button.
- Records a route by driving it once.
- Scans Bluetooth (BLE) tags carried by passengers for the boarding check.
- Reports battery level, temperature and health, so the operator is warned before the phone fails.
- Runs as the only app on a dedicated phone (kiosk mode).

Android only for now: iOS restricts background Bluetooth scanning, which the boarding check needs. An iPhone version with trips and tracking is being tried (see [iPhone trial](#iphone-trial)).

## Development

```bash
flutter pub get
flutter run
```

**Texts.** The texts are in `lib/src/l10n/app_en.arb` and `app_ja.arb`
(Japanese first). After adding or removing a text, or changing its
placeholders, run `flutter gen-l10n` and then
`dart run tool/gen_ja_phrased.dart`: the app shows Japanese texts with line
breaks only between phrases (BudouX), so no sentence ends with a lonely
「す。」 on its own line (vehicle-app#25). The tests fail while the phrased
file is out of date. In widget tests, look up Japanese texts with
`findText` from `test/helpers/ja_text.dart`, not `find.text`.

A plain `flutter run` has no [build config](#build-config), so the first
screen offers only the setup QR code. To try "Sign in with email" against a
local Supabase stack (server repository, `supabase start`), put the local
values in `config/service.local.json` (git-ignored; same format as
`config/service.example.json`: the API URL and publishable key from
`supabase status`, with `10.0.2.2` instead of `127.0.0.1` for the Android
emulator) and run
`flutter run --dart-define-from-file=config/service.local.json`. Debug builds
accept `http://`.

## Code layout

| Folder | Content |
|---|---|
| `lib/src/tracking/` | Starts and stops the Traccar Client SDK (positions) and the background service (tags, health, events); permission flow |
| `lib/src/events/` | Vehicle events to the Buspilot engine: event format, offline queue, batch upload |
| `lib/src/ble/` | Bluetooth tag scanning |
| `lib/src/device/` | Battery and device health, start on boot, kiosk mode |
| `lib/src/config/` | Settings (Buspilot address, positions, engine, tag IDs) |
| `lib/src/setup/` | Phone setup: sign in first (the build's service, the person's operators), QR code from Office or by hand, registering a shared phone, the app mode, the phone's tracking ID |
| `lib/src/shift/` | Staff sign-in, check-in, takeover, checklists, crew mode, end of shift (Supabase RPCs) |
| `lib/src/messages/` | Messages between the office, the crew and the riders: notices with push, telling riders about a delay, notes to the office |
| `lib/src/recording/` | Recording a route's line by driving it once |
| `lib/src/test_drive/` | Test drives: record any drive with its stops, then drive or play it as a test |
| `lib/src/car_auto/` | The car's screen (Android Auto): what it shows |
| `packages/buspilot_ble_scanner/` | Native BLE scanner plugin |
| `packages/buspilot_battery/` | Native battery reader plugin (works in the background service too) |

### Without the phone's screen

The car's screen (Android Auto, vehicle-app#253) needs the shift and its trip also when the phone's
screen is locked, behind another app, or was never opened. So neither lives in a widget:

- `AppSession` (`lib/src/app_session.dart`) reads the setup, signs in and restores the open shift.
  `main()` starts it.
- `ShiftTrip` (`lib/src/shift/shift_trip.dart`) follows the trip of the shift's bus while the phone's or the
  car's screen shows it, and rests otherwise. Every screen reads the trip from there.
- `CrewEngine.kt` holds the one Flutter engine for both. It ends with the last screen that uses it.

### The car's screen (Android Auto)

Crew is a navigation app for Android Auto (vehicle-app#255): the trip's line, its stops and the bus on
a map, the next stop with its departure time, the wait at a stop, the last stop. Signing in, starting a
shift and checklists stay on the phone.

- `lib/src/car_auto/` decides what is shown and sends it as finished texts (`car_view.dart`), so that
  they come from the same ARB files as the phone's. `car_trip.dart` follows the shift and moves the bus
  with the phone's own position about once a second; between trips it does so too, in a shift only.
- `android/.../car/` draws it. `CarMap.kt` uses the MapLibre library that `maplibre_gl` brings to the
  phone's map: an ordinary map view on a virtual display over the surface the car gives. Keep its version in
  `android/app/build.gradle.kts` the same as the one `maplibre_gl` uses (`gradlew :app:dependencies`).
- `CarGuide.kt` tells the car the next stop, for the screen behind the steering wheel and as a
  notification while another app is in front, and pauses when another app starts guiding.
- The distance follows the trip's line (`along_line.dart`). Off the line, or where the
  line passes the same place twice and it is not clear which time it is, there is none.
- The next turn comes from the shape of the line alone (`turns.dart`, vehicle-app#256): left, right, sharp
  or turning round, without street names. Crew does not know the roads, so a bend as tight as a street
  corner counts as a turn, and keeping left or right at a fork is not told.
  Round an island of less than about 20 m radius, the short way in may be left out. A line that only joins the
  stops gives no turns, and a
  recorded drive with poor GPS can show one too many.
- **Off the route** (vehicle-app#257), **Way back** opens Google Maps on the phone, to the stop the bus goes to
  next; Crew does not know the roads. Back on the route Crew says so and waits for a tap, so that it does not
  cut Google Maps off; without Google Maps it goes on by itself. `CarPause.kt` decides this. Google Maps plans for
  cars, so the car says to watch height and width limits, as the phone does. Wherever the driver has to go to the
  phone, the car says to do so only when it is safe or once stopped (Google's rule VI-1, vehicle-app#283).
- **Another place asked for** ("navigate to …", by voice or from another app): a message says that Crew only
  guides along the trip, with a button for Google Maps on the phone. The trip goes on. `OtherPlace.kt` has the
  message, `NavRequest.kt` reads the request (test: `cd android && ./gradlew :app:testDebugUnitTest --tests
  'org.buspilot.vehicle.car.*'`; the pull request check does not run it). The few texts Android itself shows are in
  `res/values*/strings.xml`.
- **The view of the map** (vehicle-app#266): a button goes through the four views of the large screens
  (`MapViewMode`): direction of travel up, north up, 3D wide, 3D close. The car says the name of the new view. The
  choice is kept on the phone, apart from the one on a large screen. Without a place of the bus there is no button.
- **The look of the map** (vehicle-app#266) is chosen in the settings on the phone, for every map of Crew
  (`map_theme.dart`): standard, golden hour, or the rider app's quiet map. A bus's own screen has no settings and
  offers it in its menu while no shift runs. The car decides between light and dark.
- **The phone shows the stops** (vehicle-app#264) while Crew with a trip is in front on the car's screen: the stop
  list comes by itself and follows the bus. A swipe shows the other pages for 20 seconds. When the car is unplugged
  or shows another app, the driving view comes back. Nothing wakes or unlocks the phone.
- **Demo drive** (vehicle-app#257): on the car's screen before a shift, also without a sign-in or signal. It
  plays the sample trip in `demo_drive.dart`, marked "Demo drive"; a shift ends it. Android Auto lets it start
  only while parked and says so otherwise. Google's own test starts it too:
  `adb shell dumpsys activity service <app ID>/org.buspilot.vehicle.car.CrewCarAppService AUTO_DRIVE`.

To try it, use Google's [Desktop Head Unit](https://developer.android.com/training/cars/testing/dhu) with a
phone or an emulator that has Android Auto: turn on its developer mode, "Start head unit server", then

```sh
adb forward tcp:5277 tcp:5277
"$ANDROID_HOME/extras/google/auto/desktop-head-unit"
```

A build that does not come from Google Play shows up in the car only with "Unknown sources" on in Android
Auto's developer settings.
Android Auto takes the car as driving while the phone's own position is moving; for "parked", let the phone
(or the emulator's position) stand still.

What a car shares itself (speed, position, direction) is not used yet (vehicle-app#267).
[tool/car_data_check](tool/car_data_check/README.md) is a small app of its own to find that out in a real car.

### Test drives

To test or show Crew anywhere, without a route from the office (vehicle-app#259): menu, **Test drives**, on Android phones while no shift runs.

- **Record:** drive any way once and tap **Stop here** while the bus stands. The first and the last stop come by themselves; names can be given afterwards.
- **Drive it as a test**, or **let it play** without driving. The screens are those of a real trip, with a yellow "Test drive" bar on top.
- Nothing leaves the phone: `TestDrive` (`lib/src/test_drive/test_drive.dart`) answers in place of the engine (`RoadApi`) and works out the stops with the same `TripFollower` as a real trip without signal. Recordings are files in the app's own storage, so they work without signal and stay until someone deletes them there.
- A shift comes first: starting one ends a test, closes these pages, and finishes and keeps a recording.
- A recording or a driven test that has not moved for 30 minutes ends by itself; the recording is kept. While one is on, a shared phone does not sign out and the "please update" screen waits.
- `DriveService` (Kotlin) keeps the positions coming with the screen off, with a notification, only while recording or driving a test. Both ask for the location if it is not allowed yet. They also ask for notifications, but not again after a refusal: they work without them, and Android's second and last question is left for the shift, which needs them.

### Shifts

Staff sign in on any phone and start a **shift** on a vehicle (concept: internal `concept/drivers-vehicles-shifts.md`; server: `start_shift`, `end_shift`, `join_shift`, `submit_checklist` in the server repository). Positions are sent only during a shift, and only by the driver's phone.

- **Modes** (`lib/src/setup/setup_store.dart`): *shifts* (sign-in; set up by signing in or by QR code, see [First start](#first-start-sign-in-first)) or *dedicated* (a phone fixed in one vehicle without sign-in, with the vehicle's own device ID in the settings, as before; see [Positions](#positions)). Phones that were set up before this mode existed start as *dedicated*.
- **Sign-in:** one-time code by email (Supabase Auth, the same accounts as Office; the app never creates accounts). On a registered shared phone also with a [staff card and PIN](#staff-card-sign-in). A *shared* phone signs out at the end of each shift (up to 15 minutes later while photos of a check are still being sent), and when no shift starts within 15 minutes after the sign-in; a *personal* phone stays signed in.
- **Check-in:** today's planned shift first (also yesterday's while it is not over, for a shift past midnight; a bus screen shows only what the server gives it), else the driver's vehicles (the one driven last first; one big button when there is only one). If the vehicle or this phone is already in a shift, the app asks before taking it over. The shift-start checklists the server asks for run before the start; a failed blocking item (for example in the alcohol check) stops it until a manager confirms the record in Office.
- **Tracking ID:** one per phone (`bpv-` and 32 hex digits), made on first use and bound to the operator by the server at the first `start_shift`. The engine takes positions from it only while it belongs to an open shift that tracks.
- **Crew mode:** on a vehicle without sign-in (installed tracker or dedicated phone) the driver checks in without positions from the phone. An assistant joins the driver's running shift from "Join a driver" on the start page, on their own phone or a shared one after signing in (`join_shift_screen.dart`, server#35): they pick the bus from the operator's running shifts (bus and driver's name, `shifts_to_join`), without the driver's phone. Any staff member may. The list is read when it opens, when it is pulled down and when the app comes to the front. The other way is scanning the "code for assistants" on the driver's phone; it is needed after the driver took the person off the shift, and to read the notes others wrote on it. The assistant's phone never sends positions, and leaving never ends the driver's shift.
- **The driver's view of assistants** (`assistants_page.dart`): the shift page says who rides along, with no pop-up or sound, and lets the driver take someone off. That page and the code open only while the bus stands. A bus screen or car screen shows only how many ride along, because riders can see it; joining is not offered there.
- **Start without signal** (vehicle-app#220, server#348; `kept_check_in.dart`, `shift_controller_start.dart`): each check-in loaded with signal is kept on the phone (role, vehicles, today's plan, the start and end checklists), for that person and up to 14 days. Without signal, or when the server does not answer within 10 seconds, the app shows it and the drive starts from it: the kept start checks, then the shift and tracking at once. The start, its checks and a later end wait in the outbox (`shift_outbox.dart`) with the driver's own times and go out in that order once there is signal.
  - *Nothing double:* the shift and each check get their ID on the phone, also when started with signal, so sending again after a lost answer or a restart changes nothing.
  - *Checks are never skipped:* a bus whose checks this phone has not loaded cannot start without signal. A failed blocking check holds the start on this phone for 24 hours, also after a new sign-in; the server decides again once there is signal.
  - *Another driver on the bus meanwhile:* both shifts are kept and nobody is stopped; Office shows a quiet note.
  - *The server refuses the start* (for example, the person may no longer drive the bus): the phone keeps it with its checks, end and notes, says that the office needs to look at it, and tries again. Other drives go out meanwhile; when the next drive sends its positions, the ones of the refused drive go too, and the engine drops them. After 7 days it is dropped, and the person is told.
  - *What needs signal:* signing in, by email or staff card; joining as an assistant; showing the code for assistants and taking one off the shift; changing the bus. On a shared phone and a bus screen the kept check-in goes with the sign-out, at the end of each drive, so there the person signs in or is picked with signal first; losing it after that is fine. The start is sent while the app is open with that person signed in, not from the background service. With the app closed and the start not sent, the phone stops recording 20 hours after the start.
- **Photos in checklists** (server#32; `checklist_photos.dart`): for a question of kind "photo" the app's own camera screen takes up to 3 photos. The app shrinks each on the phone to at most 1600 pixels on the longest side and saves it anew as a JPEG, without place, time or phone model; nothing goes to the gallery.
  - *Never in the way:* a required photo can be answered with "No photo this time", and no check, start or end waits for a photo. The check goes first; the photos follow by themselves, also over mobile data.
  - *Without signal* they wait in the app's own storage and go out once the check has arrived and the person who took them is signed in. After 7 days they are deleted. A shared phone stays signed in after the end until they are sent, at most 15 minutes (counted from when an end made without signal has gone out); what is left goes when that person signs in there again, and the next person is never held up.
  - *On a car screen* there is no camera; the check can be sent without photos.
- **End:** the driver runs the shift-end checklists and ends the shift, which stops tracking. While the app is in front it checks the shift every minute and when it comes back; a shift that the server ended (automatically, by a takeover, or in Office) stops tracking and shows a notice.

### Recording a route's line

A route pattern without a line on the map gets one from a drive (vehicle-app#228; server: "Recording a pattern's line" in the server repository). The driver opens "Record a route" on the shift screen, picks the route and starts; the drive is a live trip of the bus without planned times, which riders never see. One that Office planned shows on the same screen. The office checks the line afterwards; the app neither reads nor decides it. The list leaves out patterns that are over, and says from when one of the next timetable is used. Such a way can be driven before that day (`trip_pattern.valid_from`, `valid_until`; vehicle-app#237, needs server#485).

- **Offered** to the driver while the operator has patterns without a line. Starting needs signal; a second tap gets the same drive. No trip runs then, so the app does not follow the bus: the driver is asked whether it stands. Not on a bus screen.
- **Positions every 2 s** while this phone sends the bus's positions and the drive runs, or was started on this phone (`recording_drive.dart`, `TrackingController.setRecording`). GPS then does not pause while the bus stands, because it would resume only 100 m further on. The settings are not changed. Without signal the positions wait on the phone as always.
- **Back to the usual pace** when the drive ends, is cancelled or gives way to a timetabled trip, when the shift ends or moves to another bus, and when the engine does not show the drive within 12 minutes. What the engine says about the bus's trip decides; without an answer nothing changes. The app asks it every minute behind another app too, from when it has seen the drive (also a planned one, or one that waits for another trip) until it is over. A drive that Office plans while the app is behind another one is noticed when the app is opened.
- **After an app restart** the pace is the same at once: the drive is kept on the phone (`ConfigStore.recording`). Without an answer of the engine about it for 3 hours, for example because the app stays closed, the background service goes back to the usual pace.
- **The end:** the engine ends the drive when the bus leaves the last stop. The driver can also end it, at the last stop with one button; ending the shift there ends it too. While more than 20 positions still wait on the phone, the app offers to wait first, as what comes after the end may be missing in the line.

### Messages

Between the office, the crew and the riders (vehicle-app#21; server: `crew_notice`, `late_message`, `shift_note` in the server repository). Not on bus screens.

- **While driving:** nothing pops up, and the driver can read, choose or type nothing while the bus moves on its trip. A page or dialog that is open closes when the bus starts moving (`WhileStanding`); a note keeps its text for the next stop. Without signal, off the route or without a recent position the app cannot tell from the engine: it asks whether the bus is stopped before it opens a page. The answer counts for 2 minutes, then the page closes and it asks again; without signal the phone's own positions close it earlier when the bus drives. Between trips the app does not know whether the bus drives, and does not ask. An assistant's phone does not drive, so theirs stay usable.
- **Notices from the office:** listed in the app, new ones first; opening the list marks them as read. At a stop a small dot on the shift details says there is a new one, or that the person's planned shifts have changed. The list is read again when the engine's stream says something changed, when a push arrives, and when the app comes to the front.
- **My shifts** (vehicle-app#219): the person's own planned shifts of the next two weeks (`my_planned_shifts`), from the menu, the shift screen, or a tap on a push. What is new, changed or cancelled since they last looked is marked, with the hours and the bus from before; a change counts as seen once its card was on the screen (`mark_plan_seen`), and what they have seen is not pushed any more. A shift that somebody else has now is shown as cancelled, without saying who has it. While something is new, the start page says so. When the app reads another plan here than before, it reads the start page again too, so a cancelled shift can't be started there (vehicle-app#224).
- **Push** (Android, Firebase Cloud Messaging): there are three kinds: a notice from the office came (`crew_notice`), a shift is coming up (`shift_reminder`), my planned shifts have changed (`plan_change`). The notification only says which of these it is, never the notice's text, a time, a bus or a name, on a quiet channel (`office_notices`). Nothing comes during an open shift. When they come, the server decides (its README, "Shift reminder and plan changes"). Each person can switch off the last two under "My shifts", for every phone they sign in on; notices always come. A tap opens the notices or "My shifts"; a reminder for a shift today opens the start page, where it is started. The phone's push target belongs to the sign-in: `register_crew_push` after sign-in, `remove_crew_push` before every sign-out, also the automatic one on a shared phone. The phone then gives the target up itself and tries again until that worked, so a sign-out without signal ends the pushes too. Push needs the app's Firebase config ([Build config](#build-config)); without it the app works as before, without push.
- **Telling riders about a delay:** minutes and a reason, no free text, with a preview in Japanese and English. It goes out 20 seconds after sending and can be stopped until then; later it can be taken back. The office can switch this off.
- **Notes to the office:** saved with the shift, readable by the office and the shift's crew. They may name children: the text is not kept on the phone once it is sent. Without signal a note waits in the outbox (`shift_outbox.dart`, as a shift end does) and is sent with the time it was written; one that could not be sent for 7 days is dropped, whoever is signed in, and its writer is told.

### Positions

The phone sends positions **directly to the Buspilot engine** (vehicle-app#29, server#41): the Traccar Client SDK posts each position to `https://<engine>/v1/positions` in the OsmAnd format (fields `id`, `lat`, `lon`, `timestamp`, `speed`, `bearing`, `accuracy`, …), buffers them on the phone while offline and resends until the engine answers `2xx`. There is no Traccar server in between. What the engine does with them: server repository, `engine/README.md`, "Positions (OsmAnd)".

- **Address:** in shift mode the setup QR's `traccarUrl`; on a dedicated phone the "Buspilot address" in the settings. Both are handed to the SDK unchanged.
- **Device ID:** the shift phone's tracking ID, or on a dedicated phone the vehicle's fixed ID, entered in Office for that vehicle (`vehicle.traccar_device_id`, with "sign-in required" off). The engine ignores IDs shorter than 16 characters (they could be guessed), so new IDs are `bpv-` and 32 hex digits for dedicated phones too.
- **No token:** the SDK sends no per-phone token, and the engine does not ask for one; the long random ID is the phone's credential. The ID travels in the form body, not in the URL.
- **A short ID with the engine address** is refused in the settings (and the phone shows "settings incomplete"): the engine answers such positions with `200` and drops them, so nothing would arrive and nobody would notice.
- **Phones set up for the old Traccar server** keep sending there until that server is switched off; the app does not rewrite the address on its own. In shift mode the check-in screen asks calmly to scan the setup QR code from Office again when `traccarUrl` does not end in `/v1/positions`; on a dedicated phone the main screen asks to have the settings checked (old address or an ID shorter than 16 characters), and the settings say what is wrong.
- **Without signal** the next stop on the on-the-road screen moves on with the phone's own positions, read from the ones the SDK still keeps (`lib/src/road/followed_trip.dart`, vehicle-app#186; Android only). It goes by how far the bus is along the trip's route line, as the engine does; without a line (imported trips, live trips without a route) nothing is guessed. The engine stays the source of the stop record: once it answers and has worked in the kept positions, its answer counts alone.
- **A shift started without signal** (vehicle-app#220): the engine drops positions of a phone whose shift it does not know, with a `200`. So until the start has arrived and the engine says that it follows the shift, the SDK gets an address on the phone itself where nothing listens (`holdAddress`) and keeps the positions; then it gets the real address and sends them. If the engine gives no answer to the question, they go after about 2 minutes. The engine takes positions up to 24 hours after the shift ended; where another phone was on the bus at the same time, it uses that one's. A car screen's own positions are not kept.
- **When the signal is back**, the on-the-road screen soon asks the engine again (vehicle-app#207): within 3 seconds after Android reports a working network (`ConnectionBack.kt`), at a random moment so that many phones do not call at once. Where Android reports nothing, the kept positions having gone out tells it, on a running trip. While the engine itself answers with errors, the longer waits stay.
- **Stops in any order** (vehicle-app#201, server#120): the last stops of a live trip that Office leaves open (`anyOrder` in the live API). `RoadTrip.stops` is in the order the bus takes them: the ones reached, the one the engine gives an expected time for (the bus is on its way to it), then the open ones (`RoadTrip.openFrom`). While two or more are open and none has a time, the screen names no next stop, a line above them says that their order is open, the map does not join them, and Google Maps gets no destination among them. The phone's own positions never mark one as reached; only the engine does. After more than one failed call the stop the bus was last seen heading to is open again.
- **Rollout order:** Office must hand out the engine address in the setup QR code (office#30) before or together with this app version; otherwise a newly set-up phone keeps showing the note.

### First start: sign in first

Decided in vehicle-app#82 (2026-12-02). After the welcome and privacy pages,
the first screen offers, in this order:

1. **Sign in with email** (メールアドレスでログイン), the main way: a driver
   on their own phone. The app signs in to the Buspilot service of the build
   ([build config](#build-config)) with the email code, then reads the
   person's operators from their staff roles (`staff_role` with its
   `operator`, allowed by row-level security; no server change was needed).
   One operator: straight in. Several: the person picks one ("Choose your
   operator", sorted by name). None: a calm note to ask the office for an invitation, and a
   way to use another address. Leaving before an operator is chosen signs
   out again. The phone is then set up exactly as if that operator's setup
   code had been scanned for a *personal* phone: the service's Supabase
   project, key and engine position URL (these are the same for every
   operator of one service; Office puts the same values in every setup code)
   and the chosen operator. The person is already signed in, so the
   check-in screen follows.
2. **A phone for several drivers** (何人かで使う端末): the setup QR code from
   Office ([below](#phone-setup-qr-code)): confirm, choose
   personal or shared (a shared phone's code also [registers
   it](#registered-shared-phones)), then sign in on the sign-in screen. It is also the way
   to set up a phone for another Buspilot service than the build's.
   "I don't have a code" and "Enter by hand" stay here.
3. **A phone that stays in one bus** (no sign-in), unchanged.

In builds with the app review setup, a small link at the very bottom says
"For app store reviewers only (not for drivers)" ([Sign-in for app
review](#sign-in-for-app-review)). A build without a service (a plain
`flutter run`, or a self-hosted build without `config/service.json`) shows
the QR code as the main way, as before.

After setup, nothing differs from a phone set up by QR code: signing out
returns to the sign-in screen of that operator (a different person who is not
staff there sees the "not set up for …" screen and can sign out). **Set up
again** (設定をやり直す, in the menu outside a shift) signs out, stops
tracking, forgets the operator (and a shared phone's secret) and returns to the first screen, for both
kinds of setup; a person with several operators uses it to switch.

### Phone setup QR code

Office shows this QR code (format v1). The payload is a UTF-8 JSON object:

```json
{
  "t": "buspilot-setup",
  "v": 1,
  "supabaseUrl": "https://xxxx.supabase.co",
  "supabaseKey": "sb_publishable_…",
  "traccarUrl": "https://engine.buspilot.org/v1/positions",
  "operatorId": "<operator.id>",
  "operatorName": "みなと交通",
  "phone": "shelf",
  "phoneCode": "ABCD-EF23-4567"
}
```

| Key | Required | Meaning |
|---|---|---|
| `t` | yes | Always `buspilot-setup`; other QR codes are ignored. |
| `v` | yes | `1`. Higher versions ask for an app update. |
| `supabaseUrl` | yes | The Supabase project URL. `https://` only (`http://` in debug builds). |
| `supabaseKey` | yes | The **publishable** key. Secret keys (`sb_secret_…`) and JWTs whose role is not `anon` are refused. |
| `traccarUrl` | yes | Where the phone sends positions: the Buspilot engine's position URL (`https://<engine>/v1/positions`, OsmAnd protocol). The key keeps its old name so that v1 stays compatible. Same `https://` rule. |
| `operatorId` | yes | `operator.id`. After sign-in the app checks the person's `staff_role` there. |
| `operatorName` | no | Shown only when confirming the setup (at most 100 characters); not kept on the phone. After sign-in the app shows the operator's current name from the server, in the app's language, and greets the person with their own name (`staff_profile`), else the one the operator gave (`staff_role.display_name`), never a name from the setup or from the account's metadata (vehicle-app#108). |
| `phone` | no | `personal` (default) or `shelf` (signs out after each shift; up to 15 minutes later while photos are sent). Can be changed on the phone. |
| `phoneCode` | no | Only for `shelf`: a one-time code that registers this one phone with the operator ([below](#registered-shared-phones)). Works once, for 30 minutes. Ignored for a personal phone. |

Unknown keys are ignored. The code holds no secrets, apart from `phoneCode`: a code with it is for one phone only, not for a wall. The same values, without `phoneCode`, can be typed in by hand ("Enter by hand").

#### Registered shared phones

Staff cards work only on phones the operator registered as shared
(vehicle-app#203, server#390). Office asks for a name for the phone and shows
a setup code with a `phoneCode`. After the confirmation the app sends it once
to the service's `register-shared-phone` function and gets the phone's own
secret (`lib/src/setup/shared_phone.dart`), kept in app storage like the
tracking ID. Neither is ever shown or logged, and the secret opens nothing by
itself.

- **Not registered** (code used, too old, or no signal): nothing is set up.
  The app says to get a new code, or offers to try the same one again. When
  only the answer got lost, the code is used up: a new one is needed.
- **Set up again**, or changing the phone to *personal*, deletes the secret on
  the phone; both say first that a new code is needed. Office lists the phone
  until someone removes it there.
- **Phones set up as shared before**, or switched to *shared* in the menu, have
  no secret and keep the sign-in by email. To register one: set it up again
  with a new code.

After a sign-in by email the app also tells the server that the person opened
this operator themself (`mark_own_sign_in`), once per sign-in and app start.
The office can make a staff card for a driver only after that.

#### Staff card sign-in

On a registered shared phone the start screen has one big button for the
staff card, with the sign-in by email below it (vehicle-app#204, server#392).
The driver scans the QR code on their card (`{"t":"buspilot-card","v":1,…}`)
and types a 4-digit PIN. The first time, and after the office made a new start
code, they type that code and choose a PIN, twice. The service's
`card-sign-in` function checks all of it, counts wrong tries and opens the
person's own session; the app decides nothing
(`lib/src/shift/staff_card.dart`, `staff_card_sign_in.dart`).

- **Only in memory:** the card, the PIN and the start code are never stored,
  shown or logged. They are forgotten after the sign-in, on "Cancel", and
  2 minutes after the scan or the last key press.
- **Without signal** the app says so and waits, for at most 2 minutes. A PIN is
  sent once, when the connection is back. When it was sent and the answer got
  lost, the driver types it again, so no try counts twice.
- **Changing the PIN** (vehicle-app#205): "Change your PIN" in the menu, for
  someone signed in on a registered shared phone, before a drive. The driver
  scans the card, types the PIN used so far, then the new one twice; all goes
  to `card-sign-in` in one request, so a wrong old PIN is said only at the end
  and counts there like one at sign-in. The change ends the person's other
  card sessions. The app renews its session right before and sends the access
  token along, so this phone stays signed in; if it can't renew it, or the
  session has ended, nothing is sent. The page closes when the person is
  signed out or a shift starts elsewhere. When the answer gets lost, the app says to try the new PIN first next
  time (`staff_card_pin_change.dart`, `change_pin_screen.dart`).
- **15 minutes:** a shared phone signs out when no shift starts within 15
  minutes after a sign-in, by card or email, also when the app comes back or
  starts again later than that. While the checks before a drive are open it
  waits up to 30 minutes. Never during a shift, nor while a shift end waits to
  be sent.
- **The card and the PIN are the driver's own:** no photo of the card, no PIN
  on it. A lost card is cancelled in Office.
- **A shift end that waits** when nobody is signed in: the start screen says
  so, without a name.

**Where a code may point** (vehicle-app#161). A code decides where the person
signs in and where the phone sends positions and, with the person's access
token, its engine calls (the on-the-road screen and the system check). A code
could be printed and pinned in the depot, and someone could replace it, so:

- A build with a service (`config/service.json`, the Play build) takes only
  codes for that service: `supabaseUrl` and `traccarUrl` must have the same
  origin (scheme, host, port) as the service's `supabaseUrl` and
  `positionsUrl`. Any other code is refused before anything is saved ("This
  code cannot be used with this app … ask your office for a new code"). The
  same holds for values typed by hand and for the code of a phone that stays
  in one bus (its `positionsUrl`), and for a Buspilot address or engine URL
  changed on the settings screen (vehicle-app#169): it must be the service's
  engine. An address stored earlier is kept, so the other settings can
  still be saved.
- The access token goes only to the engine of the build's service: the app
  makes no engine call when the setup's engine is another origin. A setup
  for another service saved before this check existed is not started; the
  phone asks for a code again.
- A self-hosted build (no service) takes any code, as before; before the
  operator's setup code (scanned or typed) is used, the confirmation shows
  the hosts it connects to, so a code from somewhere else can be noticed.
  The code of a phone that stays in one bus is taken in one step, as
  before. There, the engine that gets the access
  token is the one of the setup the person confirmed, never one from the
  settings.

### Code for a phone that stays in one bus

For a phone kept in one bus that shares its location without anyone signing in ("Use without sign-in"), Office shows a code per vehicle (Vehicles → the vehicle's QR code button; owners and editors; vehicle-app#34, server#50):

```json
{
  "t": "buspilot-fixed",
  "v": 1,
  "positionsUrl": "https://engine.buspilot.org/v1/positions",
  "deviceId": "bpv-0123456789abcdef0123456789abcdef",
  "vehicleName": "2号車",
  "operatorName": "みなと交通"
}
```

| Key | Required | Meaning |
|---|---|---|
| `t` | yes | Always `buspilot-fixed`. |
| `v` | yes | `1`. Higher versions ask for an app update. |
| `positionsUrl` | yes | The engine's position URL. `https://` only (`http://` in debug builds). |
| `deviceId` | yes | The vehicle's own device ID (`vehicle.traccar_device_id`, made by Office: `bpv-` + 32 hex). 16–64 characters; the engine ignores shorter IDs. It is the credential for the bus's location: "Replace code" in Office makes a new one, and the old phone stops. |
| `vehicleName`, `operatorName` | no | The bus name is shown on the phone ("This phone is now the phone of 2号車"; a new code brings a new name); at most 60 and 100 characters. The operator name is not shown or kept: this phone cannot read the current one (vehicle-app#108). |

Scanning it ("Use without sign-in" → "Scan the code from the office", or the main "Scan QR code" button) sets the address and the ID in one step, with no Supabase key. Scanning the operator's setup code there instead explains which code to scan, and offers to use the phone with sign-in. Typing the address and ID in the settings is under "Advanced", for the Buspilot team. The bus phone's main screen offers to scan the code again when the settings are missing or old. The settings keep Save at the bottom however far the form is scrolled, ask before leaving with unsaved changes, and say what is missing when a save is refused.

The driver's "code for assistants" is `{"t":"buspilot-join","v":2,"shift":"<shift id>","code":"<code>"}`. The code is a secret of the shift, read from the server (`shift_join_code`) each time it is shown; the server makes a new one after the driver took someone off. Version 1 had only the shift's ID and is not taken any more.

### What runs in the background

While tracking is on, two foreground services run in the app's process:

1. The Traccar Client SDK's own service sends positions to the engine. It pauses
   GPS while the bus is parked (activity recognition and a geofence), buffers
   positions in SQLite while offline and restarts after a reboot. The app sees
   no positions, only the SDK's log.
2. The app's own service (`lib/src/tracking/companion_task_handler.dart`,
   flutter_foreground_task) runs tag scanning, device health and the event
   upload in a Flutter engine of its own, so it works without the UI and also
   restarts after a reboot.

Both post the same notification ID, so the phone shows one notification. The
SDK holds a wake lock only while the bus moves; the app's service holds none,
so the phone can sleep while parked.

**The phone's health during a shift** (server#35). The driver's phone sends its
battery level, charging state, temperature and warnings to the engine
(`POST /v1/vehicle-events`), about every 5 minutes and at once when a warning
appears. The driver sees and does nothing for it. An assistant's phone and a
bus screen send none, and a shift phone never sends tags.

- *Sign-in:* the driver's session stays with the app. When the service has
  something to send, it asks the app for a current access token
  (`lib/src/events/shift_event_sender.dart`) and keeps it only for that request.
  This also works while the app is in the background.
- *Kept on the phone for up to a day:* without signal, while signed out, or
  after the app was swiped away (nobody answers the service then). After the
  shift the service stops, so what is left goes out during the next shift (then
  also what is older than a day is deleted). Ending a shift never waits for it.
- *A start or end made without signal goes first:* the engine finds the bus from
  the shift and drops health it cannot place.
- *Another use of the phone* (a phone that stays in one bus, a bus screen): the
  readings of a shift have their own file, deleted when the other use starts.
- *Shared phones:* what one driver's phone still holds is not taken with the next
  driver's sign-in; the engine drops it.

**No backups.** The app's storage holds the session, the tracking ID, a
vehicle's device ID and token, the setup, a shared phone's secret, the SDK's
position buffer and the event queue. None of it goes into Android's backup or to a new phone in a
device transfer (`android:allowBackup="false"` and
`android/app/src/main/res/xml/data_extraction_rules.xml`), because a copy
would work on another phone. A restored or new phone starts at the first
screen again: sign in with the email code, or scan the phone's setup code.
The welcome pages, the language and the screen colours are back to their
defaults too.

### Minimum supported build

Before a server change that breaks old builds goes live, the service raises
`min_build` in `public.app_version_policy` (server#149) for `app = 'crew'`
and the platform. The app reads it with the publishable key only (no
sign-in) at start and when it comes back to the foreground, at most once an
hour (`lib/src/update/`). A build number (`+N` in `pubspec.yaml`) below it
shows "Please update the app" with a button to the Play listing. During a
running shift the screen waits until the shift has ended, so nothing the
driver needs is hidden and no update stops positions mid-trip. A failed read
(offline, an error, no row, no table) never blocks and the start does not
wait for it. A phone that stays in one bus does not use the project and is
not checked.

After a new build is live on Play for everyone, `latest_build` in the same
row (server#151) is raised by hand as a release step (the upload script does
not do it). Below it, but not below `min_build`, the screen before
a shift shows a calm line: a new version is available and can be updated when
convenient, with an "Update" link to the Play listing. Never during a shift
(the same rule as above), no pop-up, and a failed read shows nothing. A
server without the column yet counts as 0 (no notice). The link goes to
Play on every platform, so `latest_build` for `crew` on `ios` stays 0 until
an iPhone build has its own store page.

## Release (Android)

The app is "Buspilot Crew" (`org.buspilot.vehicle`) in Google Play. Google
keeps the app signing key (Play App Signing); we sign uploads with an **upload
key**.

**Upload key.** A PKCS12 keystore (alias `upload`, one password for store and
key, valid about 28 years). It lives outside the repository:

- the maintainer's password manager: the password, the keystore file as an
  attachment and its certificate SHA-256;
- a file on the maintainer's machine.

Certificate SHA-256 (public): `92:BD:D9:E1:54:59:32:90:A2:97:2F:CA:4A:19:83:39:F5:57:B0:94:C6:D7:22:A4:A4:9B:33:19:8E:FB:BC:A4`

Google's **app signing key**, which signs what drivers install from Play, has
SHA-256 `01:43:85:3E:45:0B:E0:AB:86:28:20:6A:70:0A:42:6C:49:B9:66:15:62:BB:7D:11:8C:0D:DF:FB:5D:0C:64:91`
(Play Console, "App integrity" → "App signing"; also returned by the Play
API's `generatedApks`). Nothing needs it yet; Firebase features such as App
Check, or App Links, would.

The keystore and its password never go into the repository, chat or web forms.
If the upload key is lost or leaked, the Play Console account owner asks Google
for an upload key reset (Play Console, "App integrity").

**Signing config.** `android/app/build.gradle.kts` reads, environment first:

| Environment variable | `android/key.properties` | Meaning |
|---|---|---|
| `BUSPILOT_UPLOAD_STORE_FILE` | `storeFile` | path to the keystore (absolute, `~/…`, or relative to `android/`) |
| `BUSPILOT_UPLOAD_STORE_PASSWORD` | `storePassword` | keystore password |
| `BUSPILOT_UPLOAD_KEY_ALIAS` | `keyAlias` | default `upload` |
| `BUSPILOT_UPLOAD_KEY_PASSWORD` | `keyPassword` | default: the store password |

`android/key.properties` is git-ignored. Put only the path in it and leave the
password in the password manager:

```properties
storeFile=/path/to/buspilot-crew-upload.jks
keyAlias=upload
```

Without a keystore and password, release builds are signed with the debug key
(with a Gradle warning), so contributors can build; Play rejects such bundles.
A release build with only one of path and password, or a path to a missing
file, fails. Debug builds ignore all of this.

**Version.** `version: x.y.z+N` in `pubspec.yaml`: `x.y.z` is the `versionName`
crews see, `N` the `versionCode`. Every upload to Play, to any track, needs a
higher `N` than all earlier uploads. Bump the version in a pull request and
build from `main` after it is merged, so each uploaded bundle matches a commit.

**Build** (needs the 1Password CLI signed in, the [build
config](#build-config): `config/service.json` always, `config/review.json` for
Play, and the password reference below):

```bash
tool/build_android_release.sh
```

**Password reference.** The repository doesn't say where the password is
kept. Point the script at the password manager entry with a 1Password secret
reference, for example once in your shell profile:

```bash
export BUSPILOT_CREW_UPLOAD_PASSWORD_REF='op://<vault>/<item>/<field>'
```

This is a pointer, not the password. Without it, or with something that is
not an `op://` reference, the script stops before building. If the 1Password
CLI is signed in to more than one account, also set `OP_ACCOUNT` to the one
that holds the entry; the script leaves that choice to `op`. The script sets
`BUSPILOT_UPLOAD_STORE_PASSWORD` itself from the reference (a value already
set is replaced); the table above is for builds without the script.
`tool/build_android_release.sh --check` runs all checks and stops before
building, without reading the password.

The script runs `flutter build appbundle --release` under `op run`, which
passes the password from 1Password to Gradle only, and fails (renaming the
bundle) unless it is signed with the upload key. The bundle to upload is
`dist/buspilot-crew-<version>.aab` (git-ignored); the script opens it in
Finder on macOS.

**Play Console declarations.** Unlike the rider app, the crew app asks for
permissions that Play reviews: location in the background
(`ACCESS_BACKGROUND_LOCATION`, with the declaration form and a short video of
the drive flow), a foreground service of type location
(`FOREGROUND_SERVICE_LOCATION`), the battery optimisation exemption
(`REQUEST_IGNORE_BATTERY_OPTIMIZATIONS`), physical activity
(`ACTIVITY_RECOGNITION`) and start after reboot (`RECEIVE_BOOT_COMPLETED`).
The camera (`CAMERA`) reads QR codes and takes the photos in checklists; the
microphone and the shared storage, which the camera plugin asks for, are taken
out in the manifest.
The maintainer answers these in Play Console ("App content"). There are two
forms about the location:

- **Location permissions** asks for the one feature that uses the location in
  the background most: sharing the bus location during a drive, also with the
  screen off, so riders see when the bus comes.
- **Foreground service permissions** asks for every task that uses the location
  in a foreground service, each with its own video (unlisted on YouTube, the
  links are in the form):

  | Task in the form | In Crew | The video shows |
  |---|---|---|
  | User-initiated location sharing | sharing the bus location: during a shift, or while sharing is on on a phone that stays in one bus | a drive from start to end |
  | Background location updates: Other | test drives: recording a drive, or driving it as a test, without a shift. That position is not sent to Buspilot | start, notification, screen off, end |
  | Navigation | the next turn on the car's screen (Android Auto); the service of the shared location, or of the test drive, keeps the position coming | phone and car side by side: notification, screen off, end |

  Scanning for tags runs in a second service of type location, only while the
  bus location is shared (see "What runs in the background"). The form has no
  task of its own for it.

  "Navigation" is not in the form yet: it goes in after the review that runs
  since 1 January 2027 (vehicle-app#276).

A new use of the location in the background needs a new answer here and in
this table. Videos show demo data and simulated GPS only: no real names,
addresses or riders. Sending a changed form to Google cancels a
review that is running, as a new release does (see "Upload").

The home-screen name is "Buspilot Crew" (`android:label`), so it is not
confused with the rider app "Buspilot" on the same phone.

**Upload.** `tool/play_upload.sh` sends the bundle from `dist/` to internal
testing (or closed testing, see below) through the Google Play Developer API.
By default it saves a draft release that testers don't get yet. Publish it
with `tool/play_upload.sh --publish-draft` (or in Play Console, Testing →
Internal testing); uploading the bundle again cannot, because its version code
is then used. Publishing replaces the release testers have now. With
`--publish` the upload goes to testers, after Google's review where the track
needs one (closed testing does). While
Google reviews earlier changes, the script saves nothing and says so: any new
change, even a draft, would cancel that review. `--replace-review`, together
with `--publish` or `--publish-draft`, cancels it on purpose. `--notes-ja` is
required, `--notes-en` optional (at most 500 characters each). `--track alpha` sends the
bundle to the default closed testing track instead (Testing → Closed
testing); give it to `--publish-draft` as well. A bundle path can be given as
the last argument; by default the script takes the one in `dist/` for the version in
`pubspec.yaml`:

```bash
tool/build_android_release.sh
tool/play_upload.sh --notes-ja "運転前の確認を見やすくしました。" --notes-en "The checks before a drive are easier to read."
# later, once the draft is checked:
tool/play_upload.sh --publish-draft
# the same for the closed test:
tool/play_upload.sh --track alpha --notes-ja "…" --publish
```

There is no key file. The script gets a short-lived token of the service
account `play-upload@buspilot-84a51.iam.gserviceaccount.com` through the
maintainer's own gcloud sign-in (impersonation), in a gcloud configuration
named `buspilot` so the default one is not touched:

- needs `gcloud`, `curl`, `jq` and `keytool` on PATH;
- once: `gcloud config configurations create buspilot --no-activate`, then
  `CLOUDSDK_ACTIVE_CONFIG_NAME=buspilot gcloud auth login`;
- in Google Cloud project `buspilot-84a51` the Google Play Android Developer
  API and the IAM Service Account Credentials API are enabled;
- the maintainer's Google account has "Service Account Token Creator" on
  that service account (and nothing else needs it); in Play Console the
  service account has, on each Buspilot app and nothing else, "View app
  information", "Edit and delete draft apps" and "Release apps to testing
  tracks". Without the last two, the final step (`edits:commit`) fails with
  HTTP 403 "The caller does not have permission".
- `BUSPILOT_PLAY_SERVICE_ACCOUNT` overrides the service account (default
  above).

The script checks the upload-key signature again, so the other app's bundle
cannot be sent to this app. Agents run it only when the maintainer asks for
that upload. The first upload of a new app has to be made by hand in Play
Console; both apps are past that.

### Build config

Two git-ignored files, passed with `--dart-define-from-file` by
`tool/build_android_release.sh`. Both hold no secrets.

- `config/service.json` (required for a Play build; copy
  `config/service.example.json`): `BUSPILOT_SERVICE`, a JSON text with
  `supabaseUrl`, `supabaseKey` (publishable) and `positionsUrl` (the engine's
  position URL) of the Buspilot service crews sign in to with their email
  ([First start](#first-start-sign-in-first)). For the hosted service these
  are the same values as in every setup code from Office. The script checks
  it with the app's own parser (`tool/check_service.dart`) and stops without
  it.

  The same file holds `TURNSTILE_SITE_KEY`, the Cloudflare Turnstile site key
  (public) of the service's sign-in captcha (vehicle-app#92, server#10). With
  it, the email code request and the review sign-in first get a token in an
  invisible web view (appearance "interaction-only": a box to tick appears
  only when Cloudflare asks for one) and send it; a refused token is replaced
  once. Empty: no captcha. Supabase ignores the token while captcha is off for
  the project, so builds with the key must be on Play before captcha is
  turned on. Without a key, a project that wants a token makes the app say
  that sign-in is not set up. The captcha page loads as `https://buspilot.org/`
  (like the rider app), which must be one of the widget's hostnames. To try it
  locally, use Cloudflare's test keys: `1x00000000000000000000AA` (always
  passes) or `3x00000000000000000000FF` (always asks for a tick).
- `config/review.json`: the app review setup, below.

Push for notices from the office needs a third file, read by Gradle and kept
in the repository as in the rider app: `android/app/google-services.json`, the
Firebase config of the Android app `org.buspilot.vehicle` (public identifiers,
no secrets). Forks replace it with their own or delete it: without it the app
builds and runs without push, and the release script says so.

The file is not the unchanged download. The Firebase project also holds the
rider app, and the download lists the rider app's API key first, under Crew
too. The build takes the first key of the client `org.buspilot.vehicle`, and
that one is limited to the rider app, so Firebase refuses Crew and push stays
off without an error on the screen. After a new
download, keep only the client `org.buspilot.vehicle` and the key that is not
the rider app's (the one in `android/app/google-services.json` of
buspilot-org/rider-app). Crew's key is limited to `org.buspilot.vehicle` and
its signing certificates (SHA-1: debug, upload key, Play app signing); a build
signed with another key gets no push.

### Sign-in for app review

Play's "App access" needs a way for reviewers to sign in, and they cannot
receive the email code (server#64). The Play build, and an iPhone build for Apple, carry the demo operator's
setup, and the demo project has one review account that may sign in with a
password; the server refuses passwords for every other account
(buspilot-org/server, `20261208100000_app_review_sign_in.sql`).

- **Build config.** `config/review.json` (git-ignored; copy
  `config/review.example.json`) sets `REVIEW_SETUP` to the demo operator's
  setup QR code text (Office → the demo operator's phone setup code, or the
  same JSON by hand). It holds no secrets. `tool/build_android_release.sh`
  checks it with the app's own parser (`tool/check_review_setup.dart`, which
  prints the operator) and passes it; without the file it warns. Without it
  the app shows no review entry, so other builds (self-hosted, debug) have
  none.
- **In the app** (vehicle-app#81). At the very bottom of the first screen,
  below the one-bus phone, a small link "For app store reviewers only (not
  for drivers)" (アプリストアの審査担当者用（運転手の方は使いません）). It
  opens the password form for the demo project; once signed in, the phone is
  set up for the demo operator and the check-in screen follows, in one go.
  The Play build is the review build, so every driver can see the link: it is
  quiet, last, and says whom it is for; the server lets only the review
  account sign in with a password.
  The setup screen's menu (⋮) with the same entry is gone. On a phone set up
  for the demo operator, the sign-in screen's menu (⋮) still offers the same
  entry (after signing out, for example). It is never shown for an
  operator's own setup.
- **Android Auto: steps for the reviewer** (vehicle-app#257). For Play Console, next to the account:
  1. Connect the phone to the car or the Desktop Head Unit, parked. Nobody has to be signed in, and no shift
     may be on.
  2. Open Buspilot Crew on the car's screen. It says "No shift yet".
  3. Tap **Demo drive**. If the button is hidden, tap the map once. "Not available while driving" means that the
     car or the phone is moving.
  4. The bus moves at once along a sample route in Kobe: turns, stops, distance and planned times. It takes
     about 13 minutes; **End demo** stops it.
  5. Ask for another place during the drive ("Navigate to Kobe Station"): Crew says that it only guides along
     the trip and offers Google Maps on the phone.
  6. With the review sign-in the demo works the same way, as long as no shift is started.
- **The account and its password** are set on the server side (server
  README, "Sign-in for app review"). The password is only in the team
  password manager and Play Console.

## iPhone trial

Not released (vehicle-app#297). The question is whether a shift can be tracked reliably on a driver's own
iPhone. Crew also runs on an iPad, normally over the whole screen; iPadOS can also show it in a smaller window.
An iPad model without mobile data (Wi-Fi only) has no GPS, so it cannot track a bus reliably. It is fine for an
assistant, whose device sends no position. A model with mobile data has GPS also without a SIM.

What differs from Android (`onIphone`, `lib/src/device/iphone.dart`):

- Only the Traccar SDK runs, no background service of our own: no tags, no device health events. iOS keeps
  the whole app running while it receives positions, so the app itself checks whether the shift is still
  open (`TrackingController`).
- GPS does not pause while the bus is parked. In a pause the SDK stops all positions, and iOS suspends the
  app. This costs battery: charge the phone.
- "While using the app", with "Precise" on, is enough to start a shift with Crew open. "Always" is
  recommended, so that iOS can start the app again. Without location, or without "Precise", the shift screen
  says that the position is not shared, and the SDK is stopped (checked every 15 s). It starts again once the
  location is back and Crew is in front.
- After the app was ended in the simulator, nothing was sent until Crew was opened again. A real iPhone
  with "always" has to show whether iOS starts it by itself, and whether the app then also checks that the
  shift is still open: the SDK alone would go on sending after the end.
- To try with "while using the app": a new address for the positions while the screen is off (a shift
  started without signal) restarts the SDK's tracker, and iOS may refuse that in the background.
- No push, kiosk mode, test drives or car screen.
- An iPad keeps the size of an app's window. One that had Crew up to build 33 (made for the iPhone only) opens
  it in the old narrow window, also after installing it again. Tap the three dots at the window's top left, then
  the green one: after that Crew opens over the whole screen.

What the app sends is listed in `ios/Runner/PrivacyInfo.xcprivacy`. Keep it in step with the privacy answers in
App Store Connect. A build for Apple's review needs `config/review.json`, as for Play
([Sign-in for app review](#sign-in-for-app-review)); the script says when it is missing.

`SCREENSHOTS_SIZE=834x1210 SCREENSHOTS_DIR=<folder> flutter test test/screenshots` renders the screens at an
iPad's size. The scenes 80 to 82 fail there: the stop list has its own column, so there is no page to turn to.

Try it in the simulator with `flutter run` and `xcrun simctl location`. For TestFlight (Xcode signed in to
the team, screen unlocked, a new build number in `pubspec.yaml` each time):

```bash
tool/build_ios_release.sh            # builds, signs and checks dist/ios/*.ipa
tool/build_ios_release.sh --upload   # sends that same build to App Store Connect
```

## Contributing

Every pull request gets at least one thorough self-review before merge. The organisation has no automatic review bot.

### File size

Keep Dart files in `lib/` to about 500 lines where it helps (generated files and `lib/src/l10n/` aside). It is a guide, not a limit. Large files tend to keep growing, because every feature adds to the file that is already there. CI compares each pull request with its base branch (`tool/check_file_sizes.dart`, #117) and adds a warning, never a failure, when:

- a file over 500 lines grows;
- a file crosses 500 lines, or a new file is over 500.

A moved file is compared with its old path. Files over 500 lines that shrink or stay the same get no note.

Run it locally with `dart run tool/check_file_sizes.dart origin/main` (new files count once they are added with `git add`). To split a file, move a widget, a dialog or one concern (for example the API calls of one feature) into its own file next to it.

## License

[GNU Affero General Public License v3.0](LICENSE)

The brand colour tokens in `lib/src/ui/brand/` come from the `buspilot-org/brand` repository and are covered by this licence too. "Buspilot", バスパイロット and the Arrival logo are used as trademarks of the Buspilot service; this licence grants no right to use them. The name, logo, launcher icons (under `android/app/src/main/res/mipmap-*`), the launch picture on an iPhone (`ios/Runner/Assets.xcassets/LaunchImage.imageset`), the notification icon (`android/app/src/main/res/drawable*/ic_tracker_notification.png`) and the symbol in `assets/brand/` are all rights reserved; forks must replace them with their own. The launcher icons are the Buspilot Crew icon: the rider app's Arrival icon on the asagi tile, with the yellow Crew badge across the bottom, so it can be told apart from the rider app; rebuild them from the brand repository's `icons/android/crew/` with `python3 tool/launcher_icons.py <path to brand>` (needs `rsvg-convert`). The M PLUS Rounded 1c font in `assets/fonts/` is licensed under the [SIL Open Font License 1.1](assets/fonts/OFL.txt). It is a subset of the brand repository's font (Latin including Vietnamese and other names from abroad, punctuation and common symbols, kana, every kanji and radical the font has with its variation sequences, made with fontTools `pyftsubset`): the kanji are there for texts from Office, such as names, checklist questions and stop names (vehicle-app#48, vehicle-app#23). It leaves out mainly IPA, polytonic Greek, extended Cyrillic and maths letters; the full font would make the APK about 0.26 MB larger. A character the font does not have at all (鷗, ㈱) is drawn by the phone's own Japanese font. After changing the Japanese texts, rebuild it with `uv run --with fonttools python tool/subset_fonts.py <path to brand/fonts>`. Japanese line breaks use the BudouX model (Apache License 2.0) of the `budoux_dart` package. The licences are shown from the info button in the app bar.
