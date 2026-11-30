import 'package:buspilot_vehicle/src/setup/setup_store.dart';
import 'package:buspilot_vehicle/src/shift/shift_api.dart';
import 'package:buspilot_vehicle/src/shift/shift_controller.dart';
import 'package:buspilot_vehicle/src/shift/shift_home.dart';
import 'package:buspilot_vehicle/src/shift/shift_models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../helpers/localized_app.dart';
import '../helpers/shift_fakes.dart';

/// Help when the driver picked the wrong bus (vehicle-app#43).
void main() {
  final now = DateTime(2026, 11, 30, 7);
  const bus4 = Vehicle(id: 'v4', name: 'Bus 4');
  TripsToday tripsOn(String id, String name, {int unassigned = 0, bool inShift = false, bool canDrive = true}) => TripsToday(
    vehicles: [VehicleTrips(vehicleId: id, vehicleName: name, trips: 3, nextStart: DateTime(2026, 11, 30, 7, 30), inShift: inShift, canDrive: canDrive)],
    unassignedTrips: unassigned,
  );
  PlannedShift planOn(Vehicle v, {DateTime? endsAt}) =>
      PlannedShift(id: 'p1', startsAt: DateTime(2026, 11, 30, 7, 40), endsAt: endsAt ?? DateTime(2026, 11, 30, 12), vehicle: v);

  group('suggestBus', () {
    BusSuggestion? suggest({Vehicle chosen = bus2, List<PlannedShift> plans = const [], TripsToday? today}) =>
        suggestBus(chosen: chosen, pickable: const [bus1, bus2, trackerBus], plans: plans, today: today, now: now);

    test("today's trips on another bus the person may pick", () {
      final s = suggest(today: tripsOn('v1', 'Bus 1'));
      expect(s?.vehicle.id, 'v1');
      expect(s?.reason, BusSuggestionReason.trips);
    });
    test('no question when the chosen bus has trips, or trips may run on any bus', () {
      expect(suggest(chosen: bus1, today: tripsOn('v1', 'Bus 1')), isNull);
      expect(suggest(today: tripsOn('v1', 'Bus 1', unassigned: 1)), isNull);
    });
    test('not a bus somebody else drives, one the person may not drive, or one not in their list', () {
      expect(suggest(today: tripsOn('v1', 'Bus 1', inShift: true)), isNull);
      expect(suggest(today: tripsOn('v1', 'Bus 1', canDrive: false)), isNull);
      expect(suggest(today: tripsOn(bus4.id, bus4.name)), isNull);
    });
    test('trips unknown (offline): no question', () {
      expect(suggest(), isNull);
    });
    test('the plan decides when there is one', () {
      final s = suggest(plans: [planOn(bus1)], today: tripsOn('v3', 'Bus 3'));
      expect((s?.vehicle.id, s?.reason, s?.plannedShiftId), ('v1', BusSuggestionReason.plan, 'p1'));
      expect(suggest(chosen: bus1, plans: [planOn(bus1)], today: tripsOn('v2', 'Bus 2')), isNull);
    });
    test('several buses with trips: the app cannot know which one, so no question', () {
      final today = TripsToday(vehicles: [
        VehicleTrips(vehicleId: 'v1', vehicleName: 'Bus 1', trips: 2, nextStart: DateTime(2026, 11, 30, 7)),
        VehicleTrips(vehicleId: 'v3', vehicleName: 'Bus 3', trips: 2, nextStart: DateTime(2026, 11, 30, 9)),
      ]);
      expect(suggest(today: today), isNull);
    });
    test('the plan the person tapped: no question', () {
      expect(
        suggestBus(chosen: bus2, pickable: const [bus1, bus2], plans: [planOn(bus1)], today: null, now: now, chosenPlanId: 'p2'),
        isNull,
      );
    });
    test('a plan that is over does not count', () {
      expect(suggest(plans: [planOn(bus1, endsAt: DateTime(2026, 11, 30, 6))]), isNull);
    });
  });

  late FakeShiftApi api;
  late FakeTracking tracking;
  late ShiftController controller;

  setUp(() {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    api = FakeShiftApi();
    tracking = FakeTracking();
  });

  Future<void> pumpHome(WidgetTester tester, {Locale locale = const Locale('en')}) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    controller = ShiftController(api: api, store: SetupStore(), setup: testSetup, tracking: tracking, clock: () => now);
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      localizedApp(ShiftHome(controller: controller, permissions: const GrantedPermissions()), locale: locale, branded: true),
    );
    await tester.pumpAndSettle();
  }

  group('before the checks', () {
    testWidgets("asks when today's trips are on another bus; driving that bus starts it", (tester) async {
      api.today = tripsOn('v1', 'Bus 1');
      await pumpHome(tester);
      await tester.tap(find.text('Bus 2'));
      await tester.pumpAndSettle();
      expect(find.text("Today's trips are on Bus 1. Drive Bus 1?"), findsOneWidget);
      expect(find.text("Using Bus 2 today, for example as a spare bus? Then keep it; that's fine."), findsOneWidget);
      expect(api.startCalls, isEmpty, reason: 'asked before anything starts');
      await tester.tap(find.text('Drive Bus 1'));
      await tester.pumpAndSettle();
      expect(api.startCalls.single.vehicleId, 'v1');
      expect(controller.shift?.vehicleName, 'Bus 1');
    });

    testWidgets('keeping the chosen bus is fine', (tester) async {
      api.today = tripsOn('v1', 'Bus 1');
      await pumpHome(tester);
      await tester.tap(find.text('Bus 2'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Keep Bus 2'));
      await tester.pumpAndSettle();
      expect(api.startCalls.single.vehicleId, 'v2');
    });

    testWidgets('going back starts nothing', (tester) async {
      api.today = tripsOn('v1', 'Bus 1');
      await pumpHome(tester);
      await tester.tap(find.text('Bus 2'));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(find.text('Keep Bus 2'), findsNothing);
      expect(api.startCalls, isEmpty);
    });

    testWidgets("today's plan on another bus: the plan goes with the start", (tester) async {
      api.plans = [planOn(bus2)];
      await pumpHome(tester);
      await tester.tap(find.text('Bus 1'));
      await tester.pumpAndSettle();
      expect(find.text("Today's plan is Bus 2. Drive Bus 2?"), findsOneWidget);
      expect(api.tripsTodayCalls, 0, reason: 'the plan alone decides');
      await tester.tap(find.text('Drive Bus 2'));
      await tester.pumpAndSettle();
      expect((api.startCalls.single.vehicleId, api.startCalls.single.plannedShiftId), ('v2', 'p1'));
    });

    testWidgets('keeping the bus still follows the plan', (tester) async {
      api.plans = [planOn(bus2)];
      await pumpHome(tester);
      await tester.tap(find.text('Bus 1'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Keep Bus 1'));
      await tester.pumpAndSettle();
      expect((api.startCalls.single.vehicleId, api.startCalls.single.plannedShiftId), ('v1', 'p1'));
    });

    testWidgets('the Start button of the plan card never asks', (tester) async {
      api.plans = [planOn(bus2)];
      api.today = tripsOn('v1', 'Bus 1');
      await pumpHome(tester);
      await tester.tap(find.text('Start the drive on Bus 2'));
      await tester.pumpAndSettle();
      expect(api.tripsTodayCalls, 0);
      expect((api.startCalls.single.vehicleId, api.startCalls.single.plannedShiftId), ('v2', 'p1'));
    });

    testWidgets('no question when the trips cannot be loaded', (tester) async {
      api.today = null;
      await pumpHome(tester);
      await tester.tap(find.text('Bus 2'));
      await tester.pumpAndSettle();
      expect(api.startCalls.single.vehicleId, 'v2');
    });

    testWidgets('in Japanese', (tester) async {
      api.vehicleList = [const Vehicle(id: 'v1', name: '1号車'), const Vehicle(id: 'v2', name: '2号車')];
      api.today = tripsOn('v1', '1号車');
      await pumpHome(tester, locale: const Locale('ja'));
      await tester.tap(find.text('2号車'));
      await tester.pumpAndSettle();
      expect(find.text('今日の便は1号車です。1号車で運転しますか？'), findsOneWidget);
      expect(find.text('1号車で運転する'), findsOneWidget);
      expect(find.text('2号車のままにする'), findsOneWidget);
    });
  });

  group('Change bus during the drive', () {
    Future<void> startOnBus2(WidgetTester tester) async {
      await pumpHome(tester);
      await tester.tap(find.text('Bus 2'));
      await tester.pumpAndSettle();
      expect(controller.shift?.vehicleId, 'v2');
      // The phone check after the start (not offered in these tests).
      controller.takeCheckPending();
    }

    testWidgets('moves the drive to another bus; the phone keeps sharing the location', (tester) async {
      await startOnBus2(tester);
      api.today = tripsOn('v1', 'Bus 1');
      await tester.tap(find.text('Change bus'));
      await tester.pumpAndSettle();
      expect(find.text('Choose the bus you drive now. The drive goes on, and your alcohol check still counts. If this bus has its own check, it comes next.'), findsOneWidget);
      expect(find.byKey(const Key('change-to-v2')), findsNothing, reason: 'not the bus it is on');
      expect(find.text("Today's trips"), findsOneWidget);
      await tester.tap(find.byKey(const Key('change-to-v1')));
      await tester.pumpAndSettle();
      final call = api.changeCalls.single;
      expect((call.shiftId, call.vehicleId, call.deviceId, call.takeover), (shiftId, 'v1', controller.shift?.trackingDeviceId, false));
      expect(find.text('You are on Bus 1 now.'), findsOneWidget);
      expect(find.text('Change bus'), findsOneWidget, reason: "back on Today's drive");
      expect(controller.shift?.vehicleName, 'Bus 1');
      expect(controller.shift?.id, shiftId, reason: 'the same drive');
      expect(api.ended, isEmpty);
      expect(tracking.running, isTrue);
      expect(controller.checkPending, isFalse, reason: 'the phone check is not opened again');
    });

    testWidgets('to a bus with its own tracker: this phone stops sharing', (tester) async {
      api.vehicleList = [bus1, bus2, trackerBus];
      await startOnBus2(tester);
      await tester.tap(find.text('Change bus'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('change-to-v3')));
      await tester.pumpAndSettle();
      expect(api.changeCalls.single.deviceId, isNull);
      expect(tracking.running, isFalse);
      expect(find.text('This bus shares its location with its own device. This phone does not.'), findsOneWidget);
    });

    testWidgets('from a bus with its own tracker to one without: this phone starts sharing', (tester) async {
      api.vehicleList = [bus1, bus2, trackerBus];
      await pumpHome(tester);
      await tester.tap(find.text('Bus 3'));
      await tester.pumpAndSettle();
      controller.takeCheckPending();
      expect(tracking.running, isFalse);
      await tester.tap(find.text('Change bus'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('change-to-v1')));
      await tester.pumpAndSettle();
      expect(api.changeCalls.single.deviceId, isNotNull);
      expect(controller.shift?.trackingDeviceId, api.changeCalls.single.deviceId);
      expect(tracking.running, isTrue);
    });

    testWidgets('a lost race is tried once more', (tester) async {
      await startOnBus2(tester);
      api.changeAnswers = [
        (_) => const ShiftConflict(deviceInShift: false),
        (c) => ShiftStarted(testShift(vehicleId: c.vehicleId, name: 'Bus 1', device: c.deviceId)),
      ];
      await tester.tap(find.text('Change bus'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('change-to-v1')));
      await tester.pumpAndSettle();
      expect(api.changeCalls, hasLength(2));
      expect(controller.shift?.vehicleName, 'Bus 1');
    });

    testWidgets('the screen closes when the drive ended meanwhile', (tester) async {
      await startOnBus2(tester);
      await tester.tap(find.text('Change bus'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('change-to-v1')), findsOneWidget);
      await api.endShift(shiftId);
      await controller.checkShift();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('change-to-v1')), findsNothing);
      expect(find.text('Join a driver'), findsOneWidget);
    });

    testWidgets('a bus in another shift: asks before taking it over', (tester) async {
      await startOnBus2(tester);
      api.changeAnswers = [
        (_) => ShiftConflict(
          deviceInShift: false,
          openShift: OpenShift(id: 'other', vehicleName: 'Bus 1', startedAt: DateTime(2026, 11, 30, 6, 50), driverName: 'Ito'),
        ),
        (c) => ShiftStarted(testShift(vehicleId: c.vehicleId, name: 'Bus 1', device: c.deviceId)),
      ];
      await tester.tap(find.text('Change bus'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('change-to-v1')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Ito'), findsOneWidget);
      await tester.tap(find.text('Take over'));
      await tester.pumpAndSettle();
      expect(api.changeCalls.map((c) => c.takeover), [false, true]);
      expect(controller.shift?.vehicleName, 'Bus 1');
    });

    testWidgets("the new bus's own check is asked, then the change goes through", (tester) async {
      await startOnBus2(tester);
      api.checklists = [
        const Checklist(
          id: 'insp',
          name: {'en': 'Bus 1 inspection'},
          moment: ChecklistMoment.shiftStart,
          items: [ChecklistItem(id: 't1', label: {'en': 'Tyres fine'}, kind: ItemKind.yesNo, expected: true)],
        ),
      ];
      api.changeAnswers = [
        (_) => const ChecklistsRequired(['insp']),
        (c) => ShiftStarted(testShift(vehicleId: c.vehicleId, name: 'Bus 1', device: c.deviceId)),
      ];
      await tester.tap(find.text('Change bus'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('change-to-v1')));
      await tester.pumpAndSettle();
      expect(find.text('Bus 1 inspection'), findsOneWidget);
      await tester.tap(find.text('Yes'));
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Send'));
      await tester.pumpAndSettle();
      expect(api.submitted.single.$1, 'insp');
      expect(api.submitted.single.$3, isNull, reason: 'run before the change, like before a start');
      expect(api.changeCalls, hasLength(2));
      expect(controller.shift?.vehicleName, 'Bus 1');
    });

    testWidgets('an assistant has no "Change bus"', (tester) async {
      api.open = MyShift(testShift(device: 'bpv-otherphone000000000000000000000000'), CrewRole.assistant);
      api.shifts[shiftId] = api.open!.shift;
      api.crew[shiftId] = CrewRole.assistant;
      await pumpHome(tester);
      expect(find.text('Bus 2'), findsOneWidget);
      expect(find.text('Change bus'), findsNothing);
    });
  });
}
