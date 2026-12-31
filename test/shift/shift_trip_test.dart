import 'package:buspilot_vehicle/src/setup/setup_store.dart';
import 'package:buspilot_vehicle/src/shift/shift_controller.dart';
import 'package:buspilot_vehicle/src/shift/shift_home.dart';
import 'package:buspilot_vehicle/src/shift/shift_trip.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../helpers/localized_app.dart';
import '../helpers/recording_fakes.dart';
import '../helpers/road_fakes.dart';
import '../helpers/shift_fakes.dart';

/// The shift and its trip without the phone's screen (vehicle-app#254).
void main() {
  late FakeShiftApi shiftApi;
  late FakeRoadApi roadApi;
  late FakeTracking tracking;
  late ValueNotifier<bool> car;
  late DateTime now;

  setUp(() {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    shiftApi = FakeShiftApi();
    roadApi = FakeRoadApi(tripNow: demoTrip());
    tracking = FakeTracking();
    car = ValueNotifier(false);
    now = DateTime(2026, 11, 30, 7, 40);
  });

  (ShiftController, ShiftTrip) make({FakeRecordingApi? recordings}) {
    final c = ShiftController(api: shiftApi, store: SetupStore(), setup: testSetup, tracking: tracking, clock: () => now, recordings: recordings);
    final t = ShiftTrip(controller: c, roadApi: roadApi, carShown: car);
    addTearDown(() {
      t.dispose();
      c.dispose();
    });
    return (c, t);
  }

  /// A shift that was started before this run of the app.
  Future<void> openShift(WidgetTester tester) async {
    final c = ShiftController(api: shiftApi, store: SetupStore(), setup: testSetup, tracking: tracking, clock: () => now);
    await c.init();
    await c.requestStart(bus2);
    c.dispose();
    await tester.pump();
  }

  void phone(WidgetTester tester, {required bool front}) {
    final states = [AppLifecycleState.resumed, AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused];
    for (final s in front ? states.reversed : states) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
  }

  /// How many calls the engine gets in a minute.
  Future<int> callsInAMinute(WidgetTester tester) async {
    final before = roadApi.calls.length;
    for (var i = 0; i < 4; i++) {
      now = now.add(const Duration(seconds: 15));
      await tester.pump(const Duration(seconds: 15));
    }
    return roadApi.calls.length - before;
  }

  testWidgets('started by the car, no screen of the phone: the open shift and its trip come up', (tester) async {
    await openShift(tester);
    phone(tester, front: false);
    addTearDown(() => phone(tester, front: true));
    car.value = true;
    final (c, t) = make();
    var told = 0;
    t.addListener(() => told++);
    await t.start();
    await tester.pump();
    expect(c.phase, ShiftPhase.inShift);
    expect(t.road?.trip?.id, roadApi.tripNow!.id);
    expect(told, greaterThan(0));
    expect(c.polling, isTrue);
    expect(await callsInAMinute(tester), greaterThanOrEqualTo(4));
  });

  testWidgets('started by the car, whose word comes after the shift is there', (tester) async {
    await openShift(tester);
    phone(tester, front: false);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.detached);
    addTearDown(() => phone(tester, front: true));
    final (c, t) = make();
    await t.start();
    await tester.pump();
    expect(c.phase, ShiftPhase.inShift);
    expect(await callsInAMinute(tester), 0);
    expect(c.polling, isFalse);
    car.value = true;
    expect(c.polling, isTrue);
    expect(await callsInAMinute(tester), greaterThanOrEqualTo(4));
    expect(t.road?.trip, isNotNull);
  });

  testWidgets('started by the phone, which leaves first: the car goes on; then the car leaves: it rests', (tester) async {
    await openShift(tester);
    final (c, t) = make();
    await t.start();
    await tester.pump();
    car.value = true;
    phone(tester, front: false);
    addTearDown(() => phone(tester, front: true));
    expect(c.polling, isTrue);
    expect(await callsInAMinute(tester), greaterThanOrEqualTo(4));

    car.value = false;
    expect(c.polling, isFalse);
    expect(await callsInAMinute(tester), 0);

    car.value = true;
    expect(c.polling, isTrue);
    expect(await callsInAMinute(tester), greaterThanOrEqualTo(4));
  });

  testWidgets('the car leaves first: nothing changes for the phone', (tester) async {
    await openShift(tester);
    final (c, t) = make();
    await t.start();
    await tester.pump();
    final road = t.road;
    car.value = true;
    car.value = false;
    expect(t.road, same(road));
    expect(c.polling, isTrue);
    expect(await callsInAMinute(tester), greaterThanOrEqualTo(4));
    phone(tester, front: false);
    addTearDown(() => phone(tester, front: true));
    expect(await callsInAMinute(tester), 0);
  });

  testWidgets('a drive that records a line: at the slow pace without a screen, at the usual one in the car', (tester) async {
    await openShift(tester);
    final (_, t) = make(recordings: FakeRecordingApi());
    await t.start();
    await tester.pump();
    tracking.recording = roadApi.tripNow!.id;
    phone(tester, front: false);
    addTearDown(() => phone(tester, front: true));
    expect(t.road!.nextInterval, t.road!.idleInterval);
    car.value = true;
    expect(t.road!.nextInterval, t.road!.pollInterval);
    car.value = false;
    expect(t.road!.nextInterval, t.road!.idleInterval);
  });

  testWidgets("the phone's screen opens on the same trip, and its end leaves it running", (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    await openShift(tester);
    car.value = true;
    final (c, t) = make();
    await t.start();
    await tester.pump();
    final road = t.road;
    await tester.pumpWidget(localizedApp(ShiftHome(controller: c, trip: t, permissions: const GrantedPermissions()), branded: true));
    await tester.pump();
    expect(find.byKey(const Key('on-road')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    expect(t.road, same(road));
    expect(road!.polling, isTrue);
  });
}
