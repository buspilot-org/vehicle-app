import 'dart:async';
import 'dart:convert';

import 'package:buspilot_vehicle/src/setup/setup_payload.dart';
import 'package:buspilot_vehicle/src/setup/setup_screen.dart';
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
import '../helpers/ja_text.dart';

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
    final gate = api.staffSelfGate = Completer<void>();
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
    expect(findText('Loading…'), findsOneWidget);
    gate.complete();
    await tester.pumpAndSettle();
    expect(findText('Join a driver'), findsOneWidget);
    expect(ready, 1);
    controller.notifyListeners();
    await tester.pumpAndSettle();
    expect(ready, 1, reason: 'only once');
  });

  testWidgets('sign-in with an email code', (tester) async {
    api.user = null;
    await pumpHome(tester);
    // No operator name from the setup before sign-in (vehicle-app#108).
    expect(findText('Sakura'), findsNothing);
    await tester.enterText(find.byType(TextField), 'driver@example.org');
    await tester.pump();
    await tester.tap(findText('Send code'));
    await tester.pumpAndSettle();
    expect(api.calls, ['sendCode driver@example.org']);
    await tester.enterText(find.byType(TextField), '123456');
    await tester.pump();
    await tester.tap(findWidgetWithText(FilledButton, 'Sign in'));
    await tester.pumpAndSettle();
    expect(findText('Join a driver'), findsOneWidget);
  });

  testWidgets('one vehicle, no plan: one tap starts the shift', (tester) async {
    api.vehicleList = [bus1];
    await pumpHome(tester);
    await tester.tap(findText('Start the drive on Bus 1'));
    await tester.pumpAndSettle();
    expect(findText('Bus 1'), findsOneWidget);
    expect(findText('This device shares the bus location.'), findsOneWidget);
    expect(tracking.running, isTrue);

    // Without GPS (vehicle-app#303): said calmly, nothing to tap.
    tracking.rough = true;
    (tracking.changes as ChangeNotifier).notifyListeners();
    await tester.pump();
    expect(findText('This device shares the bus location.'), findsNothing);
    expect(findTextContaining('only rough right now'), findsOneWidget);
    expect(find.text('Fix'), findsNothing);
  });

  group('own name (server#202)', () {
    testWidgets('the first check-in asks, prefilled with the office\'s suggestion; saving goes on with the start', (tester) async {
      api
        ..displayName = null
        ..givenName = 'Tanaka'
        ..vehicleList = [bus1];
      await pumpHome(tester);
      await tester.tap(findText('Start the drive on Bus 1'));
      await tester.pumpAndSettle();
      expect(findText('Please enter your name'), findsOneWidget);
      expect(tester.widget<TextField>(find.byKey(const Key('own-name-field'))).controller!.text, 'Tanaka');
      await tester.enterText(find.byKey(const Key('own-name-field')), '  Tanaka   Ichiro ');
      await tester.tap(find.byKey(const Key('own-name-save')));
      await tester.pumpAndSettle();
      expect(api.savedNames, ['Tanaka Ichiro']);
      expect(controller.ownName, 'Tanaka Ichiro');
      expect(tracking.running, isTrue, reason: 'the start went on');
    });

    testWidgets('"Later" starts the drive without a name, and is not asked again until the next app start', (tester) async {
      api
        ..displayName = null
        ..vehicleList = [bus1];
      await pumpHome(tester);
      await tester.tap(findText('Start the drive on Bus 1'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('own-name-later')));
      await tester.pumpAndSettle();
      expect(api.savedNames, isEmpty);
      expect(tracking.running, isTrue);
      expect(controller.shouldAskName, isFalse);
    });

    testWidgets('a failed save says so calmly, and "Later" still starts the drive', (tester) async {
      api
        ..displayName = null
        ..vehicleList = [bus1];
      await pumpHome(tester);
      await tester.tap(findText('Start the drive on Bus 1'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('own-name-field')), 'Tanaka');
      await tester.pump();
      api.failNext = const ShiftApiException(ShiftApiError.network);
      await tester.tap(find.byKey(const Key('own-name-save')));
      await tester.pumpAndSettle();
      expect(findTextContaining('could not be saved'), findsOneWidget);
      await tester.tap(find.byKey(const Key('own-name-later')));
      await tester.pumpAndSettle();
      expect(tracking.running, isTrue);
    });

    Future<void> openAsk(WidgetTester tester) async {
      api
        ..displayName = null
        ..vehicleList = [bus1];
      await pumpHome(tester);
      await tester.tap(findText('Start the drive on Bus 1'));
      await tester.pumpAndSettle();
    }

    FilledButton saveButton(WidgetTester tester) => tester.widget<FilledButton>(find.byKey(const Key('own-name-save')));

    testWidgets('over 60 characters or empty: no save', (tester) async {
      await openAsk(tester);
      expect(saveButton(tester).onPressed, isNull, reason: 'empty');
      await tester.enterText(find.byKey(const Key('own-name-field')), 'x' * 61);
      await tester.pump();
      expect(saveButton(tester).onPressed, isNull);
      expect(findText('Please use at most 60 characters.'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('own-name-field')), 'x' * 60);
      await tester.pump();
      expect(saveButton(tester).onPressed, isNotNull);
    });

    testWidgets('says why the server refused the name', (tester) async {
      await openAsk(tester);
      await tester.enterText(find.byKey(const Key('own-name-field')), 'Tanaka');
      await tester.pump();
      api.failNext = const ShiftApiException(ShiftApiError.refused);
      await tester.tap(find.byKey(const Key('own-name-save')));
      await tester.pumpAndSettle();
      expect(findTextContaining('characters that cannot be used'), findsOneWidget);
      api.failNext = const ShiftApiException(ShiftApiError.notAllowed);
      await tester.tap(find.byKey(const Key('own-name-save')));
      await tester.pumpAndSettle();
      expect(findTextContaining('Please ask your office'), findsOneWidget, reason: 'not "try where the signal is better"');
      expect(api.savedNames, isEmpty);
    });

    testWidgets('no question with a name of one\'s own', (tester) async {
      api.vehicleList = [bus1];
      await pumpHome(tester);
      await tester.tap(findText('Start the drive on Bus 1'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('own-name-field')), findsNothing);
      expect(tracking.running, isTrue);
    });

    testWidgets('the menu changes it', (tester) async {
      await pumpHome(tester);
      await tester.tap(find.byTooltip('Menu'));
      await tester.pumpAndSettle();
      await tester.tap(findText('Your name'));
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(find.byKey(const Key('own-name-field'))).controller!.text, 'Aoki');
      await tester.enterText(find.byKey(const Key('own-name-field')), 'Aoki Hanako');
      await tester.tap(find.byKey(const Key('own-name-save')));
      await tester.pumpAndSettle();
      expect(api.savedNames, ['Aoki Hanako']);
      expect(findText('Good morning, Aoki Hanako'), findsOneWidget);
    });
  });

  testWidgets('check-in greets by name and marks the vehicle with its own tracker', (tester) async {
    final semantics = tester.ensureSemantics();
    api.displayName = 'Tanaka';
    api.vehicleList = [bus1, trackerBus];
    await pumpHome(tester);
    expect(findText('Good morning, Tanaka'), findsOneWidget);
    expect(findText('Mon, Nov 30'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('Has its own tracker')), findsOneWidget);
    semantics.dispose();
  });

  testWidgets("today's plan is shown first", (tester) async {
    api.plans = [PlannedShift(id: 'p1', startsAt: DateTime(2026, 11, 30, 7, 40), endsAt: DateTime(2026, 11, 30, 12), vehicle: bus2, note: 'Morning route A')];
    await pumpHome(tester);
    expect(findText('Bus 2'), findsOneWidget);
    expect(findText('7:40 AM–12:00 PM'), findsOneWidget);
    expect(findText('Morning route A'), findsOneWidget);
    await tester.tap(findText('Start the drive on Bus 2'));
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
    await tester.tap(findText('Bus 2'));
    await tester.pumpAndSettle();
    expect(findText('Tanaka has been driving Bus 2 since 7:40 AM. Take over?'), findsOneWidget);
    await tester.tap(findText('Take over'));
    await tester.pumpAndSettle();
    expect(api.startCalls.map((c) => c.takeover), [false, true]);
    expect(findText('End the drive'), findsOneWidget);
  });

  testWidgets('takeover declined: nothing starts', (tester) async {
    api.startAnswers = [
      (_) => ShiftConflict(deviceInShift: true, openShift: OpenShift(id: 's0', vehicleName: 'Bus 1', startedAt: DateTime(2026, 11, 30, 6))),
    ];
    await pumpHome(tester);
    await tester.tap(findText('Bus 2'));
    await tester.pumpAndSettle();
    expect(findTextContaining('another driver is still using this device for Bus 1'), findsOneWidget);
    await tester.tap(findText('Cancel'));
    await tester.pumpAndSettle();
    expect(api.startCalls, hasLength(1));
    expect(findText('Join a driver'), findsOneWidget);
  });

  testWidgets('shift-start checklist, then the start', (tester) async {
    api.checklists = [alcoholCheck()];
    api.startAnswers = [
      (_) => const ChecklistsRequired(['c1']),
      (call) => ShiftStarted(testShift(device: call.deviceId)),
    ];
    await pumpHome(tester);
    await tester.tap(findText('Bus 2'));
    await tester.pumpAndSettle();
    expect(findText('Alcohol check'), findsOneWidget);
    final send = findWidgetWithText(FilledButton, 'Send');
    expect(tester.widget<FilledButton>(send).onPressed, isNull);
    await tester.tap(findText('No'));
    await tester.enterText(find.byType(TextField), '0,00');
    await tester.pump();
    await tester.tap(send);
    await tester.pumpAndSettle();
    expect(api.submitted.single.$2, {'i1': false, 'i2': 0});
    // Shift-start checks run before the shift exists.
    expect(api.submitted.single.$3, isNull);
    expect(findText('End the drive'), findsOneWidget);
  });

  testWidgets('a failed blocking item stops the start', (tester) async {
    api.checklists = [alcoholCheck()];
    api.startAnswers = [(_) => const ChecklistsRequired(['c1'])];
    api.onSubmit = (_, _) => const ChecklistResult(id: 'r1', passed: false, blockingFailed: true);
    await pumpHome(tester);
    await tester.tap(findText('Bus 2'));
    await tester.pumpAndSettle();
    await tester.tap(findText('Yes'));
    await tester.enterText(find.byType(TextField), '0.3');
    await tester.pump();
    expect(findText('Noted. With this answer, the office will talk with you before you start.'), findsOneWidget);
    await tester.tap(findWidgetWithText(FilledButton, 'Send'));
    await tester.pumpAndSettle();
    expect(findText('Please contact the office'), findsOneWidget);
    await tester.tap(findText('OK'));
    await tester.pumpAndSettle();
    expect(api.startCalls, hasLength(1));
    expect(tracking.log, isEmpty);
  });

  testWidgets('blocked by an earlier failed check', (tester) async {
    api.startAnswers = [(_) => const StartBlocked(['r0'])];
    await pumpHome(tester);
    await tester.tap(findText('Bus 2'));
    await tester.pumpAndSettle();
    expect(findText('Please contact the office'), findsOneWidget);
  });

  testWidgets('end shift runs the end checklist, then ends', (tester) async {
    api.checklists = [alcoholCheck(moment: ChecklistMoment.shiftEnd, id: 'c2')];
    api.vehicleList = [bus2];
    await pumpHome(tester);
    await tester.tap(findText('Start the drive on Bus 2'));
    await tester.pumpAndSettle();
    await tester.tap(findText('End the drive'));
    await tester.pumpAndSettle();
    await tester.tap(findWidgetWithText(FilledButton, 'End the drive'));
    await tester.pumpAndSettle();
    await tester.tap(findText('No'));
    await tester.enterText(find.byType(TextField), '0');
    await tester.pump();
    await tester.tap(findWidgetWithText(FilledButton, 'Send'));
    await tester.pumpAndSettle();
    expect(api.submitted.single.$3, shiftId);
    expect(api.ended, [shiftId]);
    expect(tracking.running, isFalse);
    expect(findText('Join a driver'), findsOneWidget);
  });

  testWidgets('ended automatically: notice on the check-in screen', (tester) async {
    api.vehicleList = [bus2];
    await pumpHome(tester);
    await tester.tap(findText('Start the drive on Bus 2'));
    await tester.pumpAndSettle();
    api.shifts[shiftId] = testShift(endedAt: DateTime(2026, 11, 30, 17, 40), how: EndedHow.automatic);
    await controller.checkShift();
    await tester.pumpAndSettle();
    expect(findText('Your drive with Bus 2 ended automatically at 5:40 PM. This device no longer shares the location.'), findsOneWidget);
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
    expect(findText('Buspilot has a new address for bus positions. Driving works as before. When it suits you, ask the office for the new setup QR code.'), findsOneWidget);
    // It still works until the old server is switched off.
    await tester.tap(findText('Start the drive on Bus 1'));
    await tester.pumpAndSettle();
    expect(tracking.running, isTrue);
  });

  testWidgets('set up for the engine: no note', (tester) async {
    api.vehicleList = [bus1];
    await pumpHome(tester);
    expect(findTextContaining('new address'), findsNothing);
  });

  testWidgets('an assistant joins by scanning the driver\'s code', (tester) async {
    scanned = const JoinCode(shiftId, joinCodeText).encode();
    await pumpHome(tester);
    await tester.tap(findText('Join a driver'));
    await tester.pumpAndSettle();
    await tester.tap(findText('Scan the driver\'s code'));
    await tester.pumpAndSettle();
    expect(api.joins, [(shiftId, joinCodeText)]);
    expect(findText('Assistant'), findsOneWidget);
    expect(findText('The driver\'s device shares the bus location.'), findsOneWidget);
    expect(findText('Stop riding along'), findsOneWidget);
    expect(tracking.log, isEmpty);
  });

  testWidgets('the driver shows the join code', (tester) async {
    api.vehicleList = [bus2];
    await pumpHome(tester);
    await tester.tap(findText('Start the drive on Bus 2'));
    await tester.pumpAndSettle();
    await tester.tap(findText('Add an assistant'));
    await tester.pumpAndSettle();
    expect(findText('Your assistant opens “Join a driver” in Buspilot Crew and scans this code. Their device doesn\'t share the bus location.'), findsOneWidget);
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
    expect(findText('運転手のバスに加わる'), findsOneWidget);
    await tester.tap(findText('2号車'));
    await tester.pumpAndSettle();
    expect(findText('2号車は7:40から田中さんが運行中です。引き継ぎますか？'), findsOneWidget);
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
          SetupScreen(service: null, allowHttp: false, onSetUp: (p) async => saved.add(p), onFixed: (_) async {}, onDedicated: () async {}, scan: (_) async => scan),
          branded: true,
        ),
      );
      await tester.tap(findText('Scan QR code'));
      await tester.pumpAndSettle();
      return saved;
    }

    testWidgets('scan, choose a shared phone, confirm', (tester) async {
      final saved = await pumpSetup(tester, code);
      expect(findText('This device will be used for Sakura.'), findsOneWidget);
      await tester.tap(findText('Shared device'));
      await tester.pump();
      await tester.tap(findText('Set up'));
      await tester.pumpAndSettle();
      expect(saved.single.operatorId, operatorId);
      expect(saved.single.phone, PhoneKind.shelf);
    });

    testWidgets('another QR code is refused', (tester) async {
      final saved = await pumpSetup(tester, 'https://example.org');
      expect(findText('This is not the device setup code. Please scan the code from your office.'), findsOneWidget);
      expect(saved, isEmpty);
    });
  });

  testWidgets('two night shifts in a row: the date tells them apart (vehicle-app#195)', (tester) async {
    PlannedShift night(String id, DateTime day) =>
        PlannedShift(id: id, startsAt: day.add(const Duration(minutes: 30)), endsAt: day.add(const Duration(hours: 4)), vehicle: bus2);
    api.plans = [night('p1', DateTime(2026, 11, 30)), night('p2', DateTime(2026, 12, 1))];
    await pumpHome(tester);
    expect(find.textContaining('Dec 1 ', findRichText: true), findsOneWidget);
    expect(find.textContaining('Nov 30 ', findRichText: true), findsNothing);
    expect(findText('Today'), findsOneWidget);
  });
}
