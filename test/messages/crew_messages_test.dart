import 'dart:async';

import 'package:buspilot_vehicle/src/messages/crew_messages.dart';
import 'package:buspilot_vehicle/src/messages/messages_models.dart';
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
      expect(await p.register((_) async => told++, still: () => false), isFalse);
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
    test('a push while the app is open reads the list; nothing is asked to open', () async {
      m.signedIn('u1');
      await settle();
      api.noticeList = [testNotice('n1'), testNotice('n2', read: true)];
      push.arrivedNow.add(null);
      await settle();
      expect(m.unread, 1);
      expect(m.takeOpen(), isFalse);
      push.openedNow.add(null);
      await settle();
      expect(m.takeOpen(), isTrue);
      expect(m.takeOpen(), isFalse);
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
      m.noteDraft = (shiftId: shiftId, text: 'x');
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
        expect(late.late!.out, isFalse);
        async.elapse(const Duration(seconds: 20));
        expect(late.late!.out, isFalse);
        async.elapse(const Duration(seconds: 2));
        expect(late.late!.out, isTrue);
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
      api.lateNow = LateMessage(id: 'old', tripId: 't', minutes: 5, at: DateTime(2026), out: true);
      await m.refresh();
      expect(m.late!.minutes, 5);
      m.showTrip(null);
      expect(m.late, isNull);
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

  test('server answers and texts', () {
    expect(lateStatus('already_sent'), LateStatus.sent);
    expect(lateStatus('not_sent'), LateStatus.notSent);
    expect(() => lateStatus('?'), throwsFormatException);
    expect(lateMessageText(10, LateReason.traffic).ja, '道路の混雑のため、バスは約10分遅れています。ご迷惑をおかけします。');
    expect(lateMessageText(1, LateReason.other).en, 'The bus is about 1 minute late. We are sorry for the wait.');
    final n = CrewNotice.fromJson({
      'id': 'n', 'body': 'b', 'created_at': '2026-11-30T00:00:00Z', 'user_id': null,
      'crew_notice_read': [{'user_id': 'u1'}],
    });
    expect((n.read, n.forMe), (true, false));
    final l = LateMessage.fromJson({'id': 'l', 'trip_instance_id': 't', 'minutes': 5, 'goes_out_at': '2026-11-30T00:00:20Z', 'sent_at': null});
    expect(l.out, isFalse);
    expect(cleanNote('  \n '), isNull);
    expect(cleanNote(' a\nb '), 'a\nb');
  });
}
