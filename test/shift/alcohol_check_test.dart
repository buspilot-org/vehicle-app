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
import '../helpers/ja_text.dart';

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
    await tester.tap(findText('Bus 2'));
    await tester.pumpAndSettle();
  }

  group('short check', () {
    testWidgets('one big confirmation starts the drive; the reading is folded away', (tester) async {
      api.checklists = [shortAlcoholCheck()];
      serverRules();
      await pumpHome(tester);
      await startOnBus2(tester);
      // A short title instead of the long name, which was cut off.
      expect(findWidgetWithText(AppBar, 'Before driving'), findsOneWidget);
      expect(findText('Alcohol self-check before driving'), findsNothing);
      expect(findText('I have not drunk alcohol in the last 12 hours'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      // No driver, vehicle or time inputs: the record has them.
      expect(findText('Driver'), findsNothing);
      await tester.tap(findText("Yes, that's right"));
      await tester.pumpAndSettle();
      expect(api.submitted.single.$2, {'s1': true});
      expect(findText('End the drive'), findsOneWidget);
    });

    testWidgets('Japanese first, with the hours from the server', (tester) async {
      api.checklists = [shortAlcoholCheck(hours: 8)];
      serverRules();
      await pumpHome(tester, locale: const Locale('ja'));
      await startOnBus2(tester);
      expect(findWidgetWithText(AppBar, '運転前のチェック'), findsOneWidget);
      expect(findText('8時間以内にお酒を飲んでいません'), findsOneWidget);
      expect(findText('はい、そのとおりです'), findsOneWidget);
      expect(findText('いいえ、ちがいます'), findsOneWidget);
    });

    testWidgets('an optional reading of 0.00 is sent with the answer', (tester) async {
      api.checklists = [shortAlcoholCheck()];
      serverRules();
      await pumpHome(tester);
      await startOnBus2(tester);
      await tester.tap(findText('Add a detector reading (optional)'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '0.00');
      await tester.pump();
      await tester.tap(findText("Yes, that's right"));
      await tester.pumpAndSettle();
      expect(api.submitted.single.$2, {'s1': true, 's2': 0});
      expect(findText('End the drive'), findsOneWidget);
    });

    testWidgets('"No" is noted calmly; answering again starts the drive', (tester) async {
      api.checklists = [shortAlcoholCheck()];
      serverRules();
      await pumpHome(tester);
      await startOnBus2(tester);
      // "No" is a quiet text button, never the main action.
      expect(findWidgetWithText(TextButton, "No, that's not right"), findsOneWidget);
      await tester.tap(findText("No, that's not right"));
      await tester.pumpAndSettle();
      expect(api.submitted.single.$2, {'s1': false});
      expect(findText('Noted. Thank you.'), findsOneWidget);
      expect(findTextContaining('The drive cannot start right now. Please contact the office'), findsOneWidget);
      // No second message on top.
      expect(findText('Please contact the office'), findsNothing);

      await tester.tap(findText('If this was a mistake, answer again'));
      await tester.pumpAndSettle();
      await tester.tap(findText("Yes, that's right"));
      await tester.pumpAndSettle();
      expect(api.submitted.map((s) => s.$2), [
        {'s1': false},
        {'s1': true},
      ]);
      expect(findText('End the drive'), findsOneWidget);
      expect(api.startCalls, hasLength(2));
    });

    testWidgets('closing after "No" does not start and shows nothing more', (tester) async {
      api.checklists = [shortAlcoholCheck()];
      serverRules();
      await pumpHome(tester);
      await startOnBus2(tester);
      await tester.tap(findText("No, that's not right"));
      await tester.pumpAndSettle();
      await tester.tap(findWidgetWithText(FilledButton, 'Close'));
      await tester.pumpAndSettle();
      expect(findText('Please contact the office'), findsNothing);
      expect(api.startCalls, hasLength(1));
      expect(tracking.log, isEmpty);
    });

    testWidgets('a reading above 0.00 blocks without "answer again"', (tester) async {
      api.checklists = [shortAlcoholCheck()];
      serverRules();
      await pumpHome(tester);
      await startOnBus2(tester);
      await tester.tap(findText('Add a detector reading (optional)'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '0,05');
      await tester.pump();
      expect(findText('Noted. With this answer, the office will talk with you before you start.'), findsOneWidget);
      await tester.tap(findText("Yes, that's right"));
      await tester.pumpAndSettle();
      expect(api.submitted.single.$2, {'s1': true, 's2': 0.05});
      expect(findTextContaining('The reading is above 0.00'), findsOneWidget);
      expect(findText('If this was a mistake, answer again'), findsNothing);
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
      expect(findText('Please contact the office'), findsOneWidget);
      await tester.tap(findText('If you answered “No” by mistake, answer again'));
      await tester.pumpAndSettle();
      await tester.tap(findText("Yes, that's right"));
      await tester.pumpAndSettle();
      expect(api.submitted.single.$2, {'s1': true});
      expect(findText('End the drive'), findsOneWidget);
    });

    testWidgets('held twice: the second message has no "answer again"', (tester) async {
      api.checklists = [shortAlcoholCheck()];
      api.answerAgain = true;
      api.startAnswers = [
        (_) => const StartBlocked(['r0']),
      ];
      await pumpHome(tester);
      await startOnBus2(tester);
      await tester.tap(findText('If you answered “No” by mistake, answer again'));
      await tester.pumpAndSettle();
      await tester.tap(findText("Yes, that's right"));
      await tester.pumpAndSettle();
      expect(findText('Please contact the office'), findsOneWidget);
      expect(findText('If you answered “No” by mistake, answer again'), findsNothing);
    });

    testWidgets('a held start without the short check offers nothing to answer', (tester) async {
      api.checklists = [fullAlcoholCheck()];
      api.answerAgain = true;
      api.startAnswers = [
        (_) => const StartBlocked(['r0']),
      ];
      await pumpHome(tester);
      await startOnBus2(tester);
      expect(findText('Please contact the office'), findsOneWidget);
      expect(findText('If you answered “No” by mistake, answer again'), findsNothing);
    });

    testWidgets('held by something else (a reading, another item): nothing to answer again', (tester) async {
      api.checklists = [shortAlcoholCheck()];
      api.startAnswers = [(_) => const StartBlocked(['r0'])];
      await pumpHome(tester);
      await startOnBus2(tester);
      expect(findText('Please contact the office'), findsOneWidget);
      expect(findText('If you answered “No” by mistake, answer again'), findsNothing);
    });

    testWidgets('going back from the calm screen shows nothing more', (tester) async {
      api.checklists = [shortAlcoholCheck()];
      serverRules();
      await pumpHome(tester);
      await startOnBus2(tester);
      await tester.tap(findText("No, that's not right"));
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(findText('Noted. Thank you.'), findsNothing);
      expect(findText('Please contact the office'), findsNothing);
      expect(api.startCalls, hasLength(1));
    });

    testWidgets('a reading that is not a number gets a calm hint and is not sent', (tester) async {
      api.checklists = [shortAlcoholCheck()];
      serverRules();
      await pumpHome(tester);
      await startOnBus2(tester);
      await tester.tap(findText('Add a detector reading (optional)'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '0..5');
      await tester.pump();
      expect(findText('Please check the number (for example 0.00).'), findsOneWidget);
      await tester.tap(findText("Yes, that's right"));
      await tester.pumpAndSettle();
      expect(api.submitted, isEmpty);
      await tester.enterText(find.byType(TextField), '0.0');
      await tester.pump();
      await tester.tap(findText("Yes, that's right"));
      await tester.pumpAndSettle();
      expect(api.submitted.single.$2, {'s1': true, 's2': 0});
    });

    testWidgets('after work, "No" is sent and the end goes on', (tester) async {
      api.checklists = [shortAlcoholCheck(moment: ChecklistMoment.shiftEnd, id: 'c2')];
      api.vehicleList = [bus2];
      api.onSubmit = (_, a) => ChecklistResult(id: 'r1', passed: a['s1'] == true, blockingFailed: a['s1'] != true);
      await pumpHome(tester);
      await tester.tap(findText('Start the drive on Bus 2'));
      await tester.pumpAndSettle();
      await tester.tap(findText('End the drive'));
      await tester.pumpAndSettle();
      await tester.tap(findWidgetWithText(FilledButton, 'End the drive'));
      await tester.pumpAndSettle();
      expect(findWidgetWithText(AppBar, 'After driving'), findsOneWidget);
      expect(findText('I did not drink alcohol during this drive'), findsOneWidget);
      await tester.tap(findText("No, that's not right"));
      await tester.pumpAndSettle();
      // Asked once more: after work it cannot be answered again.
      expect(findText('Send “No”?'), findsOneWidget);
      await tester.tap(findText('Send “No”'));
      await tester.pumpAndSettle();
      expect(api.submitted.single.$2, {'s1': false});
      expect(findText('Noted. Thank you.'), findsNothing);
      expect(findText('Sent. Some answers need a look from the office; they will contact you if needed.'), findsOneWidget);
      await tester.tap(findText('OK'));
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
      expect(findWidgetWithText(AppBar, 'Alcohol check'), findsOneWidget);
      expect(api.calls, contains('prefill c1'));
      // Driver, vehicle and time as text.
      expect(findText('Tanaka'), findsOneWidget);
      expect(findText('Bus 2'), findsOneWidget);
      expect(findText('Date and time'), findsOneWidget);
      expect(findText('Same as last time. Change it if it is different.'), findsNWidgets(2));
      expect(findText('AL-100'), findsOneWidget);
      expect(tester.widget<ChoiceChip>(findWidgetWithText(ChoiceChip, 'Video call')).selected, isTrue);
      // What the driver enters comes first.
      final detected = tester.getTopLeft(findText('Alcohol detected')).dy;
      expect(detected, lessThan(tester.getTopLeft(findText('Method')).dy));

      await tester.tap(findText('No'));
      await tester.enterText(find.byType(TextField).at(0), '0.00');
      await tester.enterText(find.byType(TextField).at(1), 'Suzuki');
      await tester.pump();
      await tester.tap(findWidgetWithText(FilledButton, 'Send'));
      await tester.pumpAndSettle();
      expect(api.submitted.single.$2, {'f1': 'Suzuki', 'f2': 'video', 'f3': 'AL-100', 'f4': 0, 'f5': false});
      expect(findText('End the drive'), findsOneWidget);
    });

    testWidgets('a prefilled value stays editable', (tester) async {
      api.checklists = [fullAlcoholCheck()];
      api.prefill['c1'] = {'f2': 'video', 'f3': 'AL-100'};
      serverRules();
      await pumpHome(tester, tall: true);
      await startOnBus2(tester);
      await tester.tap(findText('Face to face'));
      await tester.pump();
      expect(findText('Same as last time. Change it if it is different.'), findsOneWidget);
      await tester.tap(findText('No'));
      await tester.enterText(find.byType(TextField).at(1), 'Suzuki');
      await tester.pump();
      await tester.tap(findWidgetWithText(FilledButton, 'Send'));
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
      await tester.tap(findText('Phone'));
      await tester.pump();
      api.prefillGate!.complete();
      await tester.pumpAndSettle();
      expect(tester.widget<ChoiceChip>(findWidgetWithText(ChoiceChip, 'Phone')).selected, isTrue);
      expect(tester.widget<ChoiceChip>(findWidgetWithText(ChoiceChip, 'Video call')).selected, isFalse);
      expect(findText('AL-100'), findsOneWidget);
      expect(findText('Same as last time. Change it if it is different.'), findsOneWidget);
    });

    testWidgets('a reading above 0.00 shows a calm, private message', (tester) async {
      api.checklists = [fullAlcoholCheck()];
      api.prefill['c1'] = {'f2': 'video', 'f3': 'AL-100'};
      serverRules();
      await pumpHome(tester, tall: true);
      await startOnBus2(tester);
      await tester.tap(findText('No'));
      await tester.enterText(find.byType(TextField).at(0), '0.15');
      await tester.enterText(find.byType(TextField).at(1), 'Suzuki');
      await tester.pump();
      expect(findText('Noted. With this answer, the office will talk with you before you start.'), findsOneWidget);
      await tester.tap(findWidgetWithText(FilledButton, 'Send'));
      await tester.pumpAndSettle();
      expect(findTextContaining('The reading is above 0.00'), findsOneWidget);
      expect(findText('If this was a mistake, answer again'), findsNothing);
      await tester.tap(findWidgetWithText(FilledButton, 'Close'));
      await tester.pumpAndSettle();
      expect(findText('Please contact the office'), findsNothing);
      expect(tracking.log, isEmpty);
    });

    testWidgets('alcohol detected blocks calmly, without "answer again"', (tester) async {
      api.checklists = [fullAlcoholCheck()];
      api.prefill['c1'] = {'f2': 'video', 'f3': 'AL-100'};
      serverRules();
      await pumpHome(tester, tall: true);
      await startOnBus2(tester);
      await tester.tap(findText('Yes'));
      await tester.enterText(find.byType(TextField).at(1), 'Suzuki');
      await tester.pump();
      await tester.tap(findWidgetWithText(FilledButton, 'Send'));
      await tester.pumpAndSettle();
      expect(findTextContaining('With these answers, the drive cannot start right now.'), findsOneWidget);
      expect(findText('If this was a mistake, answer again'), findsNothing);
    });
  });

  testWidgets('the office switched the kind: the check loads again and asks again', (tester) async {
    api.checklists = [fullAlcoholCheck()];
    api.prefill['c1'] = {'f2': 'video', 'f3': 'AL-100'};
    serverRules();
    await pumpHome(tester, tall: true);
    await startOnBus2(tester);
    await tester.tap(findText('No'));
    await tester.enterText(find.byType(TextField).at(1), 'Suzuki');
    await tester.pump();
    // Meanwhile the office chose the short check: new item IDs.
    api.checklists = [shortAlcoholCheck()];
    api.failNext = const ShiftApiException(ShiftApiError.checklistChanged, 'answer for an unknown item');
    await tester.tap(findWidgetWithText(FilledButton, 'Send'));
    await tester.pumpAndSettle();
    expect(findText('The office has just changed this check. Please answer it again.'), findsOneWidget);
    await tester.tap(findText("Yes, that's right"));
    await tester.pumpAndSettle();
    expect(api.submitted.single.$2, {'s1': true});
    expect(findText('End the drive'), findsOneWidget);
  });

  testWidgets('an answer the server finds too long: a plain message, the answers stay (#91)', (tester) async {
    api.checklists = [fullAlcoholCheck()];
    api.prefill['c1'] = {'f2': 'video', 'f3': 'AL-100'};
    serverRules();
    await pumpHome(tester, tall: true);
    await startOnBus2(tester);
    await tester.tap(findText('No'));
    await tester.enterText(find.byType(TextField).at(1), 'Suzuki');
    await tester.pump();
    api.failNext = const ShiftApiException(ShiftApiError.answerTooLong, 'answer too long (at most 1000 characters)');
    await tester.tap(findWidgetWithText(FilledButton, 'Send'));
    await tester.pumpAndSettle();
    expect(findText('One of your answers is too long. Please make it shorter, then press Send again.'), findsOneWidget);
    expect(find.text('Suzuki'), findsOneWidget);
    expect(api.submitted, isEmpty);
  });

  test('only a changed checklist counts as "changed"', () {
    expect(SupabaseShiftApi.checklistChanged('22023', 'answer for an unknown item'), isTrue);
    expect(SupabaseShiftApi.checklistChanged('22023', 'missing answer for item 0b3f'), isTrue);
    expect(SupabaseShiftApi.checklistChanged('22023', 'unknown vehicle'), isFalse);
    expect(SupabaseShiftApi.checklistChanged('22023', 'invalid answer for item 0b3f'), isFalse);
    expect(SupabaseShiftApi.checklistChanged('42501', 'answer for an unknown item'), isFalse);
  });
}
