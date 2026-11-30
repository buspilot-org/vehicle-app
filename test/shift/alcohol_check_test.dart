import 'dart:async';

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

/// The alcohol check as the office chose it (vehicle-app#27): the short
/// self-declaration and the prefilled full record.
void main() {
  late FakeShiftApi api;
  late FakeTracking tracking;

  setUp(() {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    api = FakeShiftApi()..displayName = 'Tanaka';
    tracking = FakeTracking();
  });

  /// Like the server: a shift-start check that fails a blocking item holds
  /// the start; a passing short check clears an earlier mistaken "No".
  void serverRules() {
    var held = false;
    api.onSubmit = (id, answers) {
      final reading = answers['s2'] ?? answers['f4'];
      final readingFails = reading is num && reading > 0;
      final failed = answers['s1'] == false || answers['f5'] == true || readingFails;
      if (failed) {
        held = true;
      } else if (answers.containsKey('s1')) {
        held = false;
      }
      return ChecklistResult(id: 'r${api.submitted.length}', passed: !failed, blockingFailed: failed);
    };
    api.startAnswers = [
      (call) => held
          ? const StartBlocked(['r1'])
          : api.submitted.isEmpty
          ? const ChecklistsRequired(['c1'])
          : ShiftStarted(testShift(device: call.deviceId)),
    ];
  }

  /// [tall]: the whole full form fits without scrolling.
  Future<void> pumpHome(WidgetTester tester, {Locale locale = const Locale('en'), bool tall = false}) async {
    tester.view.physicalSize = Size(1080, tall ? 6000 : 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    final controller = ShiftController(api: api, store: SetupStore(), setup: testSetup, tracking: tracking, clock: () => DateTime(2026, 11, 30, 7));
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      localizedApp(
        ShiftHome(controller: controller, permissions: const GrantedPermissions(), scan: (_) async => null),
        locale: locale,
        branded: true,
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> startOnBus2(WidgetTester tester) async {
    await tester.tap(find.text('Bus 2'));
    await tester.pumpAndSettle();
  }

  group('short check', () {
    testWidgets('one big confirmation starts the drive; the reading is folded away', (tester) async {
      api.checklists = [shortAlcoholCheck()];
      serverRules();
      await pumpHome(tester);
      await startOnBus2(tester);
      // A short title instead of the long name, which was cut off.
      expect(find.widgetWithText(AppBar, 'Before driving'), findsOneWidget);
      expect(find.text('Alcohol self-check before driving'), findsNothing);
      expect(find.text('I have not drunk alcohol in the last 12 hours'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      // No driver, vehicle or time inputs: the record has them.
      expect(find.text('Driver'), findsNothing);
      await tester.tap(find.text("Yes, that's right"));
      await tester.pumpAndSettle();
      expect(api.submitted.single.$2, {'s1': true});
      expect(find.text('End the drive'), findsOneWidget);
    });

    testWidgets('Japanese first, with the hours from the server', (tester) async {
      api.checklists = [shortAlcoholCheck(hours: 8)];
      serverRules();
      await pumpHome(tester, locale: const Locale('ja'));
      await startOnBus2(tester);
      expect(find.widgetWithText(AppBar, '運転前のチェック'), findsOneWidget);
      expect(find.text('8時間以内にお酒を飲んでいません'), findsOneWidget);
      expect(find.text('はい、そのとおりです'), findsOneWidget);
      expect(find.text('いいえ、ちがいます'), findsOneWidget);
    });

    testWidgets('an optional reading of 0.00 is sent with the answer', (tester) async {
      api.checklists = [shortAlcoholCheck()];
      serverRules();
      await pumpHome(tester);
      await startOnBus2(tester);
      await tester.tap(find.text('Add a detector reading (optional)'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '0.00');
      await tester.pump();
      await tester.tap(find.text("Yes, that's right"));
      await tester.pumpAndSettle();
      expect(api.submitted.single.$2, {'s1': true, 's2': 0});
      expect(find.text('End the drive'), findsOneWidget);
    });

    testWidgets('"No" is noted calmly; answering again starts the drive', (tester) async {
      api.checklists = [shortAlcoholCheck()];
      serverRules();
      await pumpHome(tester);
      await startOnBus2(tester);
      // "No" is a quiet text button, never the main action.
      expect(find.widgetWithText(TextButton, "No, that's not right"), findsOneWidget);
      await tester.tap(find.text("No, that's not right"));
      await tester.pumpAndSettle();
      expect(api.submitted.single.$2, {'s1': false});
      expect(find.text('Noted. Thank you.'), findsOneWidget);
      expect(find.textContaining('The drive cannot start right now. Please contact the office'), findsOneWidget);
      // No second message on top.
      expect(find.text('Please contact the office'), findsNothing);

      await tester.tap(find.text('If this was a mistake, answer again'));
      await tester.pumpAndSettle();
      await tester.tap(find.text("Yes, that's right"));
      await tester.pumpAndSettle();
      expect(api.submitted.map((s) => s.$2), [
        {'s1': false},
        {'s1': true},
      ]);
      expect(find.text('End the drive'), findsOneWidget);
      expect(api.startCalls, hasLength(2));
    });

    testWidgets('closing after "No" does not start and shows nothing more', (tester) async {
      api.checklists = [shortAlcoholCheck()];
      serverRules();
      await pumpHome(tester);
      await startOnBus2(tester);
      await tester.tap(find.text("No, that's not right"));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Close'));
      await tester.pumpAndSettle();
      expect(find.text('Please contact the office'), findsNothing);
      expect(api.startCalls, hasLength(1));
      expect(tracking.log, isEmpty);
    });

    testWidgets('a reading above 0.00 blocks without "answer again"', (tester) async {
      api.checklists = [shortAlcoholCheck()];
      serverRules();
      await pumpHome(tester);
      await startOnBus2(tester);
      await tester.tap(find.text('Add a detector reading (optional)'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '0,05');
      await tester.pump();
      expect(find.text('Noted. With this answer, the office will talk with you before you start.'), findsOneWidget);
      await tester.tap(find.text("Yes, that's right"));
      await tester.pumpAndSettle();
      expect(api.submitted.single.$2, {'s1': true, 's2': 0.05});
      expect(find.textContaining('The reading is above 0.00'), findsOneWidget);
      expect(find.text('If this was a mistake, answer again'), findsNothing);
    });

    testWidgets('held by an earlier "No": answer again from the message', (tester) async {
      api.checklists = [shortAlcoholCheck()];
      serverRules();
      // The "No" was sent before the app was closed.
      api.onSubmit!('c1', {'s1': false});
      api.answerAgain = true;
      api.startAnswers = [
        (_) => const StartBlocked(['r0']),
        (call) => ShiftStarted(testShift(device: call.deviceId)),
      ];
      await pumpHome(tester);
      await startOnBus2(tester);
      expect(find.text('Please contact the office'), findsOneWidget);
      await tester.tap(find.text('If you answered “No” by mistake, answer again'));
      await tester.pumpAndSettle();
      await tester.tap(find.text("Yes, that's right"));
      await tester.pumpAndSettle();
      expect(api.submitted.single.$2, {'s1': true});
      expect(find.text('End the drive'), findsOneWidget);
    });

    testWidgets('held twice: the second message has no "answer again"', (tester) async {
      api.checklists = [shortAlcoholCheck()];
      api.answerAgain = true;
      api.startAnswers = [
        (_) => const StartBlocked(['r0']),
      ];
      await pumpHome(tester);
      await startOnBus2(tester);
      await tester.tap(find.text('If you answered “No” by mistake, answer again'));
      await tester.pumpAndSettle();
      await tester.tap(find.text("Yes, that's right"));
      await tester.pumpAndSettle();
      expect(find.text('Please contact the office'), findsOneWidget);
      expect(find.text('If you answered “No” by mistake, answer again'), findsNothing);
    });

    testWidgets('a held start without the short check offers nothing to answer', (tester) async {
      api.checklists = [fullAlcoholCheck()];
      api.answerAgain = true;
      api.startAnswers = [
        (_) => const StartBlocked(['r0']),
      ];
      await pumpHome(tester);
      await startOnBus2(tester);
      expect(find.text('Please contact the office'), findsOneWidget);
      expect(find.text('If you answered “No” by mistake, answer again'), findsNothing);
    });

    testWidgets('held by something else (a reading, another item): nothing to answer again', (tester) async {
      api.checklists = [shortAlcoholCheck()];
      api.startAnswers = [(_) => const StartBlocked(['r0'])];
      await pumpHome(tester);
      await startOnBus2(tester);
      expect(find.text('Please contact the office'), findsOneWidget);
      expect(find.text('If you answered “No” by mistake, answer again'), findsNothing);
    });

    testWidgets('going back from the calm screen shows nothing more', (tester) async {
      api.checklists = [shortAlcoholCheck()];
      serverRules();
      await pumpHome(tester);
      await startOnBus2(tester);
      await tester.tap(find.text("No, that's not right"));
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Noted. Thank you.'), findsNothing);
      expect(find.text('Please contact the office'), findsNothing);
      expect(api.startCalls, hasLength(1));
    });

    testWidgets('a reading that is not a number gets a calm hint and is not sent', (tester) async {
      api.checklists = [shortAlcoholCheck()];
      serverRules();
      await pumpHome(tester);
      await startOnBus2(tester);
      await tester.tap(find.text('Add a detector reading (optional)'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '0..5');
      await tester.pump();
      expect(find.text('Please check the number (for example 0.00).'), findsOneWidget);
      await tester.tap(find.text("Yes, that's right"));
      await tester.pumpAndSettle();
      expect(api.submitted, isEmpty);
      await tester.enterText(find.byType(TextField), '0.0');
      await tester.pump();
      await tester.tap(find.text("Yes, that's right"));
      await tester.pumpAndSettle();
      expect(api.submitted.single.$2, {'s1': true, 's2': 0});
    });

    testWidgets('after work, "No" is sent and the end goes on', (tester) async {
      api.checklists = [shortAlcoholCheck(moment: ChecklistMoment.shiftEnd, id: 'c2')];
      api.vehicleList = [bus2];
      api.onSubmit = (_, a) => ChecklistResult(id: 'r1', passed: a['s1'] == true, blockingFailed: a['s1'] != true);
      await pumpHome(tester);
      await tester.tap(find.text('Start the drive on Bus 2'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('End the drive'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'End the drive'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(AppBar, 'After driving'), findsOneWidget);
      expect(find.text('I did not drink alcohol during this drive'), findsOneWidget);
      await tester.tap(find.text("No, that's not right"));
      await tester.pumpAndSettle();
      // Asked once more: after work it cannot be answered again.
      expect(find.text('Send “No”?'), findsOneWidget);
      await tester.tap(find.text('Send “No”'));
      await tester.pumpAndSettle();
      expect(api.submitted.single.$2, {'s1': false});
      expect(find.text('Noted. Thank you.'), findsNothing);
      expect(find.text('Sent. Some answers need a look from the office; they will contact you if needed.'), findsOneWidget);
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(api.ended, [shiftId]);
    });
  });

  group('full check', () {
    testWidgets('prefilled method and detector; the driver enters result, reading and who confirmed', (tester) async {
      api.checklists = [fullAlcoholCheck()];
      api.prefill['c1'] = {'f2': 'video', 'f3': 'AL-100'};
      serverRules();
      await pumpHome(tester, tall: true);
      await startOnBus2(tester);
      // The full check keeps the office's name.
      expect(find.widgetWithText(AppBar, 'Alcohol check'), findsOneWidget);
      expect(api.calls, contains('prefill c1'));
      // Driver, vehicle and time as text.
      expect(find.text('Tanaka'), findsOneWidget);
      expect(find.text('Bus 2'), findsOneWidget);
      expect(find.text('Date and time'), findsOneWidget);
      expect(find.text('Same as last time. Change it if it is different.'), findsNWidgets(2));
      expect(find.text('AL-100'), findsOneWidget);
      expect(tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Video call')).selected, isTrue);
      // What the driver enters comes first.
      final detected = tester.getTopLeft(find.text('Alcohol detected')).dy;
      expect(detected, lessThan(tester.getTopLeft(find.text('Method')).dy));

      await tester.tap(find.text('No'));
      await tester.enterText(find.byType(TextField).at(0), '0.00');
      await tester.enterText(find.byType(TextField).at(1), 'Suzuki');
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Send'));
      await tester.pumpAndSettle();
      expect(api.submitted.single.$2, {'f1': 'Suzuki', 'f2': 'video', 'f3': 'AL-100', 'f4': 0, 'f5': false});
      expect(find.text('End the drive'), findsOneWidget);
    });

    testWidgets('a prefilled value stays editable', (tester) async {
      api.checklists = [fullAlcoholCheck()];
      api.prefill['c1'] = {'f2': 'video', 'f3': 'AL-100'};
      serverRules();
      await pumpHome(tester, tall: true);
      await startOnBus2(tester);
      await tester.tap(find.text('Face to face'));
      await tester.pump();
      expect(find.text('Same as last time. Change it if it is different.'), findsOneWidget);
      await tester.tap(find.text('No'));
      await tester.enterText(find.byType(TextField).at(1), 'Suzuki');
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Send'));
      await tester.pumpAndSettle();
      expect(api.submitted.single.$2['f2'], 'face_to_face');
    });

    testWidgets('a late prefill never replaces what the driver already chose', (tester) async {
      api.checklists = [fullAlcoholCheck()];
      api.prefill['c1'] = {'f2': 'video', 'f3': 'AL-100'};
      api.prefillGate = Completer();
      serverRules();
      await pumpHome(tester, tall: true);
      await startOnBus2(tester);
      await tester.tap(find.text('Phone'));
      await tester.pump();
      api.prefillGate!.complete();
      await tester.pumpAndSettle();
      expect(tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Phone')).selected, isTrue);
      expect(tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Video call')).selected, isFalse);
      expect(find.text('AL-100'), findsOneWidget);
      expect(find.text('Same as last time. Change it if it is different.'), findsOneWidget);
    });

    testWidgets('a reading above 0.00 shows a calm, private message', (tester) async {
      api.checklists = [fullAlcoholCheck()];
      api.prefill['c1'] = {'f2': 'video', 'f3': 'AL-100'};
      serverRules();
      await pumpHome(tester, tall: true);
      await startOnBus2(tester);
      await tester.tap(find.text('No'));
      await tester.enterText(find.byType(TextField).at(0), '0.15');
      await tester.enterText(find.byType(TextField).at(1), 'Suzuki');
      await tester.pump();
      expect(find.text('Noted. With this answer, the office will talk with you before you start.'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Send'));
      await tester.pumpAndSettle();
      expect(find.textContaining('The reading is above 0.00'), findsOneWidget);
      expect(find.text('If this was a mistake, answer again'), findsNothing);
      await tester.tap(find.widgetWithText(FilledButton, 'Close'));
      await tester.pumpAndSettle();
      expect(find.text('Please contact the office'), findsNothing);
      expect(tracking.log, isEmpty);
    });

    testWidgets('alcohol detected blocks calmly, without "answer again"', (tester) async {
      api.checklists = [fullAlcoholCheck()];
      api.prefill['c1'] = {'f2': 'video', 'f3': 'AL-100'};
      serverRules();
      await pumpHome(tester, tall: true);
      await startOnBus2(tester);
      await tester.tap(find.text('Yes'));
      await tester.enterText(find.byType(TextField).at(1), 'Suzuki');
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Send'));
      await tester.pumpAndSettle();
      expect(find.textContaining('With these answers, the drive cannot start right now.'), findsOneWidget);
      expect(find.text('If this was a mistake, answer again'), findsNothing);
    });
  });

  testWidgets('the office switched the kind: the check loads again and asks again', (tester) async {
    api.checklists = [fullAlcoholCheck()];
    api.prefill['c1'] = {'f2': 'video', 'f3': 'AL-100'};
    serverRules();
    await pumpHome(tester, tall: true);
    await startOnBus2(tester);
    await tester.tap(find.text('No'));
    await tester.enterText(find.byType(TextField).at(1), 'Suzuki');
    await tester.pump();
    // Meanwhile the office chose the short check: new item IDs.
    api.checklists = [shortAlcoholCheck()];
    api.failNext = const ShiftApiException(ShiftApiError.checklistChanged, 'answer for an unknown item');
    await tester.tap(find.widgetWithText(FilledButton, 'Send'));
    await tester.pumpAndSettle();
    expect(find.text('The office has just changed this check. Please answer it again.'), findsOneWidget);
    await tester.tap(find.text("Yes, that's right"));
    await tester.pumpAndSettle();
    expect(api.submitted.single.$2, {'s1': true});
    expect(find.text('End the drive'), findsOneWidget);
  });

  test('only a changed checklist counts as "changed"', () {
    expect(SupabaseShiftApi.checklistChanged('22023', 'answer for an unknown item'), isTrue);
    expect(SupabaseShiftApi.checklistChanged('22023', 'missing answer for item 0b3f'), isTrue);
    expect(SupabaseShiftApi.checklistChanged('22023', 'unknown vehicle'), isFalse);
    expect(SupabaseShiftApi.checklistChanged('22023', 'invalid answer for item 0b3f'), isFalse);
    expect(SupabaseShiftApi.checklistChanged('42501', 'answer for an unknown item'), isFalse);
  });
}
