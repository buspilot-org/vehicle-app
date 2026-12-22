import 'dart:async';

import 'package:buspilot_vehicle/src/setup/setup_payload.dart';
import 'package:buspilot_vehicle/src/setup/setup_store.dart';
import 'package:buspilot_vehicle/src/shift/shift_api.dart';
import 'package:buspilot_vehicle/src/shift/shift_controller.dart';
import 'package:buspilot_vehicle/src/shift/shift_home.dart';
import 'package:buspilot_vehicle/src/shift/shift_models.dart';
import 'package:buspilot_vehicle/src/shift/shift_outbox.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../helpers/ja_text.dart';
import '../helpers/localized_app.dart';
import '../helpers/shift_fakes.dart';

/// Ending a shift without signal (vehicle-app#189): the edges found in
/// review (shared phones, a send under way, refusals, the shift ended here).
void main() {
  late FakeShiftApi api;
  late FakeTracking tracking;
  late SetupStore store;
  late DateTime now;
  final endCheck = alcoholCheck(moment: ChecklistMoment.shiftEnd, id: 'c2');
  const goodAnswers = <String, Object?>{'i1': false, 'i2': 0};
  final shelf = testSetup.copyWith(phone: PhoneKind.shelf);

  setUp(() {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    api = FakeShiftApi()..checklists = [endCheck];
    tracking = FakeTracking();
    store = SetupStore();
    now = DateTime(2026, 11, 30, 7);
  });

  final made = <ShiftController>[];
  tearDown(() {
    for (final c in made) {
      c.dispose();
    }
    made.clear();
  });

  ShiftController make({SetupPayload setup = testSetup}) {
    final c = ShiftController(api: api, store: store, setup: setup, tracking: tracking, clock: () => now);
    made.add(c);
    return c;
  }

  Future<void> settle() => Future<void>.delayed(Duration.zero);

  Future<ShiftController> inShift({SetupPayload setup = testSetup}) async {
    final c = make(setup: setup);
    await c.init();
    await c.requestStart(bus2);
    await settle();
    return c;
  }

  Future<ChecklistResult> answer(ShiftController c, {Map<String, Object?> answers = goodAnswers}) async =>
      c.submitEndChecklist(endCheck, answers, shiftId: shiftId, vehicleId: 'v2', deviceId: await c.deviceId());

  OutboxItem endItem([String user = 'u1', String shift = shiftId]) =>
      OutboxItem(kind: OutboxKind.end, userId: user, shiftId: shift, clientId: newClientId(), at: DateTime(2026, 11, 30, 17));

  group('shared phones', () {
    test('signed out with the end still waiting: the person who signs in next is not signed out', () async {
      final c = await inShift(setup: shelf);
      api.offline = true;
      await c.endShift();
      expect(api.user, 'u1', reason: 'kept for the end');
      // Someone signs out by hand (the send before it fails).
      await c.signOut();
      expect(await store.sessionKeptFor(), isNull);
      // The next day, the same driver signs in with signal.
      api.offline = false;
      await c.verifyCode('a@example.org', '123456');
      expect(api.ended, [shiftId], reason: 'sent with their session');
      expect(api.user, 'u1');
      expect(c.phase, ShiftPhase.checkIn);
    });

    test('a start on a phone kept only for the end: sends it and signs out, no start as that person', () async {
      final c = await inShift(setup: shelf);
      api.offline = true;
      await c.endShift();
      api.offline = false;
      await expectLater(c.requestStart(bus2), throwsA(isA<ShiftApiException>().having((e) => e.error, 'error', ShiftApiError.signedOut)));
      expect(api.ended, [shiftId]);
      expect(api.startCalls, hasLength(1), reason: 'only the first drive');
      expect(c.phase, ShiftPhase.signedOut);
    });

    test('still no signal: the start says so and nothing starts', () async {
      final c = await inShift(setup: shelf);
      api.offline = true;
      await c.endShift();
      api.endShiftFailures = 1;
      api.offline = false;
      await expectLater(c.requestStart(bus2), throwsA(isA<ShiftApiException>().having((e) => e.error, 'error', ShiftApiError.network)));
      expect(api.startCalls, hasLength(1));
      expect(api.user, 'u1');
    });

    test('a sign-out while the check-in loads leaves the sign-in, not the check-in', () async {
      final c = await inShift(setup: shelf);
      api.offline = true;
      await c.endShift();
      api.offline = false;
      final gate = api.bookingsGate = Completer<void>();
      final refresh = c.refreshCheckIn();
      await settle();
      await c.signOut();
      gate.complete();
      await refresh;
      expect(c.phase, ShiftPhase.signedOut);
    });
  });

  test('an end added while a send is under way is sent too, and nothing is lost', () async {
    final outbox = ShiftOutbox(null, () => now);
    await outbox.add(endItem('u1', 'shift-a'));
    final gate = api.endGate = Completer<void>();
    final flush = outbox.flush(api, 'u1');
    await settle();
    await outbox.add(endItem('u1', 'shift-b'));
    gate.complete();
    expect(await flush, isTrue);
    expect(api.ended, ['shift-a', 'shift-b']);
    expect(await outbox.items(), isEmpty);
  });

  test('server busy keeps the item; a refusal (23505) drops it with a note', () async {
    final outbox = ShiftOutbox(null, () => now);
    await outbox.add(
      OutboxItem(
        kind: OutboxKind.checklist,
        userId: 'u1',
        shiftId: shiftId,
        clientId: newClientId(),
        at: DateTime(2026, 11, 30, 17),
        checklistId: 'c2',
        vehicleId: 'v2',
        answers: goodAnswers,
      ),
    );
    api.failNext = const ShiftApiException(ShiftApiError.serverBusy, '40001');
    expect(await outbox.flush(api, 'u1'), isFalse);
    expect(await outbox.items(), hasLength(1));
    expect(await outbox.undelivered('u1'), isFalse);
    api.failNext = const ShiftApiException(ShiftApiError.other, 'checklist run ID already used');
    expect(await outbox.flush(api, 'u1'), isTrue);
    expect(await outbox.items(), isEmpty);
    expect(await outbox.undelivered('u1'), isTrue);
  });

  test('a refused end-of-drive check: a calm note on the check-in, closed by the driver', () async {
    final c = await inShift();
    api.offline = true;
    await answer(c);
    await c.endShift();
    api.offline = false;
    api.failNext = const ShiftApiException(ShiftApiError.checklistChanged);
    await c.sendWaiting();
    expect(api.ended, [shiftId]);
    expect(c.endWaiting, isFalse);
    expect(c.endCheckUndelivered, isTrue);
    await c.dismissUndelivered();
    expect(c.endCheckUndelivered, isFalse);
  });

  test('the kept end checklists are read again after 30 min', () async {
    final c = await inShift();
    expect(api.checklistsForCalls, 1);
    now = DateTime(2026, 11, 30, 7, 10);
    await c.checkShift();
    await settle();
    expect(api.checklistsForCalls, 1);
    now = DateTime(2026, 11, 30, 7, 31);
    api.checklists = [shortAlcoholCheck(moment: ChecklistMoment.shiftEnd, id: 'c3')];
    await c.checkShift();
    await settle();
    expect(api.checklistsForCalls, 2);
    api.offline = true;
    expect((await c.keptEndChecklists())?.single.id, 'c3');
  });

  group('a shift whose end waits is ended on this phone', () {
    test('restart: the end cannot be sent, but the server still lists the shift as open', () async {
      final first = await inShift();
      api.offline = true;
      await first.endShift();
      first.dispose();
      made.remove(first);
      api.offline = false;
      api.endShiftFailures = 5;
      api.open = MyShift(api.shifts[shiftId]!, CrewRole.driver);
      tracking.log.clear();
      final c = make();
      await c.init();
      expect(c.phase, ShiftPhase.checkIn);
      expect(c.shift, isNull);
      expect(tracking.running, isFalse);
      expect(tracking.log.where((x) => x.startsWith('start') || x.startsWith('resume')), isEmpty);
      expect(c.endWaiting, isTrue);
    });

    test('a start in its way: the end is sent, then the start is tried again', () async {
      final c = await inShift();
      api.offline = true;
      await c.endShift();
      api.offline = false;
      // The send before the start fails, the next one works.
      api.endShiftFailures = 1;
      api.startAnswers = [
        (call) => ShiftStarted(testShift(device: call.deviceId)),
        (_) => ShiftConflict(deviceInShift: true, openShift: OpenShift(id: shiftId, vehicleName: 'Bus 2', startedAt: DateTime(2026, 11, 30, 7, 40))),
        (call) => ShiftStarted(testShift(id: 'next', device: call.deviceId)),
      ];
      final r = await c.requestStart(bus2);
      expect(r, isA<ShiftStarted>());
      expect(api.ended, [shiftId]);
      expect(c.shift?.id, 'next');
    });

    test('an assistant who left offline and joins again stays on the crew', () async {
      final c = make();
      await c.init();
      await c.join(shiftId);
      api.offline = true;
      await c.endShift();
      api.offline = false;
      await c.join(shiftId);
      expect(api.ended, [shiftId], reason: 'the leave went first');
      expect(c.crewRole, CrewRole.assistant);
      expect(c.phase, ShiftPhase.inShift);
      expect(await c.outbox.items(), isEmpty);
    });
  });

  group('items older than 7 days (vehicle-app#192)', () {
    /// A checklist run and the end, made without signal at 17:00 on
    /// 30 November; the app starts again at [later] with signal.
    Future<ShiftController> restartAt(DateTime later, {bool checklist = true}) async {
      final first = await inShift();
      api.offline = true;
      now = DateTime(2026, 11, 30, 17);
      if (checklist) await answer(first);
      await first.endShift();
      first.dispose();
      made.remove(first);
      api.offline = false;
      now = later;
      final c = make();
      await c.init();
      return c;
    }

    test('dropped, with the not-delivered note for the checklist run', () async {
      final c = await restartAt(DateTime(2026, 12, 7, 17, 1));
      expect(api.submitted, isEmpty);
      expect(api.ended, isEmpty);
      expect(await c.outbox.items(), isEmpty);
      expect(c.endWaiting, isFalse);
      expect(c.endCheckUndelivered, isTrue);
    });

    test('a dropped end alone leaves no note', () async {
      final c = await restartAt(DateTime(2026, 12, 8), checklist: false);
      expect(api.ended, isEmpty);
      expect(await c.outbox.items(), isEmpty);
      expect(c.endCheckUndelivered, isFalse);
    });

    test('6 days old: still sent', () async {
      final c = await restartAt(DateTime(2026, 12, 6, 17));
      expect(api.submittedRuns.single.checkedAt, DateTime(2026, 11, 30, 17));
      expect(api.endedAts.single, DateTime(2026, 11, 30, 17));
      expect(await c.outbox.items(), isEmpty);
      expect(c.endCheckUndelivered, isFalse);
    });
  });

  test('worked out on the phone as the server does: an unanswered blocking item fails, the detector reading not', () {
    const list = Checklist(
      id: 'c9',
      name: 'Alcohol',
      moment: ChecklistMoment.shiftEnd,
      template: 'alcohol_check',
      items: [
        ChecklistItem(id: 'a', label: 'ok', kind: ItemKind.yesNo, expected: true, blocksStart: true),
        ChecklistItem(id: 'b', label: 'note', kind: ItemKind.text, required: false, blocksStart: true),
        ChecklistItem(id: 'r', key: 'reading', label: 'reading', kind: ItemKind.number, required: false, blocksStart: true),
      ],
    );
    final r = localChecklistResult(list, {'a': true}, 'id');
    expect(r.failedItems, ['b']);
    expect(r.blockingFailed, isTrue);
    expect(r.queued, isTrue);
    expect(localChecklistResult(list, {'a': true, 'b': 'fine'}, 'id').passed, isTrue);
  });

  testWidgets('a failed answer kept on the phone says "saved", not "sent"', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    api.vehicleList = [bus2];
    final c = ShiftController(api: api, store: store, setup: testSetup, tracking: tracking, clock: () => now);
    addTearDown(c.dispose);
    await tester.pumpWidget(localizedApp(ShiftHome(controller: c, permissions: const GrantedPermissions()), branded: true));
    await tester.pumpAndSettle();
    await tester.tap(findText('Start the drive on Bus 2'));
    await tester.pumpAndSettle();
    api.offline = true;
    await tester.tap(findText('End the drive'));
    await tester.pumpAndSettle();
    await tester.tap(findWidgetWithText(FilledButton, 'End the drive'));
    await tester.pumpAndSettle();
    await tester.tap(findText('Yes'));
    await tester.enterText(find.byType(TextField), '0');
    await tester.pump();
    await tester.tap(findWidgetWithText(FilledButton, 'Send'));
    await tester.pumpAndSettle();
    expect(
      findText('Saved on this phone. Some answers need a look from the office; they will see them once there is signal.'),
      findsOneWidget,
    );
    await tester.tap(findText('OK'));
    await tester.pumpAndSettle();
    expect(findText('Your drive has ended. It will be sent when there is signal.'), findsOneWidget);
    api.offline = false;
    await c.sendWaiting();
    await tester.pumpAndSettle();
    expect(api.ended, [shiftId]);
  });
}
