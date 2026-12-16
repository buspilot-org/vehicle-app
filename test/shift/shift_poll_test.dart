import 'package:buspilot_vehicle/src/check/system_check.dart' show EngineCheckException;
import 'package:buspilot_vehicle/src/setup/setup_store.dart';
import 'package:buspilot_vehicle/src/shift/shift_controller.dart';
import 'package:buspilot_vehicle/src/shift/shift_home.dart';
import 'package:buspilot_vehicle/src/shift/shift_models.dart';
import 'package:buspilot_vehicle/src/shift/shift_stream.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../helpers/localized_app.dart';
import '../helpers/road_fakes.dart';
import '../helpers/shift_fakes.dart';

/// The shift poll leans on the engine's check and rests in the background
/// (vehicle-app#132).
void main() {
  late FakeShiftApi shiftApi;
  late FakeRoadApi roadApi;
  late ShiftController controller;
  late FakeTracking tracking;
  var now = DateTime(2026, 11, 30, 7, 40);

  setUp(() {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    shiftApi = FakeShiftApi();
    roadApi = FakeRoadApi()..shiftKnown = true;
    tracking = FakeTracking();
    now = DateTime(2026, 11, 30, 7, 40);
  });

  Future<void> startShift(WidgetTester tester, {ShiftStream? stream}) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    controller = ShiftController(api: shiftApi, store: SetupStore(), setup: testSetup, tracking: tracking, clock: () => now, stream: stream);
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      localizedApp(ShiftHome(controller: controller, permissions: const GrantedPermissions(), roadApi: roadApi), branded: true),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bus 2', findRichText: true));
    await tester.pumpAndSettle();
    expect(controller.phase, ShiftPhase.inShift);
  }

  testWidgets("while the engine vouches, no reads; when it names no shift, a read at once, between the poll's ticks", (tester) async {
    // A planned trip: the engine's check comes every 15 s.
    roadApi
      ..tripNow = demoTrip(reached: 0, status: 'planned')
      ..tripStatus = 'due'
      ..openShiftId = shiftId;
    await startShift(tester);
    shiftApi.shiftChecks = 0;
    Future<void> wait(int seconds) async {
      for (var i = 0; i < seconds ~/ 15; i++) {
        now = now.add(const Duration(seconds: 15));
        await tester.pump(const Duration(seconds: 15));
      }
      await tester.pump();
    }

    // The first minute: the poll reads the shift (nothing read yet).
    await wait(60);
    expect(shiftApi.shiftChecks, 1);
    // Three more minutes: the engine vouches, the poll skips its ticks.
    await wait(180);
    expect(shiftApi.shiftChecks, 1);
    // Office ends the shift; the engine's next check names none, and the
    // shift is read then, not at the next tick of the poll.
    shiftApi.shifts[shiftId] = testShift(device: shiftApi.shifts[shiftId]!.trackingDeviceId, endedAt: now, how: EndedHow.byHand);
    roadApi.openShiftId = null;
    await wait(15);
    expect(shiftApi.shiftChecks, 2);
    expect(controller.phase, ShiftPhase.checkIn);
    expect(tracking.running, isFalse);
  });

  testWidgets('the engine refuses its check (the shift moved to another bus): the shift is read at once', (tester) async {
    roadApi
      ..tripNow = demoTrip(reached: 0, status: 'planned')
      ..tripStatus = 'due'
      ..openShiftId = shiftId;
    await startShift(tester);
    shiftApi.shiftChecks = 0;
    for (var i = 0; i < 9; i++) {
      now = now.add(const Duration(seconds: 15));
      await tester.pump(const Duration(seconds: 15));
    }
    await tester.pump();
    // Read at 1 min; at 2 min the engine vouched, so the tick skipped.
    expect(shiftApi.shiftChecks, 1);
    roadApi.fail = const EngineCheckException(404);
    now = now.add(const Duration(seconds: 15));
    await tester.pump(const Duration(seconds: 15));
    await tester.pump();
    expect(shiftApi.shiftChecks, 2, reason: 'at 2:30, not at the next tick');
  });

  testWidgets('in the background: no shift poll; back: it polls again', (tester) async {
    roadApi.openShiftId = shiftId;
    await startShift(tester);
    expect(controller.polling, isTrue);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    expect(controller.polling, isFalse);
    shiftApi.shiftChecks = 0;
    now = now.add(const Duration(minutes: 10));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(controller.polling, isTrue);
    expect(shiftApi.shiftChecks, 1);
  });

  testWidgets("the engine's stream (server#286): a change is read at once; while live, the poll rests; in the background it stops", (tester) async {
    final stream = FakeShiftStream();
    // The engine's check names this shift: the road screen does not read it.
    roadApi.openShiftId = shiftId;
    await startShift(tester, stream: stream);
    expect(stream.following, shiftId);
    shiftApi.shiftChecks = 0;
    stream.say(ShiftStreamEvent.connected, live: true);
    await tester.pump();
    // Read at the start just now: no read for connecting.
    expect(shiftApi.shiftChecks, 0);
    // Live: the poll's ticks rest for 5 minutes after the last read.
    for (var i = 0; i < 4; i++) {
      now = now.add(const Duration(seconds: 60));
      await tester.pump(const Duration(seconds: 60));
    }
    expect(shiftApi.shiftChecks, 1, reason: 'the first tick reads (nothing read by the poll yet), then rest');
    // Office ends the shift: read at once, not at the next tick.
    shiftApi.shifts[shiftId] = testShift(device: shiftApi.shifts[shiftId]!.trackingDeviceId, endedAt: now, how: EndedHow.byHand);
    roadApi.openShiftId = null;
    stream.say(ShiftStreamEvent.changed, live: true);
    await tester.pumpAndSettle();
    expect(shiftApi.shiftChecks, 2);
    expect(controller.phase, ShiftPhase.checkIn);
    expect(stream.following, isNull, reason: 'the shift ended: the stream stops');
  });

  testWidgets('a live stream alone lets the poll rest; without it, the poll reads', (tester) async {
    final stream = FakeShiftStream();
    roadApi.openShiftId = shiftId;
    await startShift(tester, stream: stream);
    await controller.checkShift();
    shiftApi.shiftChecks = 0;
    // The engine's check is older than it counts for (4 min); the last read is not 5 min old.
    now = now.add(const Duration(minutes: 4, seconds: 30));
    stream.live = true;
    controller.pollTick();
    await tester.pump();
    expect(shiftApi.shiftChecks, 0);
    stream.live = false;
    controller.pollTick();
    await tester.pump();
    expect(shiftApi.shiftChecks, 1);
  });

  testWidgets('gone: the shift is read; still open, the stream follows it again', (tester) async {
    final stream = FakeShiftStream();
    roadApi.openShiftId = shiftId;
    await startShift(tester, stream: stream);
    shiftApi.shiftChecks = 0;
    stream.say(ShiftStreamEvent.gone, live: false);
    stream.following = null;
    await tester.pump();
    await tester.pump();
    expect(shiftApi.shiftChecks, 1);
    expect(stream.following, shiftId);
  });

  testWidgets('the stream stops in the background and follows again when back', (tester) async {
    final stream = FakeShiftStream();
    await startShift(tester, stream: stream);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    expect(stream.following, isNull);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(stream.following, shiftId);
  });
}

class FakeShiftStream implements ShiftStream {
  String? following;
  void Function(ShiftStreamEvent)? _on;
  @override
  bool live = false;

  @override
  void follow(String shiftId, void Function(ShiftStreamEvent event) on) {
    following = shiftId;
    _on = on;
  }

  @override
  void stop() {
    following = null;
    _on = null;
    live = false;
  }

  void say(ShiftStreamEvent e, {required bool live}) {
    this.live = live;
    _on?.call(e);
  }
}
