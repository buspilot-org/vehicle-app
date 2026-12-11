import 'package:buspilot_vehicle/src/setup/setup_store.dart';
import 'package:buspilot_vehicle/src/shift/shift_controller.dart';
import 'package:buspilot_vehicle/src/shift/shift_home.dart';
import 'package:buspilot_vehicle/src/shift/shift_models.dart';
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

  Future<void> startShift(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    controller = ShiftController(api: shiftApi, store: SetupStore(), setup: testSetup, tracking: tracking, clock: () => now);
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      localizedApp(ShiftHome(controller: controller, permissions: const GrantedPermissions(), roadApi: roadApi), branded: true),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bus 2', findRichText: true));
    await tester.pumpAndSettle();
    expect(controller.phase, ShiftPhase.inShift);
  }

  testWidgets("the engine's check names another shift: the shift is read at once, and its end shows", (tester) async {
    roadApi.openShiftId = shiftId;
    await startShift(tester);
    shiftApi.shiftChecks = 0;
    // Office ends the shift; the engine's next check (no trip: every 60 s)
    // names none.
    shiftApi.shifts[shiftId] = testShift(device: shiftApi.shifts[shiftId]!.trackingDeviceId, endedAt: now, how: EndedHow.byHand);
    roadApi.openShiftId = null;
    now = now.add(const Duration(seconds: 60));
    await tester.pump(const Duration(seconds: 60));
    await tester.pumpAndSettle();
    expect(shiftApi.shiftChecks, 1);
    expect(controller.phase, ShiftPhase.checkIn);
    expect(tracking.running, isFalse);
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
}
