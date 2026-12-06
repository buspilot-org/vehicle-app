// Where the names on the start screens come from (vehicle-app#108): the
// operator's current record and the name its staff see for the person, read
// from the server after sign-in; never a name kept from the setup code or
// from the account's metadata.
import 'dart:async';

import 'package:buspilot_vehicle/src/setup/setup_payload.dart';
import 'package:buspilot_vehicle/src/setup/setup_store.dart';
import 'package:buspilot_vehicle/src/shift/shift_api.dart';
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

  Future<void> pumpHome(WidgetTester tester, {Locale locale = const Locale('en'), bool tall = false}) async {
    tester.view.physicalSize = Size(1080, tall ? 6000 : 2400);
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
    test('only the own name shows; the office\'s suggestion never does (server#202)', () async {
      final c = make();
      addTearDown(c.dispose);
      api
        ..displayName = '田中 一郎'
        ..givenName = '田中';
      await c.init();
      expect(c.staffName, '田中 一郎');
      api.displayName = null;
      await c.retry();
      expect(c.staffName, isNull);
      expect(c.staff!.givenName, '田中');
      expect(cleanName('  田中 '), '田中');
      expect(cleanName(' '), isNull);
      expect(cleanName(3), isNull);
    });

    test('without an own name the person is asked once per app start', () async {
      api
        ..displayName = null
        ..givenName = '田中';
      final c = make();
      addTearDown(c.dispose);
      await c.init();
      expect(c.shouldAskName, isTrue);
      c.nameAsked();
      expect(c.shouldAskName, isFalse);
    });

    test('on a shared phone the next person is asked too', () async {
      api
        ..displayName = null
        ..givenName = '田中';
      final c = make();
      addTearDown(c.dispose);
      await c.init();
      c.nameAsked();
      expect(c.shouldAskName, isFalse);
      api.user = 'u2';
      await c.retry();
      expect(c.shouldAskName, isTrue);
    });

    test('saving the own name stores it on the server and shows it', () async {
      api
        ..displayName = null
        ..givenName = '田中';
      final c = make();
      addTearDown(c.dispose);
      await c.init();
      await c.saveOwnName('田中 一郎');
      expect(api.savedNames, ['田中 一郎']);
      expect(c.ownName, '田中 一郎');
      expect(c.staffName, '田中 一郎');
      expect(c.shouldAskName, isFalse);
    });

    test('no question while the name cannot be read', () async {
      api
        ..displayName = null
        ..ownNameUnreadable = true;
      final c = make();
      addTearDown(c.dispose);
      await c.init();
      expect(c.shouldAskName, isFalse);
    });
  });

  // vehicle-app#111: the person's own name from their last load stands in
  // while the server cannot be read; only ever for that same person.
  group('kept own name', () {
    const offline = ShiftApiException(ShiftApiError.network);

    /// One load online, so that the phone keeps the own name.
    Future<void> loadedOnce() async {
      final c = make();
      await c.init();
      expect(c.staffName, '田中 一郎');
      c.dispose();
    }

    test('offline first load: the name from the last load', () async {
      await loadedOnce();
      api.failNext = offline;
      final c = make();
      addTearDown(c.dispose);
      await c.init();
      expect(c.loadError, isNotNull);
      expect(c.staffName, '田中 一郎');
      expect(c.ownName, '田中 一郎');
      // Only the own name is kept, nothing about the operator.
      expect(c.operatorName('ja'), isNull);
    });

    test('offline first load without a kept name: no name', () async {
      api.failNext = offline;
      final c = make();
      addTearDown(c.dispose);
      await c.init();
      expect(c.loadError, isNotNull);
      expect(c.staffName, isNull);
      expect(c.ownName, isNull);
    });

    test('each load keeps the current name; a removed name is not kept', () async {
      await loadedOnce();
      api.displayName = 'Tanaka Ichiro';
      final c = make();
      addTearDown(c.dispose);
      await c.init();
      expect(await SetupStore().ownName('u1'), 'Tanaka Ichiro');
      api.failNext = offline;
      await c.retry();
      expect(c.staffName, 'Tanaka Ichiro');
      api.displayName = null;
      await c.retry();
      expect(await SetupStore().ownName('u1'), isNull);
    });

    test('another person on the same phone never sees the name', () async {
      await loadedOnce();
      // The first person's session was lost; someone else signs in offline.
      api.user = 'u2';
      api.failNext = offline;
      final c = make();
      addTearDown(c.dispose);
      await c.init();
      expect(c.staffName, isNull);
      expect(c.ownName, isNull);
    });

    test('a sign-in after the previous person loaded: not their name', () async {
      final c = make();
      addTearDown(c.dispose);
      await c.init();
      expect(c.staffName, '田中 一郎');
      // Their session was lost; the next person signs in and cannot load.
      api
        ..user = null
        ..signInUser = 'u2'
        ..failNext = offline;
      await c.verifyCode('other@example.org', '123456');
      expect(c.staffName, isNull);
      expect(c.ownName, isNull);
    });

    test('sign-out forgets it', () async {
      await loadedOnce();
      final c = make();
      addTearDown(c.dispose);
      await c.init();
      await c.signOut();
      expect(await SetupStore().ownName('u1'), isNull);
      // The same person signs in again offline: no name.
      api.failNext = offline;
      await c.verifyCode('driver@example.org', '123456');
      expect(c.staffName, isNull);
    });

    test('not staff any more: forgotten', () async {
      await loadedOnce();
      api.role = null;
      final c = make();
      addTearDown(c.dispose);
      await c.init();
      expect(c.phase, ShiftPhase.notStaff);
      expect(await SetupStore().ownName('u1'), isNull);
    });

    test('the own name cannot be read but the rest loads: the kept one', () async {
      await loadedOnce();
      api.ownNameUnreadable = true;
      final c = make();
      addTearDown(c.dispose);
      await c.init();
      expect(c.loadError, isNull);
      expect(c.ownName, '田中 一郎');
      // Not forgotten by a load that could not read it.
      expect(await SetupStore().ownName('u1'), '田中 一郎');
    });

    test('own name unreadable, none kept: no name, not the office\'s suggestion', () async {
      api
        ..ownNameUnreadable = true
        ..givenName = '田中';
      final c = make();
      addTearDown(c.dispose);
      await c.init();
      expect(c.staffName, isNull);
      expect(c.ownName, isNull);
    });

    test('a rejected session forgets it', () async {
      await loadedOnce();
      api.failNext = const ShiftApiException(ShiftApiError.signedOut);
      final c = make();
      addTearDown(c.dispose);
      await c.init();
      expect(c.phase, ShiftPhase.signedOut);
      expect(c.staffName, isNull);
      expect(await SetupStore().ownName('u1'), isNull);
    });

    test('a sign-out while a load waits: nothing kept', () async {
      final c = make();
      addTearDown(c.dispose);
      await c.init();
      final gate = api.staffSelfGate = Completer<void>();
      final load = c.retry();
      await c.signOut();
      gate.complete();
      await load;
      expect(await SetupStore().ownName('u1'), isNull);
    });

    testWidgets('check-in offline: the greeting with the kept name', (tester) async {
      await SetupStore().setOwnName('u1', '田中 一郎');
      api.failNext = offline;
      await pumpHome(tester, locale: const Locale('ja'));
      expect(findText('おはようございます、田中 一郎さん'), findsOneWidget);
    });

    Future<void> openFullCheck(WidgetTester tester) async {
      api
        ..ownNameUnreadable = true
        ..checklists = [fullAlcoholCheck()]
        ..startAnswers = [
          (_) => const ChecklistsRequired(['c1']),
        ];
      await pumpHome(tester, tall: true);
      await tester.tap(findText('Bus 2'));
      await tester.pumpAndSettle();
      expect(findWidgetWithText(AppBar, 'Alcohol check'), findsOneWidget);
    }

    testWidgets('alcohol check record: the kept name on the driver line', (tester) async {
      await SetupStore().setOwnName('u1', '田中 一郎');
      await openFullCheck(tester);
      expect(findText('田中 一郎'), findsOneWidget);
      expect(findText('driver@example.org'), findsNothing);
    });

    testWidgets('alcohol check record without a kept name: the email, as before', (tester) async {
      await openFullCheck(tester);
      expect(findText('driver@example.org'), findsOneWidget);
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

    test('the own name only for the person it was kept for', () async {
      final store = SetupStore();
      await store.setOwnName('u1', '田中 一郎');
      expect(await store.ownName('u1'), '田中 一郎');
      expect(await store.ownName('u2'), isNull);
      await store.setOwnName('u2', '鈴木 花子');
      expect(await store.ownName('u1'), isNull);
      expect(await store.ownName('u2'), '鈴木 花子');
      await store.save(_oldSetup);
      await store.clear();
      expect(await store.ownName('u2'), isNull);
    });
  });
}
