// Renders every crew screen to PNG files for reviews (before/after tables in
// pull requests), with the bundled brand font, in Japanese and English.
//
// Skipped unless SCREENSHOTS_DIR is set:
//
//     SCREENSHOTS_DIR=docs/screenshots/after flutter test test/screenshots
//
// With SCREENSHOTS_THEME=dark every scene is rendered in the dark theme.
//
// The camera screen (QR scan) needs a real phone and is not rendered here.
// The scenes tap by text or type at this one size (393 × 873 dp, text scale
// 1); other sizes need scrolling first. Icons need FLUTTER_ROOT (set by
// `flutter test`), else they render as boxes. The bundled font has every
// kanji of M PLUS Rounded 1c (vehicle-app#48, #23); a kanji it lacks (鷗)
// renders blank here (tests have no system font) and in the phone's own
// font on a phone.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:buspilot_vehicle/src/check/practice_check_page.dart';
import 'package:buspilot_vehicle/src/check/system_check.dart';
import 'package:buspilot_vehicle/src/check/system_check_screen.dart';
import 'package:buspilot_vehicle/src/config/settings_screen.dart';
import 'package:buspilot_vehicle/src/config/tracking_config.dart';
import 'package:buspilot_vehicle/src/device/device_status_screen.dart';
import 'package:buspilot_vehicle/src/device/one_bus_screen.dart';
import 'package:buspilot_vehicle/src/device/sending_info.dart';
import 'package:buspilot_vehicle/src/messages/crew_messages.dart';
import 'package:buspilot_vehicle/src/messages/my_shifts.dart';
import 'package:buspilot_vehicle/src/messages/push_service.dart' show CrewPush;
import 'package:buspilot_vehicle/src/onboarding/onboarding.dart';
import 'package:buspilot_vehicle/src/recording/recording_api.dart';
import 'package:buspilot_vehicle/src/road/on_road_screen.dart';
import 'package:buspilot_vehicle/src/road/road_controller.dart';
import 'package:buspilot_vehicle/src/road/road_trip.dart';
import 'package:buspilot_vehicle/src/setup/fixed_phone_payload.dart';
import 'package:buspilot_vehicle/src/setup/fixed_phone_screen.dart';
import 'package:buspilot_vehicle/src/setup/setup_payload.dart';
import 'package:buspilot_vehicle/src/setup/account_sign_in_screen.dart';
import 'package:buspilot_vehicle/src/setup/setup_screen.dart';
import 'package:buspilot_vehicle/src/setup/setup_store.dart';
import 'package:buspilot_vehicle/src/shift/checklist_photos.dart';
import 'package:buspilot_vehicle/src/shift/checklist_screen.dart';
import 'package:buspilot_vehicle/src/shift/shift_api.dart';
import 'package:buspilot_vehicle/src/shift/shift_controller.dart';
import 'package:buspilot_vehicle/src/shift/shift_home.dart';
import 'package:buspilot_vehicle/src/shift/shift_models.dart';
import 'package:buspilot_vehicle/src/tracking/permission_screen.dart';
import 'package:buspilot_vehicle/src/tracking/tracking_permissions.dart';
import 'package:buspilot_vehicle/src/ui/splash.dart';
import 'package:buspilot_vehicle/src/ui/theme_choice.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../check/system_check_test.dart' show FakeCheckApi, FakePhone, engine;
import '../helpers/ja_text.dart';
import '../helpers/localized_app.dart';
import '../helpers/message_fakes.dart';
import '../helpers/recording_fakes.dart';
import '../helpers/road_fakes.dart';
import '../helpers/sketch_map.dart';
import '../helpers/shift_fakes.dart';

final _outDir = Platform.environment['SCREENSHOTS_DIR'];

/// SCREENSHOTS_THEME=dark renders every scene in the dark theme.
final _themeMode = Platform.environment['SCREENSHOTS_THEME'] == 'dark' ? ThemeMode.dark : ThemeMode.light;
const _boundary = Key('screenshot');

/// A phone of 393 × 873 dp (Pixel 7 class), saved at 1.5× to keep the files small.
/// SCREENSHOTS_SIZE=834x1210 renders the scenes at another size, such as an iPad's (vehicle-app#297).
final _size = _sizeFrom(Platform.environment['SCREENSHOTS_SIZE']) ?? const Size(393, 873);

Size? _sizeFrom(String? text) {
  final sides = text?.split('x').map(double.parse).toList();
  return sides == null ? null : Size(sides[0], sides[1]);
}

const _pixelRatio = 1.5;

Future<void> _loadFonts() async {
  final brand = FontLoader('M PLUS Rounded 1c');
  for (final w in ['Medium', 'Bold', 'ExtraBold']) {
    brand.addFont(Future.value(ByteData.sublistView(File('assets/fonts/MPLUSRounded1c-$w.ttf').readAsBytesSync())));
  }
  await brand.load();
  final root = Platform.environment['FLUTTER_ROOT'];
  if (root != null) {
    final icons = File('$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
    if (icons.existsSync()) {
      await (FontLoader('MaterialIcons')..addFont(Future.value(ByteData.sublistView(icons.readAsBytesSync())))).load();
    }
  }
}

class _MissingPermissions extends TrackingPermissions {
  const _MissingPermissions({this.locationAlways = PermissionStatus.denied});

  final PermissionStatus locationAlways;

  @override
  Future<PermissionState> check() async => PermissionState(
    notifications: PermissionStatus.granted,
    location: PermissionStatus.granted,
    locationAlways: locationAlways,
    activityRecognition: PermissionStatus.denied,
    locationServiceOn: true,
    batteryOptimizationOff: false,
    bluetooth: PermissionStatus.granted,
  );
}

class _FixedSending extends ChangeNotifier implements SendingSource {
  _FixedSending(this.info);

  @override
  final SendingInfo info;

  @override
  Future<void> refresh() async {}
}

void main() {
  setUpAll(_loadFonts);

  for (final lang in ['ja', 'en']) {
    final ja = lang == 'ja';
    final locale = Locale(lang);
    final bus1 = Vehicle(id: 'v1', name: ja ? '1号車' : 'Bus 1');
    final bus2 = Vehicle(id: 'v2', name: ja ? '2号車' : 'Bus 2');
    final tracker = Vehicle(id: 'v3', name: ja ? '3号車' : 'Bus 3', signInRequired: false);
    final setup = SetupPayload(
      supabaseUrl: testSetup.supabaseUrl,
      supabaseKey: testSetup.supabaseKey,
      traccarUrl: testSetup.traccarUrl,
      operatorId: operatorId,
      operatorName: ja ? 'みなと交通' : 'Minato Transit',
    );
    final driverName = ja ? '田中' : 'Tanaka';
    Shift shift({String? device, DateTime? endedAt, EndedHow? how}) =>
        testShift(name: bus2.name, device: device, endedAt: endedAt, how: how);
    Checklist alcohol({ChecklistMoment moment = ChecklistMoment.shiftStart}) => Checklist(
      id: moment == ChecklistMoment.shiftStart ? 'c1' : 'c2',
      name: moment == ChecklistMoment.shiftStart
          ? const {'ja': 'アルコールチェック', 'en': 'Alcohol check'}
          : const {'ja': '終業時のアルコールチェック', 'en': 'End-of-day alcohol check'},
      moment: moment,
      items: const [
        ChecklistItem(
          id: 'i1',
          label: {'ja': '酒気帯びの有無', 'en': 'Alcohol detected'},
          help: {'ja': '検知器で測ってから答えてください。', 'en': 'Answer after using the detector.'},
          kind: ItemKind.yesNo,
          expected: false,
          blocksStart: true,
        ),
        ChecklistItem(id: 'i2', label: {'ja': '測定値 (mg/L)', 'en': 'Reading (mg/L)'}, kind: ItemKind.number),
        ChecklistItem(
          id: 'i3',
          label: {'ja': '体調', 'en': 'How do you feel?'},
          kind: ItemKind.choice,
          options: [
            ChoiceOption('good', {'ja': '良い', 'en': 'Good'}),
            ChoiceOption('ok', {'ja': 'ふつう', 'en': 'OK'}),
            ChoiceOption('bad', {'ja': '良くない', 'en': 'Not good'}),
          ],
        ),
        ChecklistItem(id: 'i4', label: {'ja': 'メモ', 'en': 'Note'}, kind: ItemKind.text, required: false),
      ],
    );

    group(lang, () {
      late FakeShiftApi api;
      late FakeTracking tracking;
      late ShiftController controller;
      String? scanned;

      setUp(() {
        SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
        api = FakeShiftApi()
          ..vehicleList = [bus1, bus2, tracker]
          ..displayName = ja ? '佐藤' : 'Sato';
        tracking = FakeTracking();
        scanned = null;
      });

      Future<void> pump(WidgetTester tester, Widget home) async {
        tester.view.physicalSize = _size * 3;
        tester.view.devicePixelRatio = 3;
        addTearDown(tester.view.reset);
        final theme = ThemeController();
        await tester.runAsync(() => theme.set(_themeMode));
        await tester.pumpWidget(RepaintBoundary(key: _boundary, child: localizedApp(home, locale: locale, branded: true, theme: theme)));
        await tester.pumpAndSettle();
      }

      /// [fullMenu]: every ⋮ menu entry of the app (settings, device
      /// status, shared phone, set up again), as in the app.
      Future<void> pumpHome(WidgetTester tester, {TrackingPermissions permissions = const GrantedPermissions(), bool fullMenu = false, CrewMessages? messages}) async {
        controller = ShiftController(api: api, store: SetupStore(), setup: setup, tracking: tracking, messages: messages, clock: () => DateTime(2026, 11, 30, 7));
        addTearDown(controller.dispose);
        await pump(
          tester,
          ShiftHome(
            controller: controller,
            permissions: permissions,
            scan: (_) async => scanned,
            onSettings: fullMenu ? () {} : null,
            onDeviceStatus: fullMenu ? () {} : null,
            onSetUpAgain: fullMenu ? () {} : null,
            onPhoneKind: fullMenu ? (_) async {} : null,
          ),
        );
      }

      Future<void> shot(WidgetTester tester, String name, {bool settle = true}) async {
        if (settle) await tester.pumpAndSettle();
        final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(_boundary));
        final bytes = await tester.runAsync(() async {
          final image = await boundary.toImage(pixelRatio: _pixelRatio);
          final data = await image.toByteData(format: ui.ImageByteFormat.png);
          image.dispose();
          return data!.buffer.asUint8List();
        });
        final file = File('$_outDir/$lang/$name.png');
        file.parent.createSync(recursive: true);
        file.writeAsBytesSync(bytes!);
      }

      Future<void> startOn(WidgetTester tester, Vehicle v) async {
        await tester.tap(findText(v.name).first);
        await tester.pumpAndSettle();
      }

      final skip = _outDir == null;

      // The splash's lockup (the loading screen has the same): the symbol
      // loops, so no pumpAndSettle while it moves.
      testWidgets('00 splash', skip: skip, (tester) async {
        tester.view.physicalSize = _size * 3;
        tester.view.devicePixelRatio = 3;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(RepaintBoundary(key: _boundary, child: localizedApp(const LoadingSymbol(), locale: locale, branded: true)));
        // The wordmark is an image: decode it before the frames are taken.
        await tester.runAsync(() => precacheImage(const AssetImage(splashWordmarkAsset), tester.element(find.byType(LoadingSymbol))));
        await tester.pump();
        // Frame by frame, as on a phone: the loop's controllers only move
        // with frames.
        Future<void> frames(int ms) async {
          for (var t = 0; t < ms; t += 16) {
            await tester.pump(const Duration(milliseconds: 16));
          }
        }

        // It starts complete: held 0.5 s, cleared over 0.32 s, drawn over 0.38 s.
        await frames(660);
        await shot(tester, '00-splash-clearing', settle: false);
        await frames(380);
        await shot(tester, '00-splash-drawing', settle: false);
        await frames(400);
        await shot(tester, '00-splash', settle: false);
      });

      testWidgets('00 splash, reduce motion', skip: skip, (tester) async {
        tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(reduceMotion: true);
        addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
        tester.view.physicalSize = _size * 3;
        tester.view.devicePixelRatio = 3;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(RepaintBoundary(key: _boundary, child: localizedApp(const LoadingSymbol(), locale: locale, branded: true)));
        // The wordmark is an image: decode it before the frames are taken.
        await tester.runAsync(() => precacheImage(const AssetImage(splashWordmarkAsset), tester.element(find.byType(LoadingSymbol))));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 1100));
        await shot(tester, '00-splash-reduce-motion');
      });

      testWidgets('01 setup', skip: skip, (tester) async {
        // As in the Play build: a service (sign in first) and the app review entry.
        await pump(
          tester,
          SetupScreen(
            service: null,
            allowHttp: false,
            onSetUp: (_) async {},
            onFixed: (_) async {},
            onDedicated: () async {},
            onSignIn: () async {},
            onReviewSignIn: () async {},
            scan: (_) async => scanned,
          ),
        );
        await shot(tester, '01-setup');
        // The bottom: the one-bus phone and the quiet app review link.
        await tester.scrollUntilVisible(find.byKey(const Key('setup-app-review')), 200);
        await tester.pumpAndSettle();
        await shot(tester, '01-setup-bottom');
        await tester.scrollUntilVisible(find.byIcon(Icons.qr_code_scanner), -200);
        await tester.pumpAndSettle();
        scanned = '{"t":"buspilot-setup","v":1,"supabaseUrl":"https://example.supabase.co","supabaseKey":"sb_publishable_x",'
            '"traccarUrl":"https://engine.example.org/v1/positions","operatorId":"$operatorId","operatorName":"${setup.operatorName}"}';
        await tester.tap(find.byIcon(Icons.qr_code_scanner));
        await shot(tester, '02-setup-confirm');
      });

      testWidgets('01 sign in first: choose, none', skip: skip, (tester) async {
        api.operators = [
          StaffOperator(id: operatorId, names: {'ja': setup.operatorName!, 'en': setup.operatorName!}, role: StaffRole.driver),
          const StaffOperator(id: '22222222-2222-4222-8222-222222222222', names: {'ja': 'みなと学園', 'en': 'Minato School'}, role: StaffRole.editor),
        ];
        await pump(tester, AccountSignInScreen(api: api));
        await shot(tester, '01-sign-in-first-choose');
        api.operators = const [];
        await pump(tester, AccountSignInScreen(key: UniqueKey(), api: api));
        await shot(tester, '01-sign-in-first-none');
      });

      testWidgets('03 manual setup', skip: skip, (tester) async {
        await pump(tester, ManualSetupScreen(service: null, allowHttp: false, onSetUp: (_) async {}));
        await shot(tester, '03-setup-manual');
      });

      testWidgets('04 sign-in', skip: skip, (tester) async {
        api.user = null;
        await pumpHome(tester);
        await shot(tester, '04-sign-in');
        await tester.enterText(find.byType(TextField), 'driver@example.org');
        await tester.pump();
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pumpAndSettle();
        await shot(tester, '05-sign-in-code');
      });

      // Recording a route's line (vehicle-app#228).
      testWidgets('50 record a route', skip: skip, (tester) async {
        final road = FakeRoadApi(riders: 'not_visible');
        final recordings = FakeRecordingApi();
        var now = DateTime(2026, 11, 30, 7, 40);
        controller = ShiftController(
          api: api, store: SetupStore(), setup: setup, tracking: tracking, clock: () => now, recordings: recordings,
        );
        addTearDown(controller.dispose);
        await pump(tester, ShiftHome(controller: controller, permissions: const GrantedPermissions(), roadApi: road));
        await startOn(tester, bus2);
        Future<void> tap(String key) async {
          await tester.ensureVisible(find.byKey(Key(key)));
          await tester.tap(find.byKey(Key(key)));
          await tester.pumpAndSettle();
        }

        Future<void> next(RoadTrip? trip, [String status = 'running']) async {
          road
            ..tripNow = trip
            ..tripStatus = status;
          now = now.add(const Duration(seconds: 15));
          await tester.pump(const Duration(seconds: 15));
          await tester.pumpAndSettle();
        }

        await shot(tester, '50-record-row');
        await tap('record-route');
        await tap('bus-stands');
        await shot(tester, '51-record-list');
        await tap('record-p1');
        await shot(tester, '52-record-how');
        road
          ..tripNow = recordingTrip(status: 'planned', reached: 0)
          ..tripStatus = 'due';
        await tap('record-start');
        await shot(tester, '53-record-on');
        await next(recordingTrip(reached: 2));
        await shot(tester, '54-record-road');
        await next(recordingTrip(reached: 5, standing: true));
        await shot(tester, '55-record-last-stop');
        await tap('road-finish-recording');
        await shot(tester, '56-record-finish');
        recordings.set(roadTripId, RecordingStatus.review);
        road.tripNow = null;
        await tap('end-trip-confirm');
        await tester.pump(const Duration(seconds: 5));
        await shot(tester, '57-record-thanks');
      });

      testWidgets('58 a recording planned in Office', skip: skip, (tester) async {
        final recordings = FakeRecordingApi()..set(roadTripId, RecordingStatus.recording);
        controller = ShiftController(
          api: api, store: SetupStore(), setup: setup, tracking: tracking, clock: () => DateTime(2026, 11, 30, 7, 40), recordings: recordings,
        );
        addTearDown(controller.dispose);
        final road = FakeRoadApi(tripNow: recordingTrip(status: 'planned', reached: 0), tripStatus: 'due', riders: 'not_visible');
        await pump(tester, ShiftHome(controller: controller, permissions: const GrantedPermissions(), roadApi: road));
        await startOn(tester, bus2);
        await shot(tester, '58-record-planned');
      });

      testWidgets('06 not staff', skip: skip, (tester) async {
        api.role = null;
        await pumpHome(tester);
        await shot(tester, '06-not-staff');
      });

      testWidgets('07 check-in', skip: skip, (tester) async {
        api.plans = [
          PlannedShift(
            id: 'p1',
            startsAt: DateTime(2026, 11, 30, 7, 40),
            endsAt: DateTime(2026, 11, 30, 12),
            vehicle: bus2,
            note: ja ? '朝の便 A コース' : 'Morning route A',
          ),
        ];
        // Bus 3 (own tracker) was driven last time: both hints in one row.
        await SetupStore().setLastVehicleId(tracker.id);
        await pumpHome(tester);
        await shot(tester, '07-check-in');
      });

      // The ⋮ menu (vehicle-app#86, #80): grouped, an icon for each entry.
      testWidgets('79 menu', skip: skip, (tester) async {
        await pumpHome(tester, fullMenu: true);
        // The app-bar symbol, decoded before the shot (when this scene runs alone).
        await tester.runAsync(() => precacheImage(const AssetImage('assets/brand/symbol.png'), tester.element(find.byType(Scaffold).first)));
        await tester.pump();
        await tester.tap(find.byIcon(Icons.more_vert));
        await shot(tester, '79-menu');
        await tester.tapAt(const Offset(20, 800));
        await tester.pumpAndSettle();
        await startOn(tester, bus2);
        await tester.tap(find.byIcon(Icons.more_vert));
        await shot(tester, '79-menu-shift');
      });

      // What changed in the person's plan, and which pushes they want (#219).
      testWidgets('92 my shifts', skip: skip, (tester) async {
        final plan = FakeMessagesApi(api)
          ..shiftList = [
            UpcomingShift(id: 's1', startsAt: DateTime(2026, 12, 1, 7, 40), endsAt: DateTime(2026, 12, 1, 12), vehicleName: bus2.name, note: ja ? '朝の便 A コース' : 'Morning route A'),
            UpcomingShift(
              id: 's2',
              startsAt: DateTime(2026, 12, 2, 8),
              endsAt: DateTime(2026, 12, 2, 12),
              vehicleName: bus1.name,
              change: PlanChange(id: 'c2', kind: PlanChangeKind.changed, startsAt: DateTime(2026, 12, 2, 7), endsAt: DateTime(2026, 12, 2, 12), vehicleName: bus2.name),
            ),
            UpcomingShift(
              id: 's3',
              startsAt: DateTime(2026, 12, 3, 13),
              endsAt: DateTime(2026, 12, 3, 18),
              vehicleName: bus1.name,
              change: PlanChange(id: 'c3', kind: PlanChangeKind.cancelled, startsAt: DateTime(2026, 12, 3, 13), endsAt: DateTime(2026, 12, 3, 18), vehicleName: bus1.name),
            ),
            UpcomingShift(id: 's4', startsAt: DateTime(2026, 12, 5, 7), endsAt: DateTime(2026, 12, 5, 11), change: const PlanChange(id: 'c4', kind: PlanChangeKind.added)),
          ];
        final messages = CrewMessages(api: plan, operatorId: operatorId, push: CrewPush(Future.value(FakePush())), clock: () => DateTime(2026, 11, 30, 7));
        await pumpHome(tester, messages: messages);
        await shot(tester, '92-check-in-plan-changed');
        await tester.tap(find.descendant(of: find.byKey(const Key('plan-changed')), matching: findText(ja ? '見る' : 'Show')));
        await shot(tester, '92-my-shifts');
        await tester.drag(find.byType(ListView).last, const Offset(0, -2000));
        await shot(tester, '92-my-shifts-switches');
      });

      testWidgets('08 check-in, one vehicle', skip: skip, (tester) async {
        api.vehicleList = [bus2];
        await pumpHome(tester);
        await shot(tester, '08-check-in-one-vehicle');
      });

      testWidgets('09 check-in offline', skip: skip, (tester) async {
        api.failNext = const ShiftApiException(ShiftApiError.network);
        await pumpHome(tester);
        await shot(tester, '09-check-in-offline');
      });

      testWidgets('10 permissions', skip: skip, (tester) async {
        await pump(tester, const PermissionScreen(permissions: _MissingPermissions()));
        await shot(tester, '10-permissions');
      });

      testWidgets('11 takeover', skip: skip, (tester) async {
        api.startAnswers = [
          (_) => ShiftConflict(
            deviceInShift: false,
            openShift: OpenShift(id: 's0', vehicleName: bus2.name, startedAt: DateTime(2026, 11, 30, 6, 55), driverName: driverName),
          ),
        ];
        await pumpHome(tester);
        await startOn(tester, bus2);
        await shot(tester, '11-takeover');
      });

      testWidgets('49 checklist photos', skip: skip, (tester) async {
        final picture = await tester.runAsync(() async {
          final p = img.Image(width: 1200, height: 1600);
          img.fill(p, color: img.ColorRgb8(170, 190, 200));
          img.fillRect(p, x1: 150, y1: 500, x2: 1050, y2: 1250, color: img.ColorRgb8(240, 240, 235));
          img.fillRect(p, x1: 230, y1: 600, x2: 970, y2: 860, color: img.ColorRgb8(60, 80, 95));
          img.fillCircle(p, x: 360, y: 1250, radius: 95, color: img.ColorRgb8(40, 40, 40));
          img.fillCircle(p, x: 840, y: 1250, radius: 95, color: img.ColorRgb8(40, 40, 40));
          return img.encodeJpg(p);
        });
        tester.view.physicalSize = _size * 3;
        tester.view.devicePixelRatio = 3;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          RepaintBoundary(
            key: _boundary,
            child: localizedApp(
              ChecklistScreen(
                api: api,
                checklist: const Checklist(
                  id: 'c9',
                  name: {'ja': '車両の点検', 'en': 'Vehicle check'},
                  moment: ChecklistMoment.shiftStart,
                  items: [
                    ChecklistItem(id: 'p1', label: {'ja': '車体のきず', 'en': 'Marks on the body'}, kind: ItemKind.photo),
                    ChecklistItem(id: 'p2', label: {'ja': 'タイヤ', 'en': 'Tyres'}, kind: ItemKind.photo),
                  ],
                ),
                vehicleId: 'v2',
                photos: ChecklistPhotos(api: api, runWaits: (_) async => false, onChanged: () {}),
                takePhoto: (_) async => picture,
              ),
              locale: locale,
              branded: true,
              themeMode: _themeMode,
            ),
          ),
        );
        await tester.pumpAndSettle();
        for (var i = 0; i < 2; i++) {
          await tester.tap(find.byKey(const Key('photo-take')).first);
          await tester.pumpAndSettle();
        }
        await tester.runAsync(() async {
          for (final e in find.byType(Image).evaluate()) {
            await precacheImage((e.widget as Image).image, e);
          }
        });
        await tester.ensureVisible(find.byKey(const Key('photo-none')));
        await tester.tap(find.byKey(const Key('photo-none')));
        await tester.pumpAndSettle();
        await shot(tester, '49-checklist-photos');
      });

      testWidgets('12 checklist', skip: skip, (tester) async {
        api.checklists = [alcohol()];
        api.startAnswers = [(_) => const ChecklistsRequired(['c1'])];
        await pumpHome(tester);
        await startOn(tester, bus2);
        await shot(tester, '12-checklist');
        await tester.tap(findText(ja ? 'はい' : 'Yes'));
        await shot(tester, '13-checklist-attention');
        api.onSubmit = (_, _) => const ChecklistResult(id: 'r1', passed: false, blockingFailed: true);
        await tester.tap(findText(ja ? 'ふつう' : 'OK'));
        await tester.pump();
        await tester.scrollUntilVisible(find.byType(FilledButton), 200, scrollable: find.byType(Scrollable).first);
        await tester.tap(find.byType(FilledButton));
        await shot(tester, '14-start-blocked');
      });

      testWidgets('15 shift', skip: skip, (tester) async {
        await pumpHome(tester);
        await startOn(tester, bus2);
        await shot(tester, '15-shift-driver');
        await tester.tap(find.byIcon(Icons.qr_code));
        await shot(tester, '16-join-code');
      });

      testWidgets('17 shift, tracking off', skip: skip, (tester) async {
        tracking.startOk = false;
        await pumpHome(tester);
        await startOn(tester, bus2);
        await shot(tester, '17-shift-tracking-problem');
      });

      testWidgets('22 shift on a vehicle with its own tracker', skip: skip, (tester) async {
        await pumpHome(tester);
        await startOn(tester, tracker);
        await shot(tester, '22-shift-own-tracker');
      });

      testWidgets('18 crew mode', skip: skip, (tester) async {
        scanned = const JoinCode(shiftId, joinCodeText).encode();
        api.shifts[shiftId] = shift(device: 'bpv-otherphone000000000000000000000000');
        await pumpHome(tester);
        await tester.tap(find.byIcon(Icons.people_outline));
        await tester.pumpAndSettle();
        await tester.tap(find.byIcon(Icons.qr_code_scanner));
        await shot(tester, '18-shift-assistant');
      });

      testWidgets('18 join by the bus', skip: skip, (tester) async {
        api.joinable = [
          JoinableShift(shiftId: 's1', vehicleName: bus1.name, driverName: ja ? '鈴木' : 'Suzuki'),
          JoinableShift(shiftId: shiftId, vehicleName: bus2.name, driverName: driverName),
        ];
        await pumpHome(tester);
        await tester.tap(find.byIcon(Icons.people_outline));
        await shot(tester, '18-join-list');
        await tester.tap(find.byKey(const Key('join-$shiftId')));
        await shot(tester, '18-join-confirm');
      });

      testWidgets('18 who rides along', skip: skip, (tester) async {
        api.riding = [ShiftAssistant(userId: 'u7', name: ja ? '佐藤' : 'Sato')];
        await pumpHome(tester);
        await startOn(tester, bus2);
        await tester.scrollUntilVisible(find.byKey(const Key('assistants')), 100);
        await shot(tester, '18-shift-with-assistant');
        await tester.tap(find.byKey(const Key('assistants')));
        await shot(tester, '18-assistants');
        await tester.tap(find.byKey(const Key('assistant-remove-u7')));
        await shot(tester, '18-assistant-remove');
      });

      testWidgets('19 end of shift', skip: skip, (tester) async {
        api.checklists = [alcohol(moment: ChecklistMoment.shiftEnd)];
        await pumpHome(tester);
        await startOn(tester, bus2);
        await tester.scrollUntilVisible(find.byType(OutlinedButton).last, 100);
        await tester.tap(find.byType(OutlinedButton).last);
        await shot(tester, '19-end-confirm');
        await tester.tap(find.byType(FilledButton).last);
        await shot(tester, '20-end-checklist');
      });

      testWidgets('21 ended automatically', skip: skip, (tester) async {
        await pumpHome(tester);
        await startOn(tester, bus2);
        api.shifts[shiftId] = shift(endedAt: DateTime(2026, 11, 30, 17, 40), how: EndedHow.automatic);
        await controller.checkShift();
        await shot(tester, '21-ended-automatically');
      });

      // A phone that stays in one bus (vehicle-app#34).
      testWidgets('30 bus phone', skip: skip, (tester) async {
        final bus = ja ? 'みどりごう' : 'Bus 2';
        await pump(tester, FixedPhoneSetupScreen(service: null, allowHttp: false, scan: (_) async => scanned));
        await shot(tester, '30-bus-phone');
        scanned = '{"t":"buspilot-setup","v":1,"supabaseUrl":"https://example.supabase.co","supabaseKey":"sb_publishable_x",'
            '"traccarUrl":"https://engine.example.org/v1/positions","operatorId":"$operatorId"}';
        await tester.tap(find.byKey(const Key('fixed-scan')));
        await shot(tester, '31-bus-phone-wrong-code');
        await tester.tap(find.byType(FilledButton).last);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('fixed-advanced')));
        await shot(tester, '32-bus-phone-advanced');
        await pump(tester, Builder(builder: (c) => Scaffold(body: Center(child: TextButton(
          onPressed: () => showFixedPhoneDone(c, FixedPhonePayload(positionsUrl: 'https://engine.example.org/v1/positions', deviceId: 'bpv-0123456789abcdef0123456789abcdef', vehicleName: bus)),
          child: const Text('go'),
        )))));
        await tester.tap(findText('go'));
        await shot(tester, '33-bus-phone-done');
      });

      Future<void> phoneCheck(WidgetTester tester, String name, EngineCheck answer, {bool tracks = true, PhoneStatus? phone}) async {
        final r = SystemCheckRunner(
          api: FakeCheckApi([answer]),
          phone: FakePhone(status_: phone ?? const PhoneStatus(locationOk: true, backgroundOk: true, batteryLevel: 80)),
          vehicleId: 'v2',
          shiftId: shiftId,
          tracksShift: tracks,
          language: lang,
          pollInterval: Duration.zero,
          receiveTimeout: Duration.zero,
        );
        addTearDown(r.dispose);
        await pump(tester, SystemCheckScreen(runner: r));
        await shot(tester, name);
      }

      EngineCheck checkAnswer({String riders = 'visible', String position = 'received', String? from = 'this_shift'}) => EngineCheck(
        followed: true,
        positionStatus: position,
        positionFrom: from,
        receivedAt: DateTime.now(),
        tripStatus: 'due',
        tripName: ja ? '朝便 A' : 'Morning A',
        tripStartsAt: DateTime(2026, 11, 30, 7, 40),
        ridersStatus: riders,
      );

      testWidgets('44 phone check, all set', skip: skip, (tester) async {
        await phoneCheck(tester, '44-phone-check-all-set', checkAnswer());
      });

      testWidgets('45 phone check, one thing to fix', skip: skip, (tester) async {
        await phoneCheck(tester, '45-phone-check-fix', checkAnswer(), phone: const PhoneStatus(locationOk: false, backgroundOk: true, batteryLevel: 80));
      });

      testWidgets('46 phone check, crew mode', skip: skip, (tester) async {
        await phoneCheck(tester, '46-phone-check-crew', checkAnswer(riders: 'not_visible', from: 'other_shift', position: 'old'), tracks: false);
      });

      // The on-the-road screen (vehicle-app#19).
      final stopNames = ja ? const ['新神戸駅', '北野坂', '三宮', '元町', '北野学園前'] : const ['Shin-Kobe', 'Kitano-zaka', 'Sannomiya', 'Motomachi', 'School'];
      final t0 = DateTime(2026, 11, 30, 7, 40);

      Future<void> road(
        WidgetTester tester,
        String name,
        RoadTrip trip,
        DateTime at, {
        Size? screen,
        bool offline = false,
        int? kept,
        String position = 'received',
        String riders = 'visible',
        bool list = false,
        bool map = false,
        double textScale = 1,
      }) async {
        final size = screen ?? _size;
        final api = FakeRoadApi(tripNow: trip, position: position, riders: riders)..lineNow = demoLine(trip.stops.length);
        final c = RoadController(api: api, vehicleId: 'v2', language: lang, clock: () => at, countPositions: () async => kept);
        addTearDown(c.dispose);
        await tester.runAsync(c.refresh);
        if (offline) {
          api.fail = const EngineCheckException(null);
          await tester.runAsync(c.refresh);
        }
        tester.view.physicalSize = size * 3;
        tester.view.devicePixelRatio = 3;
        addTearDown(tester.view.reset);
        if (textScale != 1) {
          tester.platformDispatcher.textScaleFactorTestValue = textScale;
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        }
        final theme = ThemeController();
        await tester.runAsync(() => theme.set(_themeMode));
        await tester.pumpWidget(RepaintBoundary(key: _boundary, child: localizedApp(OnRoadScreen(controller: c, onShiftDetails: () {}, map: map ? sketchMap : null), locale: locale, branded: true, theme: theme)));
        // Let the brand mark's image load before the shot.
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
        if (list) {
          // The stop list (vehicle-app#126): a tap on its page dot.
          await tester.tap(find.byKey(const Key('road-page-dot-1')));
          await tester.pumpAndSettle();
        }
        if (map) {
          // The map view (vehicle-app#127), drawn by a sketch: MapLibre does
          // not draw in tests.
          // On a tablet the map stands beside the driving view (#128).
          if (size.shortestSide < 600) {
            await tester.tap(find.byKey(const Key('road-page-dot-2')));
            await tester.pumpAndSettle();
          }
          // The line loads once the map is shown.
          await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
          await tester.pump();
        }
        await shot(tester, name);
      }

      testWidgets('60 on the road, driving', skip: skip, (tester) async {
        await road(tester, '60-road-driving', demoTrip(names: stopNames), t0.add(const Duration(minutes: 3, seconds: 20)));
      });

      testWidgets('61 on the road, waiting at a stop', skip: skip, (tester) async {
        await road(tester, '61-road-wait', demoTrip(names: stopNames, reached: 3, standing: true), t0.add(const Duration(minutes: 4, seconds: 12)));
      });

      testWidgets('62 on the road, go when ready', skip: skip, (tester) async {
        await road(tester, '62-road-go', demoTrip(names: stopNames, reached: 3, standing: true), t0.add(const Duration(minutes: 9)));
      });

      testWidgets('63 on the road, behind the plan (looks the same: no delay shown)', skip: skip, (tester) async {
        await road(tester, '63-road-behind-plan', demoTrip(names: stopNames), t0.add(const Duration(minutes: 9)));
      });

      testWidgets('64 on the road, position missing', skip: skip, (tester) async {
        await road(tester, '64-road-position-missing', demoTrip(names: stopNames, reached: 1, stale: true), t0.add(const Duration(minutes: 5)));
      });

      testWidgets('65 on the road, at the first stop', skip: skip, (tester) async {
        await road(
          tester,
          '65-road-first-stop',
          demoTrip(names: stopNames, reached: 0, status: 'planned', atStartStop: true),
          t0.subtract(const Duration(minutes: 1)),
        );
      });

      testWidgets('66 on the road, landscape, no connection', skip: skip, (tester) async {
        await road(tester, '66-road-landscape', demoTrip(names: stopNames), t0.add(const Duration(minutes: 3, seconds: 20)), screen: Size(_size.height, _size.width), offline: true, kept: 124);
      });

      testWidgets('89 on the road, no connection, positions kept', skip: skip, (tester) async {
        await road(tester, '89-road-positions-kept', demoTrip(names: stopNames), t0.add(const Duration(minutes: 3, seconds: 20)), offline: true, kept: 124);
      });

      testWidgets('91 signed out during the drive, then ended', skip: skip, (tester) async {
        await pumpHome(tester);
        await controller.requestStart(bus2);
        api.user = null;
        await controller.checkShift();
        await shot(tester, '91-shift-sign-in-later');
        controller.openSignIn();
        await shot(tester, '92-sign-in-during-drive');
        controller.backToShift();
        await controller.endShift();
        await shot(tester, '93-sign-in-end-waits');
      });

      testWidgets('80 on the road, all stops, driving', skip: skip, (tester) async {
        await road(tester, '80-road-list-driving', demoTrip(names: stopNames), t0.add(const Duration(minutes: 3, seconds: 20)), list: true);
      });

      testWidgets('81 on the road, all stops, at a stop', skip: skip, (tester) async {
        await road(tester, '81-road-list-at-stop', demoTrip(names: stopNames, reached: 3, standing: true), t0.add(const Duration(minutes: 4, seconds: 12)), list: true);
      });

      // Twice the text size (vehicle-app#139): the ring's text shrinks to
      // fit, and the view scrolls when the room runs out.
      testWidgets('83 on the road, twice the text size, a notice', skip: skip, (tester) async {
        await road(tester, '83-road-large-text', demoTrip(names: stopNames, reached: 1, stale: true), t0.add(const Duration(minutes: 5)), textScale: 2);
      });

      testWidgets('84 on the road, twice the text size, landscape', skip: skip, (tester) async {
        await road(
          tester,
          '84-road-large-text-landscape',
          demoTrip(names: stopNames, reached: 3, standing: true),
          t0.add(const Duration(minutes: 4, seconds: 12)),
          screen: Size(_size.height, _size.width),
          textScale: 2,
        );
      });

      // Three times the text size, iOS accessibility sizes (vehicle-app#142):
      // the clock stays at twice, so the title keeps its room.
      testWidgets('85 on the road, three times the text size', skip: skip, (tester) async {
        await road(tester, '85-road-text-3x', demoTrip(names: stopNames), t0.add(const Duration(minutes: 3, seconds: 20)), textScale: 3);
      });

      testWidgets('86 on the road, the map', skip: skip, (tester) async {
        await road(tester, '86-road-map', demoTrip(names: stopNames, located: true), t0.add(const Duration(minutes: 3, seconds: 20)), map: true);
      });

      // Tablets (vehicle-app#128): the views side by side, nothing to swipe.
      testWidgets('87 on the road, tablet portrait, the map beside', skip: skip, (tester) async {
        await road(tester, '87-road-tablet-portrait', demoTrip(names: stopNames, located: true), t0.add(const Duration(minutes: 3, seconds: 20)), screen: const Size(800, 1280), map: true);
      });

      testWidgets('88 on the road, tablet landscape, map and stop list', skip: skip, (tester) async {
        await road(
          tester,
          '88-road-tablet-landscape',
          demoTrip(names: stopNames, located: true, reached: 3, standing: true),
          t0.add(const Duration(minutes: 4, seconds: 12)),
          screen: const Size(1280, 800),
          map: true,
        );
      });

      testWidgets('74 on the road, status dash waiting', skip: skip, (tester) async {
        await road(
          tester,
          '74-road-dash-waiting',
          demoTrip(names: stopNames, reached: 3, standing: true, stale: true),
          t0.add(const Duration(minutes: 4, seconds: 12)),
          position: 'old',
          riders: 'not_visible',
        );
      });

      // Long routes: the strip as a moving window.
      List<String> longNames(int n) => [
        for (var i = 0; i < n; i++)
          i == n - 1
              ? (ja ? 'がっこう' : 'School')
              : (ja ? 'さくら ${i + 1}' : 'Sakura ${i + 1}'),
      ];
      testWidgets('82 on the road, all stops, a long route', skip: skip, (tester) async {
        await road(tester, '82-road-list-40-stops', demoTrip(names: longNames(40), reached: 23), t0.add(const Duration(minutes: 46, seconds: 20)), list: true);
      });

      for (final (n, first) in [(20, 68), (40, 71)]) {
        testWidgets('$first on the road, $n stops, first stop', skip: skip, (tester) async {
          await road(
            tester,
            '$first-road-$n-stops-first',
            demoTrip(names: longNames(n), reached: 0, status: 'planned', atStartStop: true),
            t0.subtract(const Duration(minutes: 1)),
          );
        });

        testWidgets('${first + 1} on the road, $n stops, middle', skip: skip, (tester) async {
          final reached = n ~/ 2;
          await road(tester, '${first + 1}-road-$n-stops-middle', demoTrip(names: longNames(n), reached: reached), t0.add(Duration(minutes: 2 * reached - 1, seconds: 10)));
        });

        testWidgets('${first + 2} on the road, $n stops, last stop', skip: skip, (tester) async {
          await road(tester, '${first + 2}-road-$n-stops-last', demoTrip(names: longNames(n), reached: n, standing: true), t0.add(Duration(minutes: 2 * n)));
        });
      }

      testWidgets('67 shift with the on-the-road row', skip: skip, (tester) async {
        final roadApi = FakeRoadApi(tripNow: demoTrip(names: stopNames, reached: 3, standing: true));
        controller = ShiftController(api: api, store: SetupStore(), setup: setup, tracking: tracking, clock: () => t0.add(const Duration(minutes: 3)));
        addTearDown(controller.dispose);
        await pump(tester, ShiftHome(controller: controller, permissions: const GrantedPermissions(), roadApi: roadApi));
        await startOn(tester, bus2);
        await tester.tap(find.byKey(const Key('road-shift-details')));
        await shot(tester, '67-shift-road-row');
      });

      // Wrong bus (vehicle-app#43): the question before the checks, and
      // "Change bus" during the drive.
      TripsToday tripsOnBus1() => TripsToday(
        vehicles: [VehicleTrips(vehicleId: bus1.id, vehicleName: bus1.name, trips: 4, nextStart: DateTime(2026, 11, 30, 7, 30))],
      );

      testWidgets("75 check-in, today's trips on another bus", skip: skip, (tester) async {
        api.today = tripsOnBus1();
        await pumpHome(tester);
        await startOn(tester, bus2);
        await shot(tester, '75-other-bus-trips');
      });

      testWidgets("76 check-in, today's plan on another bus", skip: skip, (tester) async {
        api.plans = [PlannedShift(id: 'p1', startsAt: DateTime(2026, 11, 30, 7, 40), endsAt: DateTime(2026, 11, 30, 12), vehicle: bus1)];
        await pumpHome(tester);
        await tester.tap(findText(bus2.name).last);
        await shot(tester, '76-other-bus-plan');
      });

      testWidgets('77 change bus', skip: skip, (tester) async {
        await pumpHome(tester);
        await startOn(tester, bus2);
        api.today = tripsOnBus1();
        await tester.tap(find.byKey(const Key('change-bus')));
        await shot(tester, '77-change-bus');
      });

      testWidgets('78 shift after changing bus', skip: skip, (tester) async {
        await pumpHome(tester);
        await startOn(tester, bus2);
        await tester.tap(find.byKey(const Key('change-bus')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(Key('change-to-${bus1.id}')));
        // The note at the bottom, while it is shown.
        await tester.pump(const Duration(milliseconds: 800));
        await shot(tester, '78-shift-bus-changed');
      });

      testWidgets('34 settings', skip: skip, (tester) async {
        await pump(tester, SettingsScreen(initial: const TrackingConfig(serverUrl: '', deviceId: ''), onSave: (_) async {}, allowHttp: false));
        await tester.tap(find.byKey(const Key('settings-save')));
        await shot(tester, '34-settings-missing');
      });
      // Device status (vehicle-app#33): the channels of DeviceChannel.kt and
      // buspilot_battery, answered here.
      testWidgets('35 device status', skip: skip, (tester) async {
        final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        Future<Object?> answer(MethodCall call) async => switch (call.method) {
          'getBattery' => {'available': true, 'level': 82, 'status': 'charging', 'plugged': 'usb', 'health': 'good', 'temperatureC': 31.5, 'voltageMv': 4100},
          'getDeviceState' => {'deviceOwner': false, 'lockTaskState': 'none', 'ignoringBatteryOptimizations': false, 'online': true, 'appVersion': '1.0.0'},
          _ => null,
        };
        for (final name in ['org.buspilot.vehicle/device', 'org.buspilot.vehicle/battery']) {
          messenger.setMockMethodCallHandler(MethodChannel(name), answer);
          addTearDown(() => messenger.setMockMethodCallHandler(MethodChannel(name), null));
        }
        final now = DateTime(2026, 11, 30, 7, 42, 30);
        await pump(tester, DeviceStatusScreen(
          permissions: const _MissingPermissions(locationAlways: PermissionStatus.granted),
          sending: _FixedSending(SendingInfo(sharing: true, lastSent: now.subtract(const Duration(seconds: 12)), waiting: 0, phoneCode: 'bpv-3f9c2a71d04e4b6c9a1f0e52c7b8d913')),
          clock: () => now,
        ));
        await shot(tester, '35-device-status');
        await tester.tap(findText(ja ? '止まることがあります' : 'May stop'));
        await shot(tester, '36-device-status-fix');
        await tester.tap(find.byType(OutlinedButton).last);
        await tester.pumpAndSettle();
        await pump(tester, const OneBusScreen());
        await shot(tester, '37-one-bus');
        await pump(tester, SettingsScreen(initial: const TrackingConfig(serverUrl: 'https://engine.example.org/v1/positions', deviceId: 'bpv-3f9c2a71d04e4b6c9a1f0e52c7b8d913'), onSave: (_) async {}, allowHttp: false, scanHint: true, onOneBus: () {}));
        await shot(tester, '38-settings-bus-phone');
      });
      // Guided first start (vehicle-app#28).
      testWidgets('50 first start', skip: skip, (tester) async {
        await pump(tester, WelcomeFlow(onDone: () {}));
        await tester.runAsync(() => precacheImage(const AssetImage('assets/brand/symbol.png'), tester.element(find.byType(WelcomeFlow))));
        await tester.pump();
        await shot(tester, '50-intro-welcome');
        await tester.tap(find.byKey(const Key('intro-action')));
        await shot(tester, '51-intro-privacy');
        await pump(tester, SetupScreen(service: null, allowHttp: false, onSetUp: (_) async {}, onFixed: (_) async {}, onDedicated: () async {}, scan: (_) async => null));
        await tester.tap(find.byKey(const Key('setup-no-code')));
        await shot(tester, '52-intro-no-code');
        await tester.tap(find.byType(OutlinedButton).last);
        await tester.pumpAndSettle();
        await pump(tester, AfterSignInIntro(name: ja ? '佐藤' : 'Sato', permissions: const _MissingPermissions(), onDone: () {}));
        await shot(tester, '53-intro-hello');
        await tester.tap(find.byKey(const Key('intro-action')));
        await shot(tester, '54-intro-location');
        await tester.tap(find.byKey(const Key('intro-secondary')));
        await shot(tester, '55-intro-motion');
        await tester.tap(find.byKey(const Key('intro-secondary')));
        await shot(tester, '56-intro-background');
        await tester.tap(find.byKey(const Key('intro-secondary')));
        await shot(tester, '57-intro-morning');
        // The person who just set up the phone saw the privacy page a
        // minute ago (vehicle-app#42); this phone allows everything.
        await pump(tester, AfterSignInIntro(key: const Key('first-person'), name: ja ? '佐藤' : 'Sato', showPrivacy: false, permissions: const GrantedPermissions(), onDone: () {}));
        await shot(tester, '58-intro-first-person');
        // "Try it once" (vehicle-app#40): all well, then something to allow.
        for (final (name, phone) in [
          ('59-intro-practice', FakePhone()),
          ('59-intro-practice-attention', FakePhone(status_: const PhoneStatus(locationOk: false, backgroundOk: true, batteryLevel: 80))),
        ]) {
          await pump(
            tester,
            PracticeCheckPage(key: Key(name), api: FakeCheckApi([engine()]), phone: phone, vehicleId: 'v2', step: 4, steps: 6, next: () {}, back: () {}),
          );
          await shot(tester, name);
        }
      });

      testWidgets('40 alcohol check, short', skip: skip, (tester) async {
        api.checklists = [shortAlcoholCheck()];
        api.startAnswers = [(_) => const ChecklistsRequired(['c1'])];
        api.onSubmit = (_, a) => ChecklistResult(id: 'r1', passed: a['s1'] == true, blockingFailed: a['s1'] != true);
        await pumpHome(tester);
        await startOn(tester, bus2);
        await shot(tester, '40-alcohol-short');
        await tester.tap(findText(ja ? '検知器の測定値を入れる（任意）' : 'Add a detector reading (optional)'));
        await shot(tester, '41-alcohol-short-reading');
        await tester.tap(findText(ja ? 'いいえ、ちがいます' : "No, that's not right"));
        await shot(tester, '42-alcohol-short-noted');
      });

      testWidgets('47 alcohol check, short, after the drive', skip: skip, (tester) async {
        api.checklists = [shortAlcoholCheck(moment: ChecklistMoment.shiftEnd, id: 'c2')];
        await pumpHome(tester);
        await startOn(tester, bus2);
        await tester.scrollUntilVisible(find.byType(OutlinedButton).last, 100);
        await tester.tap(find.byType(OutlinedButton).last);
        await tester.pumpAndSettle();
        await tester.tap(find.byType(FilledButton).last);
        await shot(tester, '47-alcohol-short-after');
      });

      testWidgets('43 alcohol check, full', skip: skip, (tester) async {
        api.checklists = [fullAlcoholCheck()];
        api.prefill['c1'] = {'f2': 'face_to_face', 'f3': 'AL-100'};
        api.startAnswers = [(_) => const ChecklistsRequired(['c1'])];
        await pumpHome(tester);
        await startOn(tester, bus2);
        await shot(tester, '43-alcohol-full');
      });
    });
  }
}
