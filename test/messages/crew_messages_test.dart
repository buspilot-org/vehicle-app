import 'dart:async';

import 'package:buspilot_vehicle/src/messages/crew_messages.dart';
import 'package:buspilot_vehicle/src/messages/messages_models.dart';
import 'package:buspilot_vehicle/src/messages/my_shifts.dart';
import 'package:buspilot_vehicle/src/messages/push_service.dart';
import 'package:buspilot_vehicle/src/shift/shift_api.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../helpers/message_fakes.dart';
import '../helpers/shift_fakes.dart';

/// Who gets this phone's pushes, and what is kept of the messages
/// (vehicle-app#213, #214).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late FakeShiftApi shiftApi;
  late FakeMessagesApi api;
  late FakePush push;
  late CrewMessages m;

  setUp(() {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    shiftApi = FakeShiftApi();
    api = FakeMessagesApi(shiftApi);
    push = FakePush();
    m = fakeMessages(api, push);
  });
  tearDown(() => m.dispose());

  Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 5));
  Future<bool> held() async => await SharedPreferencesAsync().getBool(CrewPush.key) == true;

  test('another plan than at the last read is told once, a seen mark is not (vehicle-app#224)', () async {
    var told = 0;
    m.onPlanNews = () async => told++;
    api.shiftList = [testUpcoming('a')];
    m.signedIn('u1');
    await settle();
    await m.shifts.refresh();
    expect(told, 0, reason: 'the start page was just read');
    // Moved by the person themselves in Office: no change to mark, no push.
    api.shiftList = [testUpcoming('a', day: 2)];
    await m.shifts.refresh();
    await m.shifts.refresh();
    expect(told, 1);
    api.shiftList = [testUpcoming('a', day: 2, change: PlanChangeKind.cancelled)];
    await m.shifts.refresh();
    expect(told, 2);
    await m.shifts.seen(['c-a']);
    await m.shifts.refresh();
    expect(told, 2);
  });

  test('my shifts opened before the first answer is there: told when it is another plan', () async {
    var told = 0;
    m.onPlanNews = () async => told++;
    api.shiftList = [testUpcoming('a')];
    final first = api.shiftsGate = Completer<void>();
    m.signedIn('u1');
    await settle();
    api
      ..shiftsGate = null
      ..shiftList = [testUpcoming('b')];
    await m.shifts.refresh();
    first.complete();
    await settle();
    expect(told, 1);
    expect(m.shifts.shifts.single.id, 'b');
  });

  test('the first read after one that failed counts as another plan', () async {
    var told = 0;
    m.onPlanNews = () async => told++;
    api.offline = true;
    m.signedIn('u1');
    await settle();
    api
      ..offline = false
      ..shiftList = [testUpcoming('a')];
    await m.shifts.refresh();
    expect(told, 1);
  });

  group('push', () {
    test('registered once for the person, again in another language', () async {
      m.signedIn('u1');
      m.signedIn('u1');
      await settle();
      expect(api.calls, ['register u1 t1 ja']);
      m.setLanguage('en', 'Notices');
      m.setLanguage('en', 'Notices');
      await settle();
      expect(api.calls, ['register u1 t1 ja', 'register u1 t1 en']);
      expect(push.channels, ['Notices']);
    });

    test('the phone names its target after every question: no endless round', () async {
      m.signedIn('u1');
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(push.asked, 1);
      expect(api.calls, hasLength(1));
    });

    test('the same person signed in again: a new session, so told again', () async {
      m.signedIn('u1');
      await settle();
      m.newSignIn();
      m.signedIn('u1');
      await settle();
      expect(api.calls, ['register u1 t1 ja', 'register u1 t1 ja']);
    });

    test('not known yet who is signed in: the target is kept', () async {
      m.resumed();
      await settle();
      expect(push.unregistered, 0);
    });

    test('sign-out: off the server while still signed in, and given up on the phone', () async {
      m.signedIn('u1');
      await settle();
      await m.leaving();
      expect(api.calls.last, 'remove u1');
      expect(api.targets, isEmpty);
      expect(push.unregistered, 1);
      expect(await held(), isFalse);
      shiftApi.user = null;
      m.signedOut();
      await settle();
      expect(push.unregistered, 1);
    });

    test('sign-out without signal: given up later, until it worked', () async {
      m.signedIn('u1');
      await settle();
      api.offline = true;
      push.mayUnregister = false;
      await m.leaving();
      expect(await held(), isTrue);
      shiftApi.user = null;
      m.signedOut();
      await settle();
      push.mayUnregister = true;
      m.resumed();
      await settle();
      expect(await held(), isFalse);
      final n = push.unregistered;
      m.resumed();
      await settle();
      expect(push.unregistered, n);
    });

    test('a session that ended by itself gives the target up too', () async {
      m.signedIn('u1');
      await settle();
      shiftApi.user = null;
      m.signedOut();
      m.signedOut();
      await settle();
      expect(push.unregistered, 1);
      expect(m.user, isNull);
    });

    test('the next person on a shared phone: registered after the last one is off', () async {
      m.signedIn('u1');
      await settle();
      final leaving = m.leaving();
      shiftApi.user = 'u2';
      m.signedIn('u2');
      await leaving;
      await settle();
      expect(api.calls.last, 'register u2 t1 ja');
      expect(push.unregistered, 1);
      expect(await held(), isTrue);
    });

    test('signed out while the target is read: not registered', () async {
      final p = CrewPush(Future.value(push));
      var told = 0;
      expect(await p.register((_) async => told++, who: 'u1 ja', still: () => false), isFalse);
      expect(told, 0);
    });

    test('not allowed to notify, or no signal: tried again when the app comes back', () async {
      push.target = null;
      m.signedIn('u1');
      await settle();
      expect(api.calls, isEmpty);
      push.target = 't2';
      m.resumed();
      await settle();
      expect(api.calls, ['register u1 t2 ja']);
      push.target = 't3';
      push.refreshed.add('t3');
      await settle();
      expect(api.calls.last, 'register u1 t3 ja');
    });
  });

  group('notices', () {
    test('a tap on the notification that started the app counts once the person is known', () async {
      await settle();
      push.openedNow.add(PushNews.notice);
      await settle();
      expect(m.takeOpen(), isNull);
      m.signedIn('u1');
      expect(m.takeOpen(), PushNews.notice);
    });

    test('one was taken back meanwhile: the others still count as read', () async {
      api.noticeList = [testNotice('n1'), testNotice('n2')];
      m.signedIn('u1');
      await settle();
      api.withdrawn = {'n1'};
      await m.markRead();
      expect(m.notices.single.id, 'n2');
      expect(m.unread, 0);
    });

    test('refused for good: asked twice, not without end; again when the page opens', () async {
      api
        ..noticeList = [testNotice('n1')]
        ..refuseReads = true;
      m.signedIn('u1');
      await settle();
      // As the page does: every change marks again.
      m.addListener(() => unawaited(m.markRead()));
      int asked() => api.calls.where((c) => c == 'read n1').length;
      await m.markRead(opened: true);
      await settle();
      expect(asked(), 2);
      api.refuseReads = false;
      await m.markRead(opened: true);
      expect(m.unread, 0);
    });

    test('a text typed before the person was known stays theirs only', () async {
      m.noteDraft = (userId: 'u1', shiftId: shiftId, text: 'x');
      m.signedIn('u1');
      expect(m.noteDraft?.text, 'x');
      shiftApi.user = 'u2';
      m.signedIn('u2');
      expect(m.noteDraft, isNull);
    });

    test('a push while the app is open reads the list; nothing is asked to open', () async {
      m.signedIn('u1');
      await settle();
      api.noticeList = [testNotice('n1'), testNotice('n2', read: true)];
      push.arrivedNow.add(PushNews.notice);
      await settle();
      expect(m.unread, 1);
      expect(m.takeOpen(), isNull);
      push.openedNow.add(PushNews.notice);
      await settle();
      expect(m.takeOpen(), PushNews.notice);
      expect(m.takeOpen(), isNull);
      await m.markRead();
      expect(m.unread, 0);
    });

    test('an answer for the last person is never shown to the next', () async {
      api
        ..noticeList = [testNotice('n1', forMe: true)]
        ..noticesGate = Completer<void>();
      m.signedIn('u1');
      await settle();
      final gate = api.noticesGate!;
      api
        ..noticeList = []
        ..noticesGate = null;
      shiftApi.user = 'u2';
      m.signedIn('u2');
      gate.complete();
      await settle();
      expect(m.notices, isEmpty);
    });

    test('no signal keeps what is shown', () async {
      api.noticeList = [testNotice('n1')];
      m.signedIn('u1');
      await settle();
      api.offline = true;
      await m.refresh();
      await m.markRead();
      expect(m.unread, 1);
    });

    test('sign-out drops everything, also a note not sent yet', () async {
      api.noticeList = [testNotice('n1')];
      m.signedIn('u1');
      await settle();
      m.noteDraft = (userId: 'u1', shiftId: shiftId, text: 'x');
      await m.leaving();
      expect(m.notices, isEmpty);
      expect(m.noteDraft, isNull);
    });
  });

  group('late message', () {
    test('waits, then is out; the same choice after a lost answer keeps its ID', () {
      fakeAsync((async) {
        final t = DateTime(2026, 11, 30, 8);
        final late = fakeMessages(api, push, clock: () => t.add(async.elapsed));
        late.signedIn('u1');
        async.flushMicrotasks();
        late.showTrip('t');
        async.flushMicrotasks();
        api.loseReply = true;
        Object? error;
        unawaited(late.sendLate('t', 10, LateReason.traffic).then<void>((_) {}, onError: (Object e) => error = e));
        async.flushMicrotasks();
        expect((error! as ShiftApiException).error, ShiftApiError.network);
        unawaited(late.sendLate('t', 10, LateReason.traffic));
        async.flushMicrotasks();
        expect(api.lateIds.toSet(), hasLength(1));
        final id = late.late!.id;
        LateMessage row(LateState state) => LateMessage(id: id, tripId: 't', minutes: 10, at: t, state: state);
        // Never told as out before the server says so.
        api.lateNow = row(LateState.waiting);
        async.elapse(const Duration(minutes: 5));
        expect(late.late!.state, LateState.waiting);
        api.lateNow = row(LateState.out);
        async.elapse(CrewMessages.askAgain);
        expect(late.late!.state, LateState.out);
        unawaited(late.sendLate('t', 15, LateReason.traffic));
        async.flushMicrotasks();
        expect(api.lateIds.toSet(), hasLength(2));
        late.dispose();
        async.flushTimers();
      });
    });

    test('taken back: the one it would have replaced shows again', () async {
      m.signedIn('u1');
      m.showTrip('t');
      await settle();
      await m.sendLate('t', 10, LateReason.other);
      final sent = m.late!;
      expect(await m.withdrawLate(sent), 'not_sent');
      expect(m.late, isNull);
      api.lateNow = LateMessage(id: 'old', tripId: 't', minutes: 5, at: DateTime(2026), state: LateState.out);
      await m.refresh();
      expect(m.late!.minutes, 5);
      m.showTrip(null);
      expect(m.late, isNull);
    });

    test('it arrived with an earlier try: shown as the server has it', () async {
      m.signedIn('u1');
      m.showTrip('t');
      await settle();
      api.loseReply = true;
      await m.sendLate('t', 10, LateReason.traffic).then<void>((_) {}, onError: (_) {});
      api
        ..lateNow = LateMessage(id: api.lateIds.first, tripId: 't', minutes: 10, at: DateTime(2026), state: LateState.out)
        ..lateAnswer = LateStatus.alreadySent;
      await m.sendLate('t', 10, LateReason.traffic);
      expect(m.late!.state, LateState.out);
      expect(m.late!.at, DateTime(2026));
    });

    test('taken back after a lost answer: the same choice is a new message', () async {
      m.signedIn('u1');
      m.showTrip('t');
      await settle();
      api
        ..loseReply = true
        ..lateNow = LateMessage(id: 'x', tripId: 't', minutes: 10, at: DateTime(2026), state: LateState.out);
      await m.sendLate('t', 10, LateReason.traffic).then<void>((_) {}, onError: (_) {});
      await settle();
      await m.withdrawLate(m.late!);
      await m.sendLate('t', 10, LateReason.traffic);
      expect(api.lateIds.toSet(), hasLength(2));
    });

    test('only the answer was lost: the card does not say that it may not have gone out', () async {
      m.signedIn('u1');
      m.showTrip('t');
      await settle();
      api.loseReply = true;
      await m.sendLate('t', 10, LateReason.traffic).then<void>((_) {}, onError: (_) {});
      m.sayLate('t', LateProblem.noAnswer);
      m.sayLate('other', LateProblem.notSent);
      await settle();
      expect(m.lateProblem, LateProblem.noAnswer);
      api.lateNow = LateMessage(id: api.lateIds.first, tripId: 't', minutes: 10, at: DateTime(2026), state: LateState.out);
      await m.refresh();
      expect(m.lateProblem, isNull);
      m.sayLate('t', LateProblem.noAnswer);
      expect(m.lateProblem, isNull);
    });

    test('switched off by the office', () async {
      m.signedIn('u1');
      await settle();
      api.lateAnswer = LateStatus.switchedOff;
      expect(await m.sendLate('t', 10, LateReason.other), LateStatus.switchedOff);
      expect(m.lateOn, isFalse);
      expect(m.late, isNull);
    });
  });

  group('my shifts (vehicle-app#219)', () {
    test('read with the notices; a change stays until it is seen', () async {
      api.shiftList = [testUpcoming('a', change: PlanChangeKind.added), testUpcoming('b'), testUpcoming('c', change: PlanChangeKind.cancelled)];
      m.signedIn('u1');
      await settle();
      expect(m.shifts.changes, 2);
      await m.shifts.seen(['c-a', 'c-c']);
      expect(api.calls, contains('seen c-a,c-c'));
      expect(m.shifts.changes, 0);
      expect([for (final s in m.shifts.shifts) s.id], ['a', 'b'], reason: 'the cancelled one is gone');
    });

    test('seen without signal: still marked', () async {
      api.shiftList = [testUpcoming('a', change: PlanChangeKind.changed)];
      m.signedIn('u1');
      await settle();
      api.offline = true;
      await m.shifts.seen(['c-a']);
      expect(m.shifts.changes, 1);
      await m.refresh();
      expect(m.shifts.shifts, hasLength(1), reason: 'no signal keeps what is shown');
      expect(m.shifts.notLoaded, isTrue);
    });

    test('an answer from before the changes were seen does not bring them back', () async {
      api.shiftList = [testUpcoming('a', change: PlanChangeKind.changed)];
      m.signedIn('u1');
      await settle();
      // A newer shift is in that answer: it is shown.
      api.shiftList = [testUpcoming('a', change: PlanChangeKind.changed), testUpcoming('b', change: PlanChangeKind.added), testUpcoming('c', change: PlanChangeKind.cancelled)];
      final gate = api.shiftsGate = Completer<void>();
      unawaited(m.refresh());
      await settle();
      await m.shifts.seen(['c-a', 'c-c']);
      gate.complete();
      await settle();
      expect([for (final s in m.shifts.shifts) (s.id, s.change != null)], [('a', false), ('b', true)]);
    });

    test('a tap after the sign-out is not the next person\'s', () async {
      m.signedIn('u1');
      await settle();
      await m.leaving();
      push.openedNow.add(PushNews.plan);
      await settle();
      m.signedOut();
      push.openedNow.add(PushNews.reminder);
      await settle();
      m.signedIn('u2');
      await settle();
      expect(m.takeOpen(), isNull);
      push.openedNow.add(PushNews.plan);
      await settle();
      expect(m.takeOpen(), PushNews.plan);
    });

    test('never shown to the next person', () async {
      api.shiftList = [testUpcoming('a')];
      final gate = api.shiftsGate = Completer<void>();
      m.signedIn('u1');
      await settle();
      await m.leaving();
      gate.complete();
      await settle();
      expect(m.shifts.shifts, isEmpty);
      expect(m.shifts.loaded, isFalse);
    });

    test('a push about the plan reads it, and today\'s plan too', () async {
      m.signedIn('u1');
      await settle();
      var today = 0;
      m.onPlanNews = () async => today++;
      api.shiftList = [testUpcoming('a', change: PlanChangeKind.added)];
      push.arrivedNow.add(PushNews.plan);
      push.arrivedNow.add(PushNews.reminder);
      await settle();
      expect(m.shifts.changes, 1);
      expect(today, 1);
    });

    test('a switch that did not work goes back', () async {
      m.signedIn('u1');
      await m.shifts.readKinds();
      await m.shifts.setKind(planChanges: false);
      expect(api.calls.last, 'kinds null false');
      expect(m.shifts.kinds, (shiftReminder: true, planChanges: false));
      api.offline = true;
      await expectLater(m.shifts.setKind(shiftReminder: false), throwsA(isA<ShiftApiException>()));
      expect(m.shifts.kinds, (shiftReminder: true, planChanges: false));
      // Off and on again, both without signal: as the server has it.
      final both = [m.shifts.setKind(shiftReminder: false), m.shifts.setKind(shiftReminder: true)];
      for (final f in both) {
        unawaited(f.then<void>((_) {}, onError: (_) {}));
      }
      await settle();
      expect(m.shifts.kinds, (shiftReminder: true, planChanges: false));
    });

    test('switches read while a choice is on its way do not undo it', () async {
      m.signedIn('u1');
      await m.shifts.readKinds();
      final saved = m.shifts.setKind(planChanges: false);
      await m.shifts.readKinds();
      expect(m.shifts.kinds?.planChanges, isFalse);
      await saved;
      expect(m.shifts.kinds?.planChanges, isFalse);
    });

    test('the server\'s answer', () {
      final s = UpcomingShift.fromJson({
        'id': 'x', 'starts_at': '2026-11-30T22:00:00+00:00', 'ends_at': '2026-12-01T03:00:00+00:00', 'vehicle_name': null, 'note': null,
        'change': {'id': 'c', 'kind': 'changed', 'starts_at': '2026-11-30T21:00:00+00:00', 'ends_at': '2026-12-01T03:00:00+00:00', 'vehicle_name': 'Bus 1'},
      });
      expect(s.change?.kind, PlanChangeKind.changed);
      expect(s.change?.startsAt, DateTime.utc(2026, 11, 30, 21).toLocal());
      expect(PushNews.of('shift_reminder'), PushNews.reminder);
      expect(PushNews.of('plan_change'), PushNews.plan);
      expect(PushNews.of('something newer'), isNull);
    });
  });

  test('server answers and texts', () {
    expect(lateStatus('already_sent'), LateStatus.alreadySent);
    expect(lateStatus('not_sent'), LateStatus.notSent);
    expect(() => lateStatus('?'), throwsFormatException);
    expect(lateMessageText(10, LateReason.traffic).ja, '道路の混雑のため、バスは約10分遅れています。ご迷惑をおかけします。');
    expect(lateMessageText(1, LateReason.other).en, 'The bus is about 1 minute late. We are sorry for the wait.');
    final n = CrewNotice.fromJson({
      'id': 'n', 'body': 'b', 'created_at': '2026-11-30T00:00:00Z', 'user_id': null,
      'crew_notice_read': [{'user_id': 'u1'}],
    });
    expect((n.read, n.forMe), (true, false));
    Map<String, dynamic> row(String id, {String? sent, String? ended}) => {
      'id': id, 'trip_instance_id': 't', 'minutes': 5, 'goes_out_at': '2026-11-30T00:00:20Z', 'sent_at': sent, 'ended_how': ended,
    };
    expect(LateMessage.fromJson(row('l')).state, LateState.waiting);
    expect(LateMessage.fromJson(row('l', sent: '2026-11-30T00:00:21Z')).state, LateState.out);
    // One riders have counts more than a newer one that never went out.
    expect(LateMessage.shown([row('new', ended: 'not_sent'), row('old', sent: '2026-11-30T00:00:21Z')])!.id, 'old');
    expect(LateMessage.shown([row('new', ended: 'not_sent')])!.state, LateState.notSent);
    expect(LateMessage.shown([]), isNull);
    expect(cleanNote('  \n '), isNull);
    expect(cleanNote(' a\nb '), 'a\nb');
  });
}
