import 'dart:async';
import 'dart:convert';

import 'package:buspilot_vehicle/src/setup/setup_payload.dart';
import 'package:buspilot_vehicle/src/setup/setup_screen.dart';
import 'package:buspilot_vehicle/src/setup/setup_store.dart';
import 'package:buspilot_vehicle/src/shift/shift_controller.dart';
import 'package:buspilot_vehicle/src/shift/shift_home.dart';
import 'package:buspilot_vehicle/src/shift/shift_models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../helpers/localized_app.dart';
import '../helpers/shift_fakes.dart';

void main() {
  late FakeShiftApi api;
  late FakeTracking tracking;
  late ShiftController controller;
  String? scanned;

  setUp(() {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    api = FakeShiftApi();
    tracking = FakeTracking();
    scanned = null;
  });

  Future<void> pumpHome(WidgetTester tester, {Locale locale = const Locale('en'), SetupPayload setup = testSetup}) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    controller = ShiftController(api: api, store: SetupStore(), setup: setup, tracking: tracking, clock: () => DateTime(2026, 11, 30, 7));
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      localizedApp(
        ShiftHome(controller: controller, permissions: const GrantedPermissions(), scan: (_) async => scanned),
        locale: locale,
        branded: true,
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('tells the splash once the first screen has loaded, not while loading', (tester) async {
    final gate = api.staffRoleGate = Completer<void>();
    controller = ShiftController(api: api, store: SetupStore(), setup: testSetup, tracking: tracking, clock: () => DateTime(2026, 11, 30, 7));
    addTearDown(controller.dispose);
    var ready = 0;
    await tester.pumpWidget(
      localizedApp(ShiftHome(controller: controller, permissions: const GrantedPermissions(), onReady: () => ready++), branded: true),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(controller.phase, ShiftPhase.loading);
    expect(ready, 0, reason: 'the splash goes on while it loads');
    expect(find.byType(CircularProgressIndicator), findsNothing, reason: 'a calm line instead of a spinner');
    expect(find.text('Loading…'), findsOneWidget);
    gate.complete();
    await tester.pumpAndSettle();
    expect(find.text('Join a driver'), findsOneWidget);
    expect(ready, 1);
    controller.notifyListeners();
    await tester.pumpAndSettle();
    expect(ready, 1, reason: 'only once');
  });

  testWidgets('sign-in with an email code', (tester) async {
    api.user = null;
    await pumpHome(tester);
    expect(find.text('Sakura'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'driver@example.org');
    await tester.pump();
    await tester.tap(find.text('Send code'));
    await tester.pumpAndSettle();
    expect(api.calls, ['sendCode driver@example.org']);
    await tester.enterText(find.byType(TextField), '123456');
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await tester.pumpAndSettle();
    expect(find.text('Join a driver'), findsOneWidget);
  });

  testWidgets('one vehicle, no plan: one tap starts the shift', (tester) async {
    api.vehicleList = [bus1];
    await pumpHome(tester);
    await tester.tap(find.text('Start the drive on Bus 1'));
    await tester.pumpAndSettle();
    expect(find.text('Bus 1'), findsOneWidget);
    expect(find.text('This phone shares the bus location.'), findsOneWidget);
    expect(tracking.running, isTrue);
  });

  testWidgets('check-in greets by name and marks the vehicle with its own tracker', (tester) async {
    final semantics = tester.ensureSemantics();
    api.displayName = 'Tanaka';
    api.vehicleList = [bus1, trackerBus];
    await pumpHome(tester);
    expect(find.text('Good morning, Tanaka'), findsOneWidget);
    expect(find.text('Mon, Nov 30'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('Has its own tracker')), findsOneWidget);
    semantics.dispose();
  });

  testWidgets("today's plan is shown first", (tester) async {
    api.plans = [PlannedShift(id: 'p1', startsAt: DateTime(2026, 11, 30, 7, 40), endsAt: DateTime(2026, 11, 30, 12), vehicle: bus2, note: 'Morning route A')];
    await pumpHome(tester);
    expect(find.text('Bus 2'), findsOneWidget);
    expect(find.text('7:40 AM–12:00 PM'), findsOneWidget);
    expect(find.text('Morning route A'), findsOneWidget);
    await tester.tap(find.text('Start the drive on Bus 2'));
    await tester.pumpAndSettle();
    expect(api.startCalls.single.plannedShiftId, 'p1');
  });

  testWidgets('takeover: asks, then takes over', (tester) async {
    api.startAnswers = [
      (_) => ShiftConflict(
        deviceInShift: false,
        openShift: OpenShift(id: 's0', vehicleName: 'Bus 2', startedAt: DateTime(2026, 11, 30, 7, 40), driverName: 'Tanaka'),
      ),
      (call) => ShiftStarted(testShift(device: call.deviceId)),
    ];
    await pumpHome(tester);
    await tester.tap(find.text('Bus 2'));
    await tester.pumpAndSettle();
    expect(find.text('Tanaka has been driving Bus 2 since 7:40 AM. Take over?'), findsOneWidget);
    await tester.tap(find.text('Take over'));
    await tester.pumpAndSettle();
    expect(api.startCalls.map((c) => c.takeover), [false, true]);
    expect(find.text('End the drive'), findsOneWidget);
  });

  testWidgets('takeover declined: nothing starts', (tester) async {
    api.startAnswers = [
      (_) => ShiftConflict(deviceInShift: true, openShift: OpenShift(id: 's0', vehicleName: 'Bus 1', startedAt: DateTime(2026, 11, 30, 6))),
    ];
    await pumpHome(tester);
    await tester.tap(find.text('Bus 2'));
    await tester.pumpAndSettle();
    expect(find.textContaining('another driver is still using this phone for Bus 1'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(api.startCalls, hasLength(1));
    expect(find.text('Join a driver'), findsOneWidget);
  });

  testWidgets('shift-start checklist, then the start', (tester) async {
    api.checklists = [alcoholCheck()];
    api.startAnswers = [
      (_) => const ChecklistsRequired(['c1']),
      (call) => ShiftStarted(testShift(device: call.deviceId)),
    ];
    await pumpHome(tester);
    await tester.tap(find.text('Bus 2'));
    await tester.pumpAndSettle();
    expect(find.text('Alcohol check'), findsOneWidget);
    final send = find.widgetWithText(FilledButton, 'Send');
    expect(tester.widget<FilledButton>(send).onPressed, isNull);
    await tester.tap(find.text('No'));
    await tester.enterText(find.byType(TextField), '0,00');
    await tester.pump();
    await tester.tap(send);
    await tester.pumpAndSettle();
    expect(api.submitted.single.$2, {'i1': false, 'i2': 0});
    // Shift-start checks run before the shift exists.
    expect(api.submitted.single.$3, isNull);
    expect(find.text('End the drive'), findsOneWidget);
  });

  testWidgets('a failed blocking item stops the start', (tester) async {
    api.checklists = [alcoholCheck()];
    api.startAnswers = [(_) => const ChecklistsRequired(['c1'])];
    api.onSubmit = (_, _) => const ChecklistResult(id: 'r1', passed: false, blockingFailed: true);
    await pumpHome(tester);
    await tester.tap(find.text('Bus 2'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Yes'));
    await tester.enterText(find.byType(TextField), '0.3');
    await tester.pump();
    expect(find.text('Noted. With this answer, the office will talk with you before you start.'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Send'));
    await tester.pumpAndSettle();
    expect(find.text('Please contact the office'), findsOneWidget);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(api.startCalls, hasLength(1));
    expect(tracking.log, isEmpty);
  });

  testWidgets('blocked by an earlier failed check', (tester) async {
    api.startAnswers = [(_) => const StartBlocked(['r0'])];
    await pumpHome(tester);
    await tester.tap(find.text('Bus 2'));
    await tester.pumpAndSettle();
    expect(find.text('Please contact the office'), findsOneWidget);
  });

  testWidgets('end shift runs the end checklist, then ends', (tester) async {
    api.checklists = [alcoholCheck(moment: ChecklistMoment.shiftEnd, id: 'c2')];
    api.vehicleList = [bus2];
    await pumpHome(tester);
    await tester.tap(find.text('Start the drive on Bus 2'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('End the drive'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'End the drive'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('No'));
    await tester.enterText(find.byType(TextField), '0');
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Send'));
    await tester.pumpAndSettle();
    expect(api.submitted.single.$3, shiftId);
    expect(api.ended, [shiftId]);
    expect(tracking.running, isFalse);
    expect(find.text('Join a driver'), findsOneWidget);
  });

  testWidgets('ended automatically: notice on the check-in screen', (tester) async {
    api.vehicleList = [bus2];
    await pumpHome(tester);
    await tester.tap(find.text('Start the drive on Bus 2'));
    await tester.pumpAndSettle();
    api.shifts[shiftId] = testShift(endedAt: DateTime(2026, 11, 30, 17, 40), how: EndedHow.automatic);
    await controller.checkShift();
    await tester.pumpAndSettle();
    expect(find.text('Your drive with Bus 2 ended automatically at 5:40 PM. This phone no longer shares the location.'), findsOneWidget);
    expect(tracking.running, isFalse);
  });

  testWidgets('set up for the old Traccar server: calm note to scan the code again', (tester) async {
    api.vehicleList = [bus1];
    await pumpHome(tester, setup: SetupPayload(
        supabaseUrl: testSetup.supabaseUrl,
        supabaseKey: testSetup.supabaseKey,
        traccarUrl: 'https://traccar.example.org:5055',
        operatorId: testSetup.operatorId,
        operatorName: testSetup.operatorName,
      ));
    expect(find.text('Buspilot has a new address for bus positions. Driving works as before. When it suits you, ask the office for the new setup QR code.'), findsOneWidget);
    // It still works until the old server is switched off.
    await tester.tap(find.text('Start the drive on Bus 1'));
    await tester.pumpAndSettle();
    expect(tracking.running, isTrue);
  });

  testWidgets('set up for the engine: no note', (tester) async {
    api.vehicleList = [bus1];
    await pumpHome(tester);
    expect(find.textContaining('new address'), findsNothing);
  });

  testWidgets('an assistant joins by scanning the driver\'s code', (tester) async {
    scanned = const JoinCode(shiftId).encode();
    await pumpHome(tester);
    await tester.tap(find.text('Join a driver'));
    await tester.pumpAndSettle();
    expect(find.text('Assistant'), findsOneWidget);
    expect(find.text('The driver\'s phone shares the bus location.'), findsOneWidget);
    expect(find.text('Stop riding along'), findsOneWidget);
    expect(tracking.log, isEmpty);
  });

  testWidgets('the driver shows the join code', (tester) async {
    api.vehicleList = [bus2];
    await pumpHome(tester);
    await tester.tap(find.text('Start the drive on Bus 2'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add an assistant'));
    await tester.pumpAndSettle();
    expect(find.text('Your assistant taps “Join a driver” in Buspilot Crew and scans this code. Their phone doesn\'t share the bus location.'), findsOneWidget);
  });

  testWidgets('check-in in Japanese', (tester) async {
    api.startAnswers = [
      (_) => ShiftConflict(
        deviceInShift: false,
        openShift: OpenShift(id: 's0', vehicleName: '2号車', startedAt: DateTime(2026, 11, 30, 7, 40), driverName: '田中'),
      ),
    ];
    api.vehicleList = [const Vehicle(id: 'v2', name: '2号車'), bus1];
    await pumpHome(tester, locale: const Locale('ja'));
    expect(find.text('運転手のバスに加わる'), findsOneWidget);
    await tester.tap(find.text('2号車'));
    await tester.pumpAndSettle();
    expect(find.text('2号車は7:40から田中さんが運行中です。引き継ぎますか？'), findsOneWidget);
  });

  group('setup screen', () {
    final code = jsonEncode({
      't': 'buspilot-setup',
      'v': 1,
      'supabaseUrl': 'https://abc.supabase.co',
      'supabaseKey': 'sb_publishable_x',
      'traccarUrl': 'https://engine.example.org/v1/positions',
      'operatorId': operatorId,
      'operatorName': 'Sakura',
    });

    Future<List<SetupPayload>> pumpSetup(WidgetTester tester, String? scan) async {
      final saved = <SetupPayload>[];
      await tester.pumpWidget(
        localizedApp(
          SetupScreen(allowHttp: false, onSetUp: (p) async => saved.add(p), onFixed: (_) async {}, onDedicated: () async {}, scan: (_) async => scan),
          branded: true,
        ),
      );
      await tester.tap(find.text('Scan QR code'));
      await tester.pumpAndSettle();
      return saved;
    }

    testWidgets('scan, choose a shared phone, confirm', (tester) async {
      final saved = await pumpSetup(tester, code);
      expect(find.text('This phone will be used for Sakura.'), findsOneWidget);
      await tester.tap(find.text('Shared phone'));
      await tester.pump();
      await tester.tap(find.text('Set up'));
      await tester.pumpAndSettle();
      expect(saved.single.operatorId, operatorId);
      expect(saved.single.phone, PhoneKind.shelf);
    });

    testWidgets('another QR code is refused', (tester) async {
      final saved = await pumpSetup(tester, 'https://example.org');
      expect(find.text('This is not the phone setup code. Please scan the code from your office.'), findsOneWidget);
      expect(saved, isEmpty);
    });
  });
}
