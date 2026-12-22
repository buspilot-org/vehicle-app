import 'dart:convert';

import 'package:buspilot_vehicle/src/setup/setup_payload.dart';
import 'package:buspilot_vehicle/src/setup/setup_store.dart';
import 'package:buspilot_vehicle/src/shift/shift_api.dart';
import 'package:buspilot_vehicle/src/shift/shift_controller.dart';
import 'package:buspilot_vehicle/src/shift/shift_home.dart';
import 'package:buspilot_vehicle/src/shift/shift_models.dart';
import 'package:buspilot_vehicle/src/shift/shift_outbox.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../helpers/ja_text.dart';
import '../helpers/localized_app.dart';
import '../helpers/shift_fakes.dart';

/// Ending a shift without signal (vehicle-app#189).
void main() {
  late FakeShiftApi api;
  late FakeTracking tracking;
  late SetupStore store;
  late DateTime now;
  final uuid = RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$');
  final endCheck = alcoholCheck(moment: ChecklistMoment.shiftEnd, id: 'c2');
  const goodAnswers = <String, Object?>{'i1': false, 'i2': 0};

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

  /// Lets the background read of the end checklists finish.
  Future<void> settle() => Future<void>.delayed(Duration.zero);

  /// A driver in a shift on Bus 2, the end checklists kept.
  Future<ShiftController> inShift({SetupPayload setup = testSetup}) async {
    final c = make(setup: setup);
    await c.init();
    await c.requestStart(bus2);
    await settle();
    return c;
  }

  Future<ChecklistResult> answer(ShiftController c, {Map<String, Object?> answers = goodAnswers}) async =>
      c.submitEndChecklist(endCheck, answers, shiftId: shiftId, vehicleId: 'v2', deviceId: await c.deviceId());

  test('offline end, then online: the checklist first, then the end, with the driver\'s times', () async {
    final c = await inShift();
    api.offline = true;
    // The checklists cannot be read now: the ones kept at the start.
    expect((await c.keptEndChecklists())?.single.id, 'c2');
    now = DateTime(2026, 11, 30, 17);
    final r = await answer(c);
    expect(r.id, matches(uuid));
    expect(r.passed, isTrue);
    now = DateTime(2026, 11, 30, 17, 1);
    await c.endShift();
    expect(c.phase, ShiftPhase.checkIn);
    expect(tracking.running, isFalse, reason: 'tracking stops at once');
    expect(c.endWaiting, isTrue);
    expect(c.leaveWaiting, isFalse);
    expect(c.endedElsewhere, isNull);
    expect(await store.currentShiftId(), isNull);
    expect(await store.keptShift('u1'), isNull, reason: 'an offline restart does not show the ended shift');
    expect(await store.keptEndChecklists('u1'), isNull);
    expect(api.submitted, isEmpty);
    expect(api.ended, isEmpty);

    api.offline = false;
    now = DateTime(2026, 11, 30, 17, 30);
    await c.sendWaiting();
    expect(api.calls.where((x) => x.startsWith('submitChecklist') || x.startsWith('endShift')), ['submitChecklist c2', 'endShift $shiftId']);
    expect(api.submitted.single.$2, goodAnswers);
    expect(api.submitted.single.$3, shiftId);
    expect(api.submittedRuns.single.clientId, r.id);
    expect(api.submittedRuns.single.checkedAt, DateTime(2026, 11, 30, 17));
    expect(api.endedAts.single, DateTime(2026, 11, 30, 17, 1));
    expect(c.endWaiting, isFalse);
    expect(await c.outbox.items(), isEmpty);
  });

  test('the online path sends the time of the tap and a run ID', () async {
    final c = await inShift();
    now = DateTime(2026, 11, 30, 17, 5);
    final r = await answer(c);
    expect(api.submittedRuns.single.clientId, matches(uuid));
    expect(api.submittedRuns.single.checkedAt, now);
    expect(r.id, 'r1', reason: 'the server\'s result');
    await c.endShift();
    expect(api.endedAts.single, DateTime(2026, 11, 30, 17, 5));
    expect(c.endWaiting, isFalse);
  });

  test('a lost reply: sent again with the same run ID, recorded once', () async {
    final c = await inShift();
    api.loseNextReply = true;
    final r = await answer(c);
    expect(api.submitted, hasLength(1), reason: 'the server recorded it');
    expect(r.queued, isTrue);
    expect(await c.outbox.items(), hasLength(1));
    expect(c.endWaiting, isFalse, reason: 'the drive has not ended yet');
    api.loseNextReply = true;
    await c.endShift();
    expect(c.phase, ShiftPhase.checkIn);
    expect(api.ended, [shiftId]);
    await c.sendWaiting();
    expect(api.calls.where((x) => x.startsWith('submitChecklist')), hasLength(2));
    expect(api.submitted, hasLength(1));
    expect(api.submittedRuns.single.clientId, r.id);
    // Sent again: the shift already ended.
    expect(api.calls.where((x) => x.startsWith('endShift')), hasLength(2));
    expect(api.ended, [shiftId]);
    expect(c.endWaiting, isFalse);
  });

  test('killed and restarted with items waiting: sent after the next load', () async {
    final first = await inShift();
    api.offline = true;
    now = DateTime(2026, 11, 30, 17);
    final r = await answer(first);
    await first.endShift();
    expect(first.endWaiting, isTrue);
    first.dispose();
    made.remove(first);

    // Still offline at the restart: the note, the check-in, no shift.
    final offline = make();
    await offline.init();
    expect(offline.endWaiting, isTrue);
    expect(offline.phase, ShiftPhase.checkIn);
    expect(offline.shift, isNull);
    expect(tracking.running, isFalse);
    offline.dispose();
    made.remove(offline);

    api.offline = false;
    final c = make();
    await c.init();
    expect(api.submittedRuns.single.clientId, r.id);
    expect(api.endedAts.single, DateTime(2026, 11, 30, 17));
    expect(c.endWaiting, isFalse);
    expect(c.phase, ShiftPhase.checkIn);
  });

  test('an assistant leaving without signal goes the same way', () async {
    final c = make();
    await c.init();
    await c.join(shiftId);
    expect(c.crewRole, CrewRole.assistant);
    api.offline = true;
    now = DateTime(2026, 11, 30, 12);
    await c.endShift();
    expect(c.phase, ShiftPhase.checkIn);
    expect(c.endWaiting, isTrue);
    expect(c.leaveWaiting, isTrue);
    api.offline = false;
    await c.sendWaiting();
    expect(api.ended, [shiftId]);
    expect(api.endedAts.single, DateTime(2026, 11, 30, 12));
    expect(c.endWaiting, isFalse);
  });

  test('a shared phone keeps the session until the end is sent, then signs out', () async {
    final c = await inShift(setup: testSetup.copyWith(phone: PhoneKind.shelf));
    api.offline = true;
    await answer(c);
    await c.endShift();
    expect(api.calls, isNot(contains('signOut')));
    expect(api.user, 'u1');
    expect(c.phase, ShiftPhase.checkIn);
    // Still no signal: nothing changes.
    await c.sendWaiting();
    expect(api.user, 'u1');
    api.offline = false;
    await c.sendWaiting();
    expect(api.ended, [shiftId]);
    expect(api.calls.indexOf('signOut'), greaterThan(api.calls.indexOf('endShift $shiftId')));
    expect(c.phase, ShiftPhase.signedOut);
  });

  test('a shared phone restarted with an end waiting: sent at the load, then signed out', () async {
    final first = await inShift(setup: testSetup.copyWith(phone: PhoneKind.shelf));
    api.offline = true;
    await first.endShift();
    first.dispose();
    made.remove(first);
    api.offline = false;
    final c = make(setup: testSetup.copyWith(phone: PhoneKind.shelf));
    await c.init();
    expect(api.ended, [shiftId]);
    expect(c.phase, ShiftPhase.signedOut);
  });

  test('a shared phone with nothing waiting: a sign-in is not signed out', () async {
    final c = make(setup: testSetup.copyWith(phone: PhoneKind.shelf));
    await c.init();
    expect(c.phase, ShiftPhase.checkIn);
    expect(api.calls, isNot(contains('signOut')));
  });

  test('refused for good: dropped with a note; ended in Office meanwhile counts as done', () async {
    final c = await inShift();
    api.offline = true;
    await answer(c);
    await c.endShift();
    api.offline = false;
    // The checklist is refused (the office switched it off); the end finds
    // the shift already ended in Office.
    api.failNext = const ShiftApiException(ShiftApiError.other, 'checklist is not active');
    api.alreadyEnded.add(shiftId);
    await c.sendWaiting();
    expect(api.submitted, isEmpty);
    expect(api.calls, contains('endShift $shiftId'));
    expect(c.endWaiting, isFalse);
    expect(await c.outbox.items(), isEmpty);
  });

  test('a new start while an end waits: sent first, then the start', () async {
    final c = await inShift();
    api.offline = true;
    await c.endShift();
    api.offline = false;
    await c.requestStart(bus2);
    expect(api.ended, [shiftId]);
    expect(api.startCalls, hasLength(2));
    expect(c.phase, ShiftPhase.inShift);
    expect(c.endWaiting, isFalse);
  });

  test('another person\'s items wait for their session', () async {
    final c = await inShift();
    api.offline = true;
    await c.endShift();
    await c.signOut();
    api.offline = false;
    api.signInUser = 'u2';
    await c.verifyCode('b@example.org', '123456');
    expect(api.ended, isEmpty);
    expect(c.endWaiting, isFalse);
    expect((await c.outbox.items()).single.userId, 'u1');
  });

  group('OutboxSender', () {
    test('tries again after 30 s, then longer, up to 5 min', () {
      fakeAsync((async) {
        final outbox = ShiftOutbox(null, () => now);
        final sender = OutboxSender(outbox: outbox, api: api, onChanged: () {});
        api.offline = true;
        sender.add(OutboxItem(kind: OutboxKind.end, userId: 'u1', shiftId: shiftId, clientId: newClientId(), at: DateTime(2026, 11, 30, 17)));
        async.flushMicrotasks();
        expect(sender.waiting, isTrue);
        int tries() => api.endShiftTries;
        async.elapse(const Duration(seconds: 29));
        expect(tries(), 0);
        async.elapse(const Duration(seconds: 1));
        expect(tries(), 1);
        async.elapse(const Duration(seconds: 60));
        expect(tries(), 2);
        async.elapse(const Duration(minutes: 2));
        expect(tries(), 3);
        async.elapse(const Duration(minutes: 4));
        expect(tries(), 4);
        async.elapse(const Duration(minutes: 5));
        expect(tries(), 5, reason: 'at most every 5 min');
        api.offline = false;
        async.elapse(const Duration(minutes: 5));
        expect(api.ended, [shiftId]);
        expect(sender.waiting, isFalse);
        expect(sender.retrying, isFalse);
        sender.dispose();
      });
    });

    test('dispose stops the retries', () {
      fakeAsync((async) {
        final sender = OutboxSender(outbox: ShiftOutbox(null, () => now), api: api, onChanged: () {});
        api.offline = true;
        sender.add(OutboxItem(kind: OutboxKind.end, userId: 'u1', shiftId: shiftId, clientId: newClientId(), at: DateTime(2026, 11, 30, 17)));
        async.flushMicrotasks();
        sender.dispose();
        async.elapse(const Duration(minutes: 10));
        expect(api.calls, isEmpty);
      });
    });
  });

  test('a broken entry is skipped, the others kept in order', () async {
    final outbox = ShiftOutbox(null, () => now);
    final a = OutboxItem(
      kind: OutboxKind.checklist,
      userId: 'u1',
      shiftId: shiftId,
      clientId: newClientId(),
      at: DateTime(2026, 11, 30, 17),
      checklistId: 'c2',
      vehicleId: 'v2',
      answers: goodAnswers,
    );
    final b = OutboxItem(kind: OutboxKind.end, userId: 'u1', shiftId: shiftId, clientId: newClientId(), at: DateTime(2026, 11, 30, 17, 1));
    await outbox.add(a);
    await outbox.add(b);
    final items = await outbox.items();
    expect(items.map((i) => i.kind), [OutboxKind.checklist, OutboxKind.end]);
    expect(items.first.answers, goodAnswers);
    expect(items.first.at, DateTime(2026, 11, 30, 17));
    expect(OutboxItem.fromJson({'kind': 'checklist', 'user': 'u1', 'shift': shiftId, 'client': 'x', 'at': '2026-11-30T08:00:00Z'}), isNull);
  });

  test('worked out on the phone: a failed answer fails, conservatively', () {
    expect(localChecklistResult(endCheck, goodAnswers, 'id').passed, isTrue);
    final failed = localChecklistResult(endCheck, {'i1': true, 'i2': 0.2}, 'id');
    expect(failed.passed, isFalse);
    expect(failed.blockingFailed, isTrue);
    expect(failed.failedItems, ['i1']);
    expect(localChecklistResult(endCheck, {'i2': 0}, 'id').passed, isFalse, reason: 'a required answer missing');
  });

  test('a checklist kept on the phone reads back the same', () {
    final back = Checklist.fromJson(shortAlcoholCheck(moment: ChecklistMoment.shiftEnd).toKept());
    final orig = shortAlcoholCheck(moment: ChecklistMoment.shiftEnd);
    expect(back.alcoholKind, AlcoholCheckKind.short);
    expect(back.moment, ChecklistMoment.shiftEnd);
    String items(Checklist l) => [for (final i in l.items) '${i.id} ${i.key} ${i.kind} ${i.required} ${jsonEncode(i.expected)} ${i.blocksStart} ${i.prefill}'].join('\n');
    expect(items(back), items(orig));
  });

  testWidgets('the screens: the end checklist and the end without signal, then a calm note', (tester) async {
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
    await tester.tap(findText('No'));
    await tester.enterText(find.byType(TextField), '0');
    await tester.pump();
    await tester.tap(findWidgetWithText(FilledButton, 'Send'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('end-waiting')), findsOneWidget);
    expect(findText('Your drive has ended. It will be sent when there is signal.'), findsOneWidget);
    expect(tracking.running, isFalse);
    expect(api.ended, isEmpty);
    // Signal again: sent, the note goes away.
    api.offline = false;
    await c.sendWaiting();
    await tester.pumpAndSettle();
    expect(api.submitted.single.$1, 'c2');
    expect(api.ended, [shiftId]);
    expect(find.byKey(const Key('end-waiting')), findsNothing);
  });
}
