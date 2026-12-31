import 'dart:async';

import 'package:buspilot_vehicle/src/messages/crew_messages.dart';
import 'package:buspilot_vehicle/src/messages/push_service.dart' show PushNews;
import 'package:buspilot_vehicle/src/road/on_road_screen.dart';
import 'package:buspilot_vehicle/src/setup/setup_payload.dart';
import 'package:buspilot_vehicle/src/setup/setup_store.dart';
import 'package:buspilot_vehicle/src/shift/shift_controller.dart';
import 'package:buspilot_vehicle/src/shift/shift_home.dart';
import 'package:buspilot_vehicle/src/shift/shift_trip.dart';
import 'package:buspilot_vehicle/src/test_drive/drive_fix.dart';
import 'package:buspilot_vehicle/src/test_drive/record_drive_page.dart';
import 'package:buspilot_vehicle/src/test_drive/test_drives.dart';
import 'package:buspilot_vehicle/src/test_drive/test_drives_page.dart';
import 'package:buspilot_vehicle/src/tracking/tracking_permissions.dart';
import 'package:buspilot_vehicle/src/update/app_version.dart';
import 'package:buspilot_vehicle/src/update/update_gate.dart';
import 'package:buspilot_vehicle/src/update/update_required_screen.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart' show PermissionStatus;
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../helpers/drive_fakes.dart';
import '../helpers/ja_text.dart';
import '../helpers/localized_app.dart';
import '../helpers/message_fakes.dart';
import '../helpers/road_fakes.dart';
import '../helpers/shift_fakes.dart';

class _TooOld implements AppVersionPolicy {
  @override
  Future<PolicyBuilds?> builds({required String app, required String platform}) async => (minBuild: 99, latestBuild: 99);

  @override
  void close() {}
}

/// Location allowed; [notifications] as given, and [answer] when asked.
class _Notifications extends TrackingPermissions {
  _Notifications(this.notifications, {this.answer = PermissionStatus.granted, this.fails = false});

  PermissionStatus notifications;
  final PermissionStatus answer;
  final bool fails;
  int asked = 0;

  @override
  Future<PermissionState> check() async => PermissionState(
    notifications: notifications,
    location: PermissionStatus.granted,
    locationAlways: PermissionStatus.denied,
    activityRecognition: PermissionStatus.denied,
    locationServiceOn: true,
    batteryOptimizationOff: false,
    bluetooth: PermissionStatus.denied,
  );

  @override
  Future<void> offerNotifications() async {
    asked++;
    if (fails) throw PlatformException(code: 'busy');
    notifications = answer;
  }
}

/// From the menu: record a drive, name it, drive it as a test
/// (vehicle-app#259).
void main() {
  late FakeShiftApi api;
  late FakeRoadApi roadApi;
  late FakeDriveStore store;
  late FakeBus bus;
  late StreamController<Object?> positions;
  late ShiftController controller;
  late ShiftTrip trip;
  late TestDrives drives;

  setUp(() {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    api = FakeShiftApi();
    roadApi = FakeRoadApi(tripNow: demoTrip());
    store = FakeDriveStore();
    bus = FakeBus(DateTime(2026, 11, 30, 7, 40));
    positions = StreamController.broadcast(sync: true);
  });

  void send(DriveFix f) => positions.add({'lat': f.point.lat, 'lon': f.point.lon, 'accuracy': f.accuracy, 'speedKmh': f.speedKmh});

  Future<void> pumpHome(WidgetTester tester, {Locale locale = const Locale('en'), double textScale = 1, SetupPayload setup = testSetup, CrewMessages? messages, TrackingPermissions permissions = const GrantedPermissions()}) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    controller = ShiftController(api: api, store: SetupStore(), setup: setup, tracking: FakeTracking(), clock: () => bus.now, messages: messages);
    trip = ShiftTrip(controller: controller, roadApi: roadApi);
    drives = TestDrives(store: store, events: ({required title, required text}) => positions.stream, clock: () => bus.now);
    addTearDown(() {
      trip.dispose();
      drives.dispose();
      controller.dispose();
    });
    await tester.pumpWidget(
      localizedApp(
        ShiftHome(controller: controller, trip: trip, testDrives: drives, permissions: permissions),
        branded: true,
        locale: locale,
      ),
    );
    unawaited(trip.start());
    await tester.pumpAndSettle();
  }

  Future<void> openPage(WidgetTester tester) async {
    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.science_outlined));
    await tester.pumpAndSettle();
  }

  bool enabled(WidgetTester tester, String key) => tester.widget<ButtonStyleButton>(find.byKey(Key(key))).enabled;

  // vehicle-app#277
  for (final (name, permissions, asked) in [
    ('allowed when asked', _Notifications(PermissionStatus.denied), 1),
    ('refused', _Notifications(PermissionStatus.denied, answer: PermissionStatus.denied), 1),
    ('failing', _Notifications(PermissionStatus.denied, fails: true), 1),
    ('allowed before', _Notifications(PermissionStatus.granted), 0),
  ]) {
    testWidgets('notifications $name: asked $asked times, and it records', (tester) async {
      await pumpHome(tester, permissions: permissions);
      await openPage(tester);
      expect(permissions.asked, 0, reason: 'not before the start');
      await tester.tap(find.byKey(const Key('test-drive-record')));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(permissions.asked, asked);
      expect(find.byType(RecordDrivePage), findsOneWidget);
      expect(drives.recorder, isNotNull);
    });
  }

  testWidgets('driving a recording as a test asks for notifications too', (tester) async {
    final permissions = _Notifications(PermissionStatus.granted);
    await pumpHome(tester, permissions: permissions);
    await openPage(tester);
    await tester.tap(find.byKey(const Key('test-drive-record')));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    bus.stand(3, send);
    bus.driveTo(600, 0, send);
    bus.stand(3, send);
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.byKey(const Key('test-drive-finish')));
    await tester.pumpAndSettle();

    permissions.notifications = PermissionStatus.denied;
    await tester.tap(find.byKey(const Key('test-drive-again')));
    await tester.pumpAndSettle();
    expect(permissions.asked, 1);
    expect(find.byType(OnRoadScreen), findsOneWidget);
  });

  testWidgets('record, mark, finish, name a stop, drive it as a test, end it', (tester) async {
    await pumpHome(tester);
    await openPage(tester);
    await tester.tap(find.byKey(const Key('test-drive-record')));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(enabled(tester, 'test-drive-stop-here'), isFalse, reason: 'no position yet');

    bus.stand(3, send);
    bus.driveTo(300, 0, send);
    await tester.pump(const Duration(seconds: 1));
    expect(enabled(tester, 'test-drive-stop-here'), isFalse, reason: 'nothing to tap while driving');
    expect(enabled(tester, 'test-drive-finish'), isFalse);

    bus.stand(3, send);
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.byKey(const Key('test-drive-stop-here')));
    await tester.pump();
    expect(findText('Stop added.'), findsOneWidget);
    expect(store.draft, isNotNull);
    bus.driveTo(600, 0, send);
    bus.stand(3, send);
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.byKey(const Key('test-drive-finish')));
    await tester.pumpAndSettle();
    expect(store.kept.values.single.stops, hasLength(3));
    expect(store.draft, isNull);
    expect(positions.hasListener, isFalse, reason: 'no positions after the recording');

    await tester.tap(find.byKey(const Key('test-drive-stop-1')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('test-drive-name')), 'Bakery');
    await tester.tap(find.byKey(const Key('test-drive-name-save')));
    await tester.pumpAndSettle();
    expect(store.kept.values.single.stops[1].name, 'Bakery');

    await tester.tap(find.byKey(const Key('test-drive-again')));
    await tester.pumpAndSettle();
    expect(findText('Test drive'), findsOneWidget);
    expect(find.byType(OnRoadScreen), findsOneWidget);
    expect(find.byKey(const Key('dash-riders')), findsNothing);
    expect(find.byKey(const Key('dash-connection')), findsNothing);

    bus.x = 0;
    bus.stand(3, send);
    bus.driveTo(200, 0, send);
    await tester.pump();
    await tester.pump();
    expect(findText('Bakery'), findsWidgets);
    expect(trip.road!.trip!.active, isTrue, reason: 'the shared trip state shows it');
    expect(enabled(tester, 'test-drive-end'), isFalse);

    bus.stand(2, send);
    await tester.pump();
    await tester.tap(find.byKey(const Key('test-drive-end')));
    await tester.pumpAndSettle();
    expect(find.byType(OnRoadScreen), findsNothing);
    expect(trip.road, isNull);
    expect(positions.hasListener, isFalse);
    expect(roadApi.calls, isEmpty, reason: 'nothing asks or tells the engine');
  });

  testWidgets('a shift comes first: it ends a test and a recording, which is kept', (tester) async {
    store.kept['1'] = recordedOutAndBack();
    await pumpHome(tester);
    await drives.load();
    trip.startTest(drives.play(drives.drives!.single));
    await tester.pump();
    expect(find.byType(OnRoadScreen), findsOneWidget);
    await controller.requestStart(bus2);
    await tester.pump();
    await tester.pump();
    expect(trip.test, isNull);
    expect(trip.road!.trip!.id, roadTripId);
    // Not from the menu during a shift, nor by any other way.
    trip.startTest(drives.play(drives.drives!.single));
    expect(trip.test, isNull);
  });

  testWidgets('a recording ends with the start of a shift and is kept', (tester) async {
    await pumpHome(tester);
    await openPage(tester);
    await tester.tap(find.byKey(const Key('test-drive-record')));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    bus.driveTo(300, 0, send);
    await controller.requestStart(bus2);
    await tester.pumpAndSettle();
    expect(store.kept, hasLength(1));
    expect(find.byType(RecordDrivePage), findsNothing);
    expect(positions.hasListener, isFalse);
  });

  Future<void> startRecording(WidgetTester tester) async {
    await openPage(tester);
    await tester.tap(find.byKey(const Key('test-drive-record')));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
  }

  testWidgets('a full phone: a shift still ends the recording, kept up to its last draft', (tester) async {
    await pumpHome(tester);
    await startRecording(tester);
    bus.driveTo(300, 0, send);
    bus.stand(2, send);
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.byKey(const Key('test-drive-stop-here')));
    await tester.pump();
    store.full = true;
    await controller.requestStart(bus2);
    await tester.pumpAndSettle();
    expect(drives.recorder, isNull);
    expect(positions.hasListener, isFalse);
    expect(find.byType(RecordDrivePage), findsNothing);
    expect(store.draft, isNotNull);
    await drives.load();
    expect(drives.drives, hasLength(1), reason: 'read again, with the draft');
  });

  testWidgets('a shift closes the test drive pages, and nothing is recorded during it', (tester) async {
    await pumpHome(tester);
    await openPage(tester);
    expect(find.byType(TestDrivesPage), findsOneWidget);
    await controller.requestStart(bus2);
    await tester.pumpAndSettle();
    expect(find.byType(TestDrivesPage), findsNothing);
    await drives.record(title: '', text: '', may: () => false);
    expect(drives.recorder, isNull);
  });

  testWidgets('a shared phone does not sign out while a drive is recorded, but after it', (tester) async {
    await pumpHome(tester, setup: testSetup.copyWith(phone: PhoneKind.shelf));
    await startRecording(tester);
    for (var i = 0; i < 20; i++) {
      bus.driveTo(bus.x == 0 ? 600 : 0, 0, send);
      bus.now = bus.now.add(const Duration(minutes: 1));
      await tester.pump(const Duration(minutes: 1));
      await tester.pump();
    }
    expect(controller.phase, ShiftPhase.checkIn);
    expect(find.byType(RecordDrivePage), findsOneWidget);
    await drives.endNow();
    await tester.pump(const Duration(minutes: 1));
    await tester.pumpAndSettle();
    expect(controller.phase, ShiftPhase.signedOut);
  });

  testWidgets('a forgotten recording ends by itself and is kept', (tester) async {
    await pumpHome(tester);
    await startRecording(tester);
    bus.driveTo(300, 0, send);
    bus.now = bus.now.add(const Duration(minutes: 29));
    await tester.pump(const Duration(seconds: 30));
    expect(drives.recorder, isNotNull);
    bus.now = bus.now.add(const Duration(minutes: 2));
    await tester.pump(const Duration(seconds: 30));
    await tester.pumpAndSettle();
    expect(drives.recorder, isNull);
    expect(store.kept, hasLength(1));
    expect(positions.hasListener, isFalse);
  });

  testWidgets('a tapped notice waits for the end of the recording', (tester) async {
    final push = FakePush();
    await pumpHome(tester, messages: fakeMessages(FakeMessagesApi(api), push, clock: () => bus.now));
    await startRecording(tester);
    bus.driveTo(300, 0, send);
    push.openedNow.add(PushNews.plan);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(RecordDrivePage), findsOneWidget);
    expect(ModalRoute.of(tester.element(find.byType(RecordDrivePage)))!.isCurrent, isTrue);
    await drives.endNow();
    await tester.pumpAndSettle();
    expect(findText('My shifts'), findsWidgets);
  });

  testWidgets('behind other apps the test asks nothing, and goes on in front', (tester) async {
    store.kept['1'] = recordedOutAndBack();
    await pumpHome(tester);
    await drives.load();
    trip.startTest(drives.play(drives.drives!.single));
    await tester.pump();
    expect(trip.road!.polling, isTrue);
    for (final s in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
    expect(trip.road!.polling, isFalse);
    for (final s in [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
    expect(trip.road!.polling, isTrue);
    trip.endTest();
    await tester.pump();
  });

  testWidgets('the update screen waits for the end of a recording', (tester) async {
    final d = TestDrives(store: store, events: ({required title, required text}) => positions.stream, clock: () => bus.now);
    addTearDown(d.dispose);
    await d.record(title: '', text: '');
    final check = UpdateCheck(policy: _TooOld(), buildNumber: () async => 1, platform: 'android');
    addTearDown(check.dispose);
    await tester.pumpWidget(localizedApp(UpdateGate(check: check, waits: () => d.recorder != null, waitsFor: [d], child: const Text('App')), branded: true));
    await tester.pump();
    await tester.pump();
    expect(check.updateRequired, isTrue);
    expect(find.byType(UpdateRequiredScreen), findsNothing);
    await d.endNow();
    await tester.pump();
    expect(find.byType(UpdateRequiredScreen), findsOneWidget);
  });

  testWidgets('the recording goes on when its page closes', (tester) async {
    await pumpHome(tester);
    await openPage(tester);
    await tester.tap(find.byKey(const Key('test-drive-record')));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    bus.driveTo(300, 0, send);
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pumpAndSettle();
    expect(findText('Back to the recording'), findsOneWidget);
    bus.driveTo(600, 0, send);
    expect(drives.recorder!.metres, greaterThan(500));
  });

  testWidgets('a full phone: said, and the recording is still on', (tester) async {
    await pumpHome(tester);
    await openPage(tester);
    await tester.tap(find.byKey(const Key('test-drive-record')));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    bus.driveTo(300, 0, send);
    bus.stand(2, send);
    store.full = true;
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.byKey(const Key('test-drive-finish')));
    await tester.pump();
    await tester.pump();
    expect(findTextContaining('could not save'), findsOneWidget);
    expect(drives.recorder, isNotNull);
  });

  testWidgets('deleted only after asking', (tester) async {
    final d = recordedOutAndBack();
    store.kept[d.id] = d;
    await pumpHome(tester);
    await openPage(tester);
    await tester.tap(find.byKey(Key('test-drive-${d.id}')));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.byKey(const Key('test-drive-delete')), 200, scrollable: find.byType(Scrollable).last);
    await tester.tap(find.byKey(const Key('test-drive-delete')));
    await tester.pumpAndSettle();
    expect(store.kept, hasLength(1));
    await tester.tap(find.byKey(const Key('test-drive-delete-yes')));
    await tester.pumpAndSettle();
    expect(store.kept, isEmpty);
    expect(find.byType(TestDrivesPage), findsOneWidget);
  });

  testWidgets('Japanese and the largest text fit', (tester) async {
    await pumpHome(tester, locale: const Locale('ja'), textScale: 2);
    await openPage(tester);
    expect(findText('走行を記録する'), findsOneWidget);
    await tester.tap(find.byKey(const Key('test-drive-record')));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    bus.stand(2, send);
    await tester.pump(const Duration(seconds: 1));
    expect(findText('ここが停留所'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
