import 'package:buspilot_vehicle/src/check/practice_check_page.dart';
import 'package:buspilot_vehicle/src/check/system_check.dart';
import 'package:buspilot_vehicle/src/setup/setup_store.dart';
import 'package:buspilot_vehicle/src/shift/shift_controller.dart';
import 'package:buspilot_vehicle/src/shift/shift_home.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../helpers/ja_text.dart';
import '../helpers/localized_app.dart';
import '../helpers/shift_fakes.dart';
import 'system_check_test.dart' show FakeCheckApi, FakePhone, engine;

void main() {
  SystemCheckRunner practice(FakeCheckApi api, FakePhone phone) =>
      SystemCheckRunner(api: api, phone: phone, vehicleId: 'v2', tracksShift: true, practice: true, shiftId: 's1', language: 'en');

  group('practice run (vehicle-app#40)', () {
    test('only the phone rows; no test position, nothing saved', () async {
      final api = FakeCheckApi([engine(position: 'none', from: null, trip: 'none', riders: 'unknown')]);
      final phone = FakePhone();
      final r = practice(api, phone);
      addTearDown(r.dispose);
      await r.run();
      expect(r.rows.map((x) => x.item), [CheckItem.location, CheckItem.connection, CheckItem.battery]);
      expect(r.allOk, isTrue);
      expect(phone.sent, 0);
      expect(api.saved, isEmpty);
    });

    test('a colleague driving that bus right now does not stop it', () async {
      final r = practice(FakeCheckApi([engine(trip: 'running')]), FakePhone());
      addTearDown(r.dispose);
      await r.run();
      expect(r.state, CheckRunState.done);
      expect(r.allOk, isTrue);
    });

    test('no connection: said once, the other rows still run', () async {
      final r = practice(FakeCheckApi([null]), FakePhone());
      addTearDown(r.dispose);
      await r.run();
      expect(r.problems.map((x) => x.problem), [CheckProblem.connection]);
      expect(r.row(CheckItem.battery).state, CheckState.ok);
    });
  });

  group("in the intro after a person's first sign-in", () {
    Future<void> pumpIntro(WidgetTester tester, {required bool buses}) async {
      SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.75;
      addTearDown(tester.view.reset);
      final api = FakeShiftApi();
      if (!buses) api.vehicleList = [];
      final c = ShiftController(api: api, store: SetupStore(), setup: testSetup, tracking: FakeTracking(), clock: () => DateTime(2026, 11, 30, 7));
      addTearDown(c.dispose);
      await tester.pumpWidget(
        localizedApp(
          ShiftHome(controller: c, intro: true, permissions: const GrantedPermissions(), checkApi: FakeCheckApi([engine()]), phoneChecks: FakePhone()),
          branded: true,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('intro-action')));
      await tester.pumpAndSettle();
    }

    testWidgets('"Try it once" comes before how a drive goes', (tester) async {
      await pumpIntro(tester, buses: true);
      expect(find.byKey(const Key('intro-practice')), findsOneWidget);
      await tester.tap(find.byKey(const Key('intro-action')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('intro-morning')), findsOneWidget);
    });

    testWidgets('left out without a bus to drive', (tester) async {
      await pumpIntro(tester, buses: false);
      expect(find.byKey(const Key('intro-practice')), findsNothing);
      expect(find.byKey(const Key('intro-morning')), findsOneWidget);
    });
  });

  testWidgets('the page: next always works, check again runs it again', (tester) async {
    final api = FakeCheckApi([null, engine()]);
    var next = 0, back = 0;
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      localizedApp(
        PracticeCheckPage(api: api, phone: FakePhone(), vehicleId: 'v2', step: 1, steps: 3, next: () => next++, back: () => back++),
        branded: true,
      ),
    );
    await tester.pumpAndSettle();
    expect(findText('Try it once'), findsOneWidget);
    expect(find.byKey(const Key('check-received')), findsNothing);
    await tester.tap(find.byKey(const Key('intro-action')));
    expect(next, 1);
    await tester.tap(find.byKey(const Key('intro-secondary')));
    await tester.pumpAndSettle();
    expect(api.asked, 2);
    expect(findText('All set.'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    expect(back, 1);
  });
}
