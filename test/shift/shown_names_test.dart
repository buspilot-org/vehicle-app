// Where the names on the start screens come from (vehicle-app#108): the
// operator's current record and the name its staff see for the person, read
// from the server after sign-in; never a name kept from the setup code or
// from the account's metadata.
import 'package:buspilot_vehicle/src/setup/setup_payload.dart';
import 'package:buspilot_vehicle/src/setup/setup_store.dart';
import 'package:buspilot_vehicle/src/shift/shift_controller.dart';
import 'package:buspilot_vehicle/src/shift/shift_home.dart';
import 'package:buspilot_vehicle/src/shift/shift_models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../helpers/ja_text.dart';
import '../helpers/localized_app.dart';
import '../helpers/shift_fakes.dart';

/// A phone set up with an old code that still carries a first-version name.
const _oldSetup = SetupPayload(
  supabaseUrl: 'https://example.supabase.co',
  supabaseKey: 'sb_publishable_test',
  traccarUrl: 'https://engine.example.org/v1/positions',
  operatorId: operatorId,
  operatorName: 'Old School Name',
);

void main() {
  late FakeShiftApi api;
  late ShiftController controller;

  setUp(() {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    api = FakeShiftApi()
      ..displayName = '田中 一郎'
      ..operatorNames = const {'ja': 'みなと交通', 'en': 'Minato Transit'};
  });

  ShiftController make() => ShiftController(api: api, store: SetupStore(), setup: _oldSetup, tracking: FakeTracking(), clock: () => DateTime(2026, 11, 30, 7));

  Future<void> pumpHome(WidgetTester tester, {Locale locale = const Locale('en')}) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    controller = make();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      localizedApp(
        ShiftHome(controller: controller, permissions: const GrantedPermissions()),
        locale: locale,
        branded: true,
      ),
    );
    await tester.pumpAndSettle();
  }

  group('controller', () {
    test('the names come from the server on each load, not from the setup', () async {
      final c = make();
      addTearDown(c.dispose);
      await c.init();
      expect(c.staffName, '田中 一郎');
      expect(c.operatorName('ja'), 'みなと交通');
      expect(c.operatorName('en'), 'Minato Transit');
      // Renamed in Office: the next load shows the new names.
      api
        ..displayName = 'Tanaka Ichiro'
        ..operatorNames = const {'ja': 'みなと観光バス', 'en': 'Minato Kanko Bus'};
      await c.retry();
      expect(c.staffName, 'Tanaka Ichiro');
      expect(c.operatorName('ja'), 'みなと観光バス');
    });

    test('an operator without a name in the language: Japanese, else none', () async {
      api.operatorNames = const {'ja': 'みなと交通'};
      final c = make();
      addTearDown(c.dispose);
      await c.init();
      expect(c.operatorName('en'), 'みなと交通');
      api.operatorNames = const {};
      await c.retry();
      expect(c.operatorName('en'), isNull);
    });

    test('no names while signed out or not staff', () async {
      final c = make();
      addTearDown(c.dispose);
      await c.init();
      await c.signOut();
      expect(c.staffName, isNull);
      expect(c.operatorName('ja'), isNull);
      api
        ..user = 'u1'
        ..role = null;
      await c.retry();
      expect(c.phase, ShiftPhase.notStaff);
      expect(c.staffName, isNull);
      expect(c.operatorName('ja'), isNull);
    });
  });

  group('screens', () {
    testWidgets('check-in: the own name and the operator in the app language', (tester) async {
      await pumpHome(tester, locale: const Locale('ja'));
      expect(findText('おはようございます、田中 一郎さん'), findsOneWidget);
      expect(findText('みなと交通'), findsOneWidget);
      expect(findTextContaining('Old School Name'), findsNothing);
    });

    testWidgets('check-in in English: the English name of the operator', (tester) async {
      api.displayName = 'Tanaka';
      await pumpHome(tester);
      expect(findText('Good morning, Tanaka'), findsOneWidget);
      expect(findText('Minato Transit'), findsOneWidget);
      expect(findTextContaining('Old School Name'), findsNothing);
    });

    testWidgets('check-in without names: a plain greeting, no operator line', (tester) async {
      api
        ..displayName = null
        ..operatorNames = const {};
      await pumpHome(tester);
      expect(findText('Good morning'), findsOneWidget);
      expect(find.byKey(const Key('welcome-operator')), findsNothing);
    });

    testWidgets('sign-in: no operator name from the setup', (tester) async {
      api.user = null;
      await pumpHome(tester, locale: const Locale('ja'));
      expect(controller.phase, ShiftPhase.signedOut);
      expect(findTextContaining('Old School Name'), findsNothing);
    });

    testWidgets('not staff: no operator name from the setup', (tester) async {
      api.role = null;
      await pumpHome(tester);
      expect(findTextContaining('is not set up for this operator yet'), findsOneWidget);
      expect(findTextContaining('Old School Name'), findsNothing);
    });
  });

  group('names', () {
    test('own name first, else the one the operator gave; trimmed, blank is none', () {
      const op = StaffOperator(id: operatorId, names: {'ja': 'みなと交通'}, role: StaffRole.driver);
      expect(const StaffSelf(operator: op, ownName: '田中 一郎', givenName: '田中').name, '田中 一郎');
      expect(const StaffSelf(operator: op, givenName: '田中').name, '田中');
      expect(const StaffSelf(operator: op).name, isNull);
      expect(cleanName('  田中 '), '田中');
      expect(cleanName(' '), isNull);
      expect(cleanName(3), isNull);
    });

    test('greeting with the given name; the record line only with an own name', () async {
      api
        ..displayName = null
        ..givenName = '田中';
      final c = make();
      addTearDown(c.dispose);
      await c.init();
      expect(c.staffName, '田中');
      // The server copies only the own name into checklist records.
      expect(c.ownName, isNull);
    });
  });

  group('setup store', () {
    test('keeps no operator name; a name kept by an older version goes', () async {
      final prefs = SharedPreferencesAsync();
      await SetupStore().save(_oldSetup);
      expect(await prefs.getString('setup.operatorName'), isNull);
      expect((await SetupStore().load())!.operatorName, isNull);
      // A phone set up before vehicle-app#108.
      await prefs.setString('setup.operatorName', 'Old School Name');
      expect((await SetupStore().load())!.operatorName, isNull);
      expect(await prefs.getString('setup.operatorName'), isNull);
    });
  });
}
