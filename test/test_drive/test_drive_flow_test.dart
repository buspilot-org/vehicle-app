import 'dart:async';

import 'package:buspilot_vehicle/src/road/on_road_screen.dart';
import 'package:buspilot_vehicle/src/setup/setup_store.dart';
import 'package:buspilot_vehicle/src/shift/shift_controller.dart';
import 'package:buspilot_vehicle/src/shift/shift_home.dart';
import 'package:buspilot_vehicle/src/shift/shift_trip.dart';
import 'package:buspilot_vehicle/src/test_drive/drive_fix.dart';
import 'package:buspilot_vehicle/src/test_drive/record_drive_page.dart';
import 'package:buspilot_vehicle/src/test_drive/test_drives.dart';
import 'package:buspilot_vehicle/src/test_drive/test_drives_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../helpers/drive_fakes.dart';
import '../helpers/ja_text.dart';
import '../helpers/localized_app.dart';
import '../helpers/road_fakes.dart';
import '../helpers/shift_fakes.dart';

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

  Future<void> pumpHome(WidgetTester tester, {Locale locale = const Locale('en'), double textScale = 1}) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    controller = ShiftController(api: api, store: SetupStore(), setup: testSetup, tracking: FakeTracking(), clock: () => bus.now);
    trip = ShiftTrip(controller: controller, roadApi: roadApi);
    drives = TestDrives(store: store, events: ({required title, required text}) => positions.stream, clock: () => bus.now);
    addTearDown(() {
      trip.dispose();
      drives.dispose();
      controller.dispose();
    });
    await tester.pumpWidget(
      localizedApp(
        ShiftHome(controller: controller, trip: trip, testDrives: drives, permissions: const GrantedPermissions()),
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
