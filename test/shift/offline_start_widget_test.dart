import 'package:buspilot_vehicle/src/setup/setup_store.dart';
import 'package:buspilot_vehicle/src/shift/shift_api.dart';
import 'package:buspilot_vehicle/src/shift/shift_controller.dart';
import 'package:buspilot_vehicle/src/shift/shift_home.dart';
import 'package:buspilot_vehicle/src/shift/shift_models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../helpers/ja_text.dart';
import '../helpers/localized_app.dart';
import '../helpers/shift_fakes.dart';

/// The screens of a start without signal (vehicle-app#220).
void main() {
  late FakeShiftApi api;
  late FakeTracking tracking;
  var now = DateTime(2026, 11, 30, 7);

  setUp(() {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    now = DateTime(2026, 11, 30, 7);
    api = FakeShiftApi()
      ..strict = true
      ..vehicleList = [bus2]
      ..checklists = [shortAlcoholCheck()];
    tracking = FakeTracking();
  });

  Future<ShiftController> pumpHome(WidgetTester tester, {Locale locale = const Locale('en')}) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    final c = ShiftController(api: api, store: SetupStore(), setup: testSetup, tracking: tracking, clock: () => now);
    addTearDown(c.dispose);
    await tester.pumpWidget(localizedApp(ShiftHome(key: UniqueKey(), controller: c, permissions: const GrantedPermissions()), branded: true, locale: locale));
    await tester.pumpAndSettle();
    return c;
  }

  /// Loaded once with signal, then opened again without.
  Future<ShiftController> reopenOffline(WidgetTester tester, {Locale locale = const Locale('en')}) async {
    await pumpHome(tester);
    api.offline = true;
    return pumpHome(tester, locale: locale);
  }

  Future<void> tap(WidgetTester tester, String text) async {
    await tester.tap(findText(text));
    await tester.pumpAndSettle();
  }

  testWidgets('opened without signal: check, start, a calm line; it goes away once sent', (tester) async {
    final c = await reopenOffline(tester);
    expect(find.byKey(const Key('check-in-kept')), findsOneWidget);
    expect(findTextContaining('Please check the device'), findsNothing, reason: 'nothing for the driver to fix');
    await tap(tester, 'Start the drive on Bus 2');
    await tap(tester, "Yes, that's right");
    expect(find.byKey(const Key('start-waiting')), findsOneWidget);
    expect(findText('Your drive has started. It will be sent when there is signal.'), findsOneWidget);
    expect(findText('This device shares the bus location.'), findsOneWidget);
    expect(find.byIcon(Icons.qr_code), findsNothing, reason: 'nobody can join yet');
    api.offline = false;
    await c.sendWaiting();
    await tester.pumpAndSettle();
    expect(api.arrived, ['start', 'check']);
    expect(find.byKey(const Key('start-waiting')), findsNothing);
    expect(find.byIcon(Icons.qr_code), findsOneWidget);
  });

  testWidgets('opened again in the shift: one line about the connection, also when refused', (tester) async {
    await reopenOffline(tester);
    await tap(tester, 'Start the drive on Bus 2');
    await tap(tester, "Yes, that's right");
    tracking.running = false;
    final c = await pumpHome(tester);
    expect(find.byKey(const Key('start-waiting')), findsOneWidget);
    expect(find.byKey(const Key('shift-kept')), findsNothing);
    api
      ..offline = false
      ..lateStartError = const ShiftApiException(ShiftApiError.notAllowed);
    await c.sendWaiting();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('start-refused')), findsOneWidget);
    expect(find.byKey(const Key('shift-kept')), findsNothing);
  });

  testWidgets('Japanese', (tester) async {
    await reopenOffline(tester, locale: const Locale('ja'));
    expect(findTextContaining('いつもどおり運行を始められます'), findsOneWidget);
    await tester.tap(findTextContaining('Bus 2'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(FilledButton).first);
    await tester.pumpAndSettle();
    expect(findTextContaining('運行を始めました'), findsOneWidget);
    expect(findTextContaining('電波が戻ったら自動で送ります'), findsOneWidget);
  });

  testWidgets('the signal goes between the check and the start: not asked again', (tester) async {
    final c = await pumpHome(tester);
    api.startAnswers = [(_) => const ChecklistsRequired(['c1'])];
    await tap(tester, 'Start the drive on Bus 2');
    api.onSubmit = (_, _) {
      // Taken, and then no signal.
      api.offline = true;
      return const ChecklistResult(id: 'r', passed: true, blockingFailed: false);
    };
    await tap(tester, "Yes, that's right");
    expect(c.phase, ShiftPhase.inShift);
    expect(c.startWaiting, isTrue);
    api.offline = false;
    await c.sendWaiting();
    await tester.pumpAndSettle();
    expect(api.submitted, hasLength(1));
    expect(api.startCalls.map((s) => s.clientId).toSet(), hasLength(1), reason: 'the same shift');
  });

  testWidgets('the signal goes while the check is open: the answer goes with the start', (tester) async {
    final c = await pumpHome(tester);
    api.startAnswers = [(_) => const ChecklistsRequired(['c1'])];
    await tap(tester, 'Start the drive on Bus 2');
    api.offline = true;
    await tap(tester, "Yes, that's right");
    expect(c.phase, ShiftPhase.inShift);
    api.offline = false;
    await c.sendWaiting();
    await tester.pumpAndSettle();
    expect(api.submitted.single.$3, c.shift?.id);
  });

  testWidgets('"No" holds the start without signal too; answered again, the drive starts', (tester) async {
    final c = await reopenOffline(tester);
    await tap(tester, 'Start the drive on Bus 2');
    await tap(tester, "No, that's not right");
    expect(c.phase, ShiftPhase.checkIn);
    await tester.pageBack();
    await tester.pumpAndSettle();
    now = now.add(const Duration(minutes: 1));
    await tap(tester, 'Start the drive on Bus 2');
    expect(findText('Please contact the office'), findsOneWidget);
    await tap(tester, 'If you answered “No” by mistake, answer again');
    await tap(tester, "Yes, that's right");
    expect(c.phase, ShiftPhase.inShift);
    api.offline = false;
    await c.sendWaiting();
    await tester.pumpAndSettle();
    expect(api.submitted.map((s) => (s.$2['s1'], s.$3)), [(false, c.shift!.id), (true, c.shift!.id)]);
  });

  testWidgets('never loaded with signal: says so calmly, nothing to start', (tester) async {
    api.offline = true;
    await pumpHome(tester);
    expect(findTextContaining('Your buses are not on this device yet'), findsOneWidget);
    expect(findText('Start the drive on Bus 2'), findsNothing);
  });

  testWidgets('the checks of the bus were never read: the drive does not start without them', (tester) async {
    final c = await pumpHome(tester);
    await SetupStore().setKeptCheckIn(null);
    api.offline = true;
    await tap(tester, 'Start the drive on Bus 2');
    expect(findTextContaining('The drive can start once there is signal'), findsOneWidget);
    expect(c.phase, ShiftPhase.checkIn);
    expect(await c.outbox.items(), isEmpty);
  });

  testWidgets('refused by the server: a calm line for the office', (tester) async {
    final c = await reopenOffline(tester);
    await tap(tester, 'Start the drive on Bus 2');
    await tap(tester, "Yes, that's right");
    api
      ..offline = false
      ..lateStartError = const ShiftApiException(ShiftApiError.notAllowed);
    await c.sendWaiting();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('start-refused')), findsOneWidget);
    expect(find.byKey(const Key('start-waiting')), findsNothing);
  });
}
