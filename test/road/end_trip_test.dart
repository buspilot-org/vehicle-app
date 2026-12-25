import 'package:buspilot_vehicle/src/setup/setup_store.dart';
import 'package:buspilot_vehicle/src/shift/shift_api.dart';
import 'package:buspilot_vehicle/src/shift/shift_controller.dart';
import 'package:buspilot_vehicle/src/shift/shift_home.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../helpers/localized_app.dart';
import '../helpers/road_fakes.dart';
import '../helpers/shift_fakes.dart';

/// "End this trip" in the shift details (vehicle-app#125, server#237).
void main() {
  final t0 = DateTime(2026, 11, 30, 7, 40);
  late FakeShiftApi shiftApi;
  late FakeRoadApi roadApi;
  late ShiftController controller;

  setUp(() {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    shiftApi = FakeShiftApi();
    roadApi = FakeRoadApi();
  });

  Finder text(String s) => find.text(s, findRichText: true);

  Future<void> startShift(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    controller = ShiftController(api: shiftApi, store: SetupStore(), setup: testSetup, tracking: FakeTracking(), clock: () => t0);
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      localizedApp(ShiftHome(controller: controller, permissions: const GrantedPermissions(), roadApi: roadApi), branded: true),
    );
    await tester.pumpAndSettle();
    await tester.tap(text('Bus 2'));
    await tester.pumpAndSettle();
  }

  /// From the road screen at a stop to the shift details.
  Future<void> openDetails(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('road-shift-details')));
    await tester.pumpAndSettle();
  }

  testWidgets('no trip: no "End this trip"', (tester) async {
    await startShift(tester);
    expect(find.byKey(const Key('end-trip')), findsNothing);
  });

  testWidgets('on the way: "ends here", a reason, riders are told; the trip goes away', (tester) async {
    roadApi.tripNow = demoTrip(reached: 3, standing: true);
    await startShift(tester);
    await openDetails(tester);
    expect(text('The trip ends where the bus is now'), findsOneWidget);

    await tester.tap(find.byKey(const Key('end-trip')));
    await tester.pumpAndSettle();
    expect(text('End this trip here?'), findsOneWidget);
    expect(text("Riders who follow this trip are told that the bus won't come."), findsOneWidget);
    await tester.tap(find.byKey(const Key('end-trip-reason-breakdown')));
    await tester.pump();
    roadApi.tripNow = null; // the engine has ended it
    await tester.tap(find.byKey(const Key('end-trip-confirm')));
    await tester.pumpAndSettle();
    expect(shiftApi.tripsEnded, [(roadTripId, 'breakdown')]);
    expect(text('The trip ended here. Riders who follow it are told.'), findsOneWidget);
    expect(find.byKey(const Key('end-trip')), findsNothing);
  });

  testWidgets('before departure: "won\'t run", no reason needed; back changes nothing', (tester) async {
    roadApi
      ..tripNow = demoTrip(reached: 0, status: 'planned')
      ..tripStatus = 'due';
    shiftApi.endTripStatus = 'cancelled';
    await startShift(tester);
    expect(text("Before departure: the trip won't run"), findsOneWidget);

    await tester.tap(find.byKey(const Key('end-trip')));
    await tester.pumpAndSettle();
    expect(text('Cancel this trip?'), findsOneWidget);
    await tester.tap(find.byKey(const Key('end-trip-back')));
    await tester.pumpAndSettle();
    expect(shiftApi.tripsEnded, isEmpty);

    await tester.tap(find.byKey(const Key('end-trip')));
    await tester.pumpAndSettle();
    // A reason chosen and chosen again is no reason.
    await tester.tap(find.byKey(const Key('end-trip-reason-other')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('end-trip-reason-other')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('end-trip-confirm')));
    await tester.pumpAndSettle();
    expect(shiftApi.tripsEnded, [(roadTripId, null)]);
    expect(text("The trip won't run. Riders who follow it are told."), findsOneWidget);
  });

  testWidgets('a trip only the office may end: says so, calmly', (tester) async {
    roadApi
      ..tripNow = demoTrip(reached: 0, status: 'planned')
      ..tripStatus = 'due';
    await startShift(tester);
    shiftApi.failNext = const ShiftApiException(ShiftApiError.notAllowed);
    await tester.tap(find.byKey(const Key('end-trip')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('end-trip-confirm')));
    await tester.pumpAndSettle();
    expect(text('Only the office can end this trip. Please contact the office.'), findsOneWidget);
    expect(find.byKey(const Key('end-trip')), findsOneWidget);
  });

  testWidgets('details opened at a stop: once the bus drives, the row is held for the driver', (tester) async {
    roadApi.tripNow = demoTrip(reached: 3, standing: true);
    await startShift(tester);
    await openDetails(tester);
    roadApi.tripNow = demoTrip(reached: 3);
    await tester.pump(const Duration(seconds: 16));
    await tester.pumpAndSettle();
    // The code for assistants is held, too (server#35).
    for (final row in ['end-trip', 'join-code']) {
      expect(find.descendant(of: find.byKey(Key(row)), matching: text('Available when the bus has stopped.')), findsOneWidget, reason: row);
    }
    await tester.tap(find.byKey(const Key('end-trip')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('end-trip-confirm')), findsNothing);
  });

  testWidgets('the trip starts while the dialog says "won\'t run": nothing is ended', (tester) async {
    roadApi
      ..tripNow = demoTrip(reached: 0, status: 'planned')
      ..tripStatus = 'due';
    await startShift(tester);
    await tester.tap(find.byKey(const Key('end-trip')));
    await tester.pumpAndSettle();
    roadApi
      ..tripNow = demoTrip(reached: 1, standing: true)
      ..tripStatus = 'running';
    await tester.pump(const Duration(seconds: 16));
    await tester.tap(find.byKey(const Key('end-trip-confirm')));
    await tester.pumpAndSettle();
    expect(shiftApi.tripsEnded, isEmpty);
    expect(text('The trip has changed. Please look again.'), findsOneWidget);
  });

  testWidgets('at the final stop: complete; a slow poll does not bring the trip back', (tester) async {
    roadApi.tripNow = demoTrip(reached: 5, standing: true);
    shiftApi.endTripStatus = 'completed';
    await startShift(tester);
    await openDetails(tester);
    await tester.tap(find.byKey(const Key('end-trip')));
    await tester.pumpAndSettle();
    // The engine has not reloaded yet: it still reports the trip.
    await tester.tap(find.byKey(const Key('end-trip-confirm')));
    await tester.pumpAndSettle();
    expect(text('The trip is complete.'), findsOneWidget);
    expect(find.byKey(const Key('end-trip')), findsNothing);
    expect(find.byKey(const Key('on-road')), findsNothing);
  });
}
