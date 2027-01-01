// The phone check in the shift flow (vehicle-app#18): it opens by itself
// right after check-in, never blocks the shift, and can be run again from
// the shift screen.
import 'package:buspilot_vehicle/src/setup/setup_store.dart';
import 'package:buspilot_vehicle/src/shift/shift_controller.dart';
import 'package:buspilot_vehicle/src/shift/shift_home.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../helpers/localized_app.dart';
import '../helpers/shift_fakes.dart';
import 'system_check_test.dart' show FakeCheckApi, FakePhone, engine;

void main() {
  late FakeShiftApi api;
  late FakeTracking tracking;
  late FakeCheckApi checkApi;
  late ShiftController controller;

  setUp(() {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    api = FakeShiftApi()..vehicleList = [bus1];
    tracking = FakeTracking();
    checkApi = FakeCheckApi([engine(riders: 'not_visible')]);
  });

  Future<void> pumpHome(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 4000);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    controller = ShiftController(api: api, store: SetupStore(), setup: testSetup, tracking: tracking, clock: () => DateTime(2026, 11, 30, 7));
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      localizedApp(
        ShiftHome(controller: controller, permissions: const GrantedPermissions(), checkApi: checkApi, phoneChecks: FakePhone()),
        branded: true,
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('opens by itself after check-in; a warning does not block; the shift screen shows the result', (tester) async {
    await pumpHome(tester);
    await tester.tap(find.text('Start the drive on Bus 1'));
    await tester.pumpAndSettle();
    expect(find.text('Device check'), findsWidgets);
    expect(find.textContaining('One thing to fix'), findsOneWidget);
    // Saved with the shift for the office.
    expect(checkApi.saved.single.$1, shiftId);
    expect(checkApi.saved.single.$2['first'], 'riders');

    await tester.tap(find.byKey(const Key('check-done')));
    await tester.pumpAndSettle();
    expect(find.text('This device shares the bus location.'), findsOneWidget);
    expect(find.text('Something to fix'), findsOneWidget);
    expect(tracking.running, isTrue, reason: 'warnings never stop the drive');

    // Run again from the shift screen.
    checkApi.answers = [engine()];
    await tester.tap(find.byKey(const Key('open-check')));
    await tester.pumpAndSettle();
    expect(find.text('All set. Riders can see your bus.'), findsOneWidget);
    await tester.tap(find.byKey(const Key('check-done')));
    await tester.pumpAndSettle();
    expect(find.text('All set'), findsOneWidget);
  });

  testWidgets('not again by itself after an app restart', (tester) async {
    await pumpHome(tester);
    await tester.tap(find.text('Start the drive on Bus 1'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('check-done')));
    await tester.pumpAndSettle();
    final asked = checkApi.asked;
    // A new controller restores the shift from the stored state.
    await tester.pumpWidget(const SizedBox());
    await pumpHome(tester);
    expect(find.byKey(const Key('open-check')), findsOneWidget);
    expect(find.byKey(const Key('check-done')), findsNothing);
    expect(checkApi.asked, asked);
  });

  testWidgets('without an engine address the row is not offered', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    controller = ShiftController(api: api, store: SetupStore(), setup: testSetup, tracking: tracking);
    addTearDown(controller.dispose);
    await tester.pumpWidget(localizedApp(ShiftHome(controller: controller, permissions: const GrantedPermissions()), branded: true));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start the drive on Bus 1'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('open-check')), findsNothing);
    expect(find.byKey(const Key('check-done')), findsNothing);
  });

}
