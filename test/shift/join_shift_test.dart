import 'dart:async';

import 'package:buspilot_vehicle/src/setup/setup_store.dart';
import 'package:buspilot_vehicle/src/shift/shift_api.dart';
import 'package:buspilot_vehicle/src/shift/shift_controller.dart';
import 'package:buspilot_vehicle/src/shift/shift_home.dart';
import 'package:buspilot_vehicle/src/shift/shift_models.dart';
import 'package:buspilot_vehicle/src/shift/shift_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../helpers/ja_text.dart';
import '../helpers/localized_app.dart';
import '../helpers/road_fakes.dart';
import '../helpers/shift_fakes.dart';

/// Joining a driver's shift by its bus, and the driver's view of it
/// (server#35).
void main() {
  late FakeShiftApi api;
  late FakeRoadApi roadApi;
  late FakeTracking tracking;
  late ShiftController controller;
  String? scanned;

  const tanaka = JoinableShift(shiftId: shiftId, vehicleName: 'Bus 2', driverName: 'Tanaka');
  const noName = JoinableShift(shiftId: 's9', vehicleName: 'Bus 9');
  const sato = ShiftAssistant(userId: 'u7', name: 'Sato');
  const nameless = ShiftAssistant(userId: 'u8');

  setUp(() {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    api = FakeShiftApi()..joinable = const [tanaka, noName];
    roadApi = FakeRoadApi();
    tracking = FakeTracking();
    scanned = null;
  });

  Future<void> pumpHome(WidgetTester tester, {Locale locale = const Locale('en')}) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    controller = ShiftController(api: api, store: SetupStore(), setup: testSetup, tracking: tracking, clock: () => DateTime(2026, 11, 30, 7, 40));
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      localizedApp(
        ShiftHome(controller: controller, permissions: const GrantedPermissions(), roadApi: roadApi, scan: (_) async => scanned),
        locale: locale,
        branded: true,
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tapText(WidgetTester tester, String s) async {
    await tester.ensureVisible(findText(s));
    await tester.tap(findText(s));
    await tester.pumpAndSettle();
  }

  Future<void> tapKey(WidgetTester tester, String key) async {
    await tester.ensureVisible(find.byKey(Key(key)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key(key)));
    await tester.pumpAndSettle();
  }

  Future<void> drive(WidgetTester tester) => tapText(tester, 'Bus 2');

  group('the assistant', () {
    testWidgets('picks the bus and joins, without the driver\'s device', (tester) async {
      await pumpHome(tester);
      await tapText(tester, 'Join a driver');
      expect(findText('Driver: Tanaka'), findsOneWidget);
      expect(findText('Bus 9'), findsOneWidget);
      expect(findTextContaining('Driver:'), findsOneWidget, reason: 'no name set: only the bus');

      await tapKey(tester, 'join-$shiftId');
      expect(findText('Join Bus 2?'), findsOneWidget);
      expect(api.joins, isEmpty);
      await tapKey(tester, 'join-confirm');
      expect(api.joins, [(shiftId, null)]);
      expect(controller.crewRole, CrewRole.assistant);
      expect(findText('Stop riding along'), findsOneWidget, reason: 'the list has closed');
      expect(tracking.log, isEmpty);
      // The driver's rows are not theirs.
      expect(find.byKey(const Key('join-code')), findsNothing);
      expect(find.byKey(const Key('assistants')), findsNothing);
      expect(api.assistantsCalls, 0);
      expect(controller.startInProgress, isFalse);
    });

    testWidgets('changes their mind', (tester) async {
      await pumpHome(tester);
      await tapText(tester, 'Join a driver');
      await tapKey(tester, 'join-$shiftId');
      await tapText(tester, 'Cancel');
      expect(api.joins, isEmpty);
      expect(controller.startInProgress, isFalse);
      expect(findText('Driver: Tanaka'), findsOneWidget);
    });

    testWidgets('the shift ended meanwhile: says so and reads the list again', (tester) async {
      await pumpHome(tester);
      await tapText(tester, 'Join a driver');
      await tapKey(tester, 'join-$shiftId');
      api
        ..failNext = const ShiftApiException(ShiftApiError.refused, 'the shift has ended')
        ..joinable = const [noName];
      await tapKey(tester, 'join-confirm');
      expect(findText('This drive has ended.'), findsOneWidget);
      expect(find.byKey(const Key('join-$shiftId')), findsNothing);
      expect(findText('Bus 9'), findsOneWidget);
    });

    testWidgets('taken off while the list was open: the code is needed', (tester) async {
      await pumpHome(tester);
      await tapText(tester, 'Join a driver');
      await tapKey(tester, 'join-$shiftId');
      api.failNext = const ShiftApiException(ShiftApiError.notAllowed);
      await tapKey(tester, 'join-confirm');
      expect(findText('To join this bus, please scan the code on the driver\'s device.'), findsOneWidget);
    });

    testWidgets('no running shift; pulled down, the list is read again', (tester) async {
      api.joinable = const [];
      await pumpHome(tester);
      await tapText(tester, 'Join a driver');
      expect(find.byKey(const Key('join-none')), findsOneWidget);
      expect(findText('Scan the driver\'s code'), findsOneWidget);
      api.joinable = const [tanaka];
      await tester.fling(find.byKey(const Key('join-none')), const Offset(0, 400), 1000);
      await tester.pumpAndSettle();
      expect(findText('Driver: Tanaka'), findsOneWidget);
    });

    testWidgets('read again when the app comes back to the front', (tester) async {
      api.joinable = const [];
      await pumpHome(tester);
      await tapText(tester, 'Join a driver');
      api.joinable = const [tanaka];
      for (final s in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused, AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) {
        tester.binding.handleAppLifecycleStateChanged(s);
      }
      await tester.pumpAndSettle();
      expect(findText('Driver: Tanaka'), findsOneWidget);
    });

    testWidgets('no connection: calm, with a retry', (tester) async {
      await pumpHome(tester);
      api.offline = true;
      await tapText(tester, 'Join a driver');
      expect(findText('Try again'), findsOneWidget);
      api.offline = false;
      await tapText(tester, 'Try again');
      expect(findText('Driver: Tanaka'), findsOneWidget);
      expect(findText('Try again'), findsNothing);
    });

    testWidgets('an old code on the driver\'s device', (tester) async {
      scanned = const JoinCode(shiftId, joinCodeText).encode();
      await pumpHome(tester);
      await tapText(tester, 'Join a driver');
      api.failNext = const ShiftApiException(ShiftApiError.refused, 'not the code of this shift');
      await tapText(tester, 'Scan the driver\'s code');
      expect(findText('This code can no longer be used. If you are still on the bus, please ask the driver to show the code again.'), findsOneWidget);
      expect(controller.phase, ShiftPhase.checkIn);
    });

    testWidgets('signed out meanwhile (a shared phone): the page and its dialog close', (tester) async {
      await pumpHome(tester);
      await tapText(tester, 'Join a driver');
      await tapKey(tester, 'join-$shiftId');
      await controller.signOut();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('join-confirm')), findsNothing);
      expect(findText('Driver: Tanaka'), findsNothing);
      expect(controller.phase, ShiftPhase.signedOut);
    });

    testWidgets('taken off by the driver: the shift is gone, said calmly', (tester) async {
      await pumpHome(tester);
      await tapText(tester, 'Join a driver');
      await tapKey(tester, 'join-$shiftId');
      await tapKey(tester, 'join-confirm');
      // The server shows them neither the shift nor their crew row.
      api.shifts.clear();
      await controller.checkShift();
      await tester.pumpAndSettle();
      expect(controller.phase, ShiftPhase.checkIn);
      expect(findText('You are no longer on the drive of Bus 2.'), findsOneWidget);
    });

    testWidgets('taken off while Crew was closed: the same line at the next start', (tester) async {
      await pumpHome(tester);
      await tapText(tester, 'Join a driver');
      await tapKey(tester, 'join-$shiftId');
      await tapKey(tester, 'join-confirm');
      api.shifts.clear();
      await tester.pumpWidget(const SizedBox());
      await pumpHome(tester);
      expect(controller.phase, ShiftPhase.checkIn);
      expect(findText('You are no longer on the drive of Bus 2.'), findsOneWidget);
    });

    testWidgets('a slow list after a refusal does not hold up another choice', (tester) async {
      await pumpHome(tester);
      await tapText(tester, 'Join a driver');
      await tapKey(tester, 'join-$shiftId');
      api
        ..failNext = const ShiftApiException(ShiftApiError.refused, 'the shift has ended')
        ..joinableGate = Completer<void>();
      await tapKey(tester, 'join-confirm');
      expect(controller.startInProgress, isFalse);
      await tapKey(tester, 'join-s9');
      expect(findText('Join Bus 9?'), findsOneWidget);
      api.joinableGate!.complete();
      await tester.pumpAndSettle();
    });

    testWidgets('in Japanese', (tester) async {
      api.joinable = const [JoinableShift(shiftId: shiftId, vehicleName: '2号車', driverName: '田中')];
      await pumpHome(tester, locale: const Locale('ja'));
      await tapText(tester, '運転手のバスに加わる');
      expect(findText('運転手：田中さん'), findsOneWidget);
      await tapKey(tester, 'join-$shiftId');
      expect(findText('2号車に加わりますか？'), findsOneWidget);
    });
  });

  group('the driver', () {
    testWidgets('sees who joined, without a pop-up, and takes one off', (tester) async {
      await pumpHome(tester);
      await drive(tester);
      expect(find.byKey(const Key('assistants')), findsNothing);
      api.riding = const [sato, nameless];
      await controller.checkShift();
      await tester.pumpAndSettle();
      expect(find.byType(SnackBar), findsNothing);
      expect(find.byType(AlertDialog), findsNothing);
      expect(findText('Assistants: 2'), findsOneWidget);
      expect(findText('Sato, Assistant'), findsOneWidget);

      await tapKey(tester, 'assistants');
      await tapKey(tester, 'assistant-remove-u7');
      expect(findText('Remove Sato from this drive?'), findsOneWidget);
      await tapText(tester, 'Cancel');
      expect(api.removed, isEmpty);
      await tapKey(tester, 'assistant-remove-u7');
      await tapKey(tester, 'assistant-remove-confirm');
      expect(api.removed, ['u7']);
      expect(findText('Sato'), findsNothing);
      expect(find.byKey(const Key('assistant-remove-u8')), findsOneWidget);
    });

    testWidgets('a bus screen shows how many, no names, and opens nothing', (tester) async {
      api
        ..riding = const [sato]
        ..open = MyShift(testShift(), CrewRole.driver);
      api.shifts[shiftId] = api.open!.shift;
      controller = ShiftController(api: api, store: SetupStore(), setup: testSetup, tracking: tracking, busScreenDeviceId: 'bps-${'0' * 32}');
      addTearDown(controller.dispose);
      await tester.pumpWidget(localizedApp(ShiftScreen(controller: controller, menu: const []), branded: true));
      await controller.init();
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.byKey(const Key('assistants')), 100);
      expect(findText('Assistants: 1'), findsOneWidget);
      expect(findTextContaining('Sato'), findsNothing);
      await tapKey(tester, 'assistants');
      expect(find.byKey(const Key('assistant-remove-u7')), findsNothing);
      controller.stopPolling();
    });

    testWidgets('no connection while removing: said, and they stay in the list', (tester) async {
      api.riding = const [sato];
      await pumpHome(tester);
      await drive(tester);
      await tapKey(tester, 'assistants');
      await tapKey(tester, 'assistant-remove-u7');
      api.failNext = const ShiftApiException(ShiftApiError.network);
      await tapKey(tester, 'assistant-remove-confirm');
      expect(find.byType(SnackBar), findsOneWidget);
      expect(findText('Sato'), findsOneWidget);
    });

    testWidgets('the drive is no longer theirs: said, not "ask your office"', (tester) async {
      await pumpHome(tester);
      await drive(tester);
      api.failNext = const ShiftApiException(ShiftApiError.notAllowed, 'not the driver of this shift');
      await tapKey(tester, 'join-code');
      expect(findText('This drive has ended.'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
    });

    test('an answer from before a removal does not bring them back', () async {
      api.riding = const [sato];
      final c = ShiftController(api: api, store: SetupStore(), setup: testSetup, tracking: tracking, clock: () => DateTime(2026, 11, 30, 7, 40));
      addTearDown(c.dispose);
      api.open = MyShift(testShift(), CrewRole.driver);
      await c.init();
      await pumpEventQueue();
      expect(c.assistants, [sato]);
      final gate = api.assistantsGate = Completer<void>();
      final late = c.readAssistants();
      await c.removeAssistant(sato);
      gate.complete();
      await late;
      expect(c.assistants, isEmpty);
    });

    testWidgets('large text on a small phone: the name keeps its room', (tester) async {
      api.riding = const [ShiftAssistant(userId: 'u7', name: 'Hanako Yamamoto-Fujiwara')];
      await pumpHome(tester);
      await drive(tester);
      tester.view
        ..physicalSize = const Size(320, 582)
        ..devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.byKey(const Key('assistants')), 100);
      await tapKey(tester, 'assistants');
      expect(tester.getSize(findText('Hanako Yamamoto-Fujiwara')).width, greaterThan(150));
      await tapKey(tester, 'assistant-remove-u7');
      expect(find.byKey(const Key('assistant-remove-confirm')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('while the bus drives nothing opens, and an open page closes', (tester) async {
      api.riding = const [sato];
      roadApi.tripNow = demoTrip(reached: 3, standing: true);
      await pumpHome(tester);
      await drive(tester);
      await tapKey(tester, 'road-shift-details');
      await tapKey(tester, 'assistants');
      await tapKey(tester, 'assistant-remove-u7');
      expect(find.byKey(const Key('assistant-remove-confirm')), findsOneWidget);

      roadApi.tripNow = demoTrip(reached: 3);
      await tester.pump(const Duration(seconds: 16));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('assistant-remove-confirm')), findsNothing);
      expect(find.byKey(const Key('assistant-remove-u7')), findsNothing);
      expect(api.removed, isEmpty);

      await tapKey(tester, 'assistants');
      expect(find.byKey(const Key('assistant-remove-u7')), findsNothing);
      await tapKey(tester, 'join-code');
      expect(find.byType(QrImageView), findsNothing);
    });

    testWidgets('the code comes from the server; without a connection a retry', (tester) async {
      await pumpHome(tester);
      await drive(tester);
      api.failNext = const ShiftApiException(ShiftApiError.network);
      await tapKey(tester, 'join-code');
      expect(find.byType(QrImageView), findsNothing);
      await tapText(tester, 'Try again');
      expect(find.byType(QrImageView), findsOneWidget);
      expect((await controller.joinCode())!.code, joinCodeText);
    });
  });
}
