import 'dart:convert';
import 'dart:io';

import 'package:buspilot_vehicle/src/events/events.dart';
import 'package:buspilot_vehicle/src/shift/shift_outbox.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

VehicleEvent health(String id, DateTime time) => VehicleEvent.fromJson({
  'id': id,
  'type': VehicleEventType.deviceHealth,
  'time': formatEventTime(time),
  'battery': {'level': 18, 'charging': false, 'source': 'none', 'health': 'good'},
  'warnings': <String>[],
});

void main() {
  final now = DateTime.utc(2026, 12, 25, 9);

  group('EventAccessRequests', () {
    test('asks the app and takes its answer', () async {
      final sent = <Object>[];
      final r = EventAccessRequests(sent.add);
      final asked = r.ask(refresh: true);
      final answer = await EventAccessRequests.answer(sent.single, ({required refresh}) async => (engineUrl: 'https://e.example', token: 'new $refresh'));
      expect(r.receive(answer!), isTrue);
      expect(await asked, (engineUrl: 'https://e.example', token: 'new true'));
      expect(r.receive('companionStatusRequest'), isFalse);
    });

    test('signed out, no engine, or a failed refresh: no access', () async {
      for (final access in <Future<EventAccess?> Function({required bool refresh})?>[
        null,
        ({required refresh}) async => null,
        ({required refresh}) async => throw const SocketException('offline'),
      ]) {
        final sent = <Object>[];
        final r = EventAccessRequests(sent.add);
        final asked = r.ask(refresh: false);
        r.receive((await EventAccessRequests.answer(sent.single, access))!);
        expect(await asked, isNull);
      }
      expect(await EventAccessRequests.answer({'type': 'companionStatus'}, null), isNull);
    });

    test('the app is closed: nobody answers, and the wait ends', () async {
      final r = EventAccessRequests((_) {}, timeout: const Duration(milliseconds: 10));
      expect(await r.ask(refresh: false), isNull);
    });

    test('an answer to an earlier question is left out; closing ends the wait', () async {
      final sent = <Object>[];
      final r = EventAccessRequests(sent.add);
      final first = r.ask(refresh: false);
      final second = r.ask(refresh: true);
      expect(await first, isNull);
      r.receive((await EventAccessRequests.answer(sent.first, ({required refresh}) async => (engineUrl: 'https://e.example', token: 'old')))!);
      r.close();
      expect(await second, isNull);
      expect(await r.ask(refresh: false), isNull);
      expect(sent, hasLength(2));
    });
  });

  group('ShiftEventSender', () {
    late List<http.Request> requests;
    late List<int> answers;
    late List<bool> asked;
    var maySend = true;
    var signedIn = true;

    ShiftEventSender sender() => ShiftEventSender(
      client: MockClient((r) async {
        requests.add(r);
        return http.Response('{"result":"ok"}', answers.removeAt(0));
      }),
      access: ({required refresh}) async {
        asked.add(refresh);
        return signedIn ? (engineUrl: 'https://engine.example', token: refresh ? 'new' : 'tok') : null;
      },
      maySend: () async => maySend,
    );
    final later = throwsA(isA<EventSendException>().having((e) => e.message, 'message', '').having((e) => e.unauthorized, 'unauthorized', isFalse));

    setUp(() {
      requests = [];
      asked = [];
      answers = [200];
      maySend = signedIn = true;
    });

    test("sends with the driver's token and names no bus", () async {
      await sender().send('bpv-1', [health('a', now)]);
      expect(requests.single.url.toString(), 'https://engine.example/v1/vehicle-events');
      expect(requests.single.headers['Authorization'], 'Bearer tok');
      expect((jsonDecode(requests.single.body) as Map).keys, ['deviceId', 'events']);
    });

    test('a refused token is replaced once', () async {
      answers = [401, 200];
      await sender().send('bpv-1', [health('a', now)]);
      expect(asked, [false, true]);
      expect(requests.last.headers['Authorization'], 'Bearer new');
      answers = [401, 401];
      await expectLater(sender().send('bpv-1', [health('a', now)]), later);
    });

    test('nobody signed in, or a start or end that waits: later, and nothing goes out', () async {
      signedIn = false;
      await expectLater(sender().send('bpv-1', [health('a', now)]), later);
      signedIn = true;
      maySend = false;
      await expectLater(sender().send('bpv-1', [health('a', now)]), later);
      expect(requests, isEmpty);
      expect(asked, [false]);
    });

    test('another failure is reported as before', () async {
      answers = [503];
      await expectLater(sender().send('bpv-1', [health('a', now)]), throwsA(isA<EventSendException>().having((e) => e.message, 'message', isNotEmpty)));
    });
  });

  test('a shift phone keeps health only, for a day, also over a restart', () async {
    final dir = await Directory.systemTemp.createTemp('shift_events_test');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/events.jsonl');
    Future<JsonlQueue<VehicleEvent>> open() => JsonlQueue.open<VehicleEvent>(file, toJson: (e) => e.toJson(), fromJson: VehicleEvent.fromJson);
    var clock = now;
    final batches = <List<String>>[];
    var online = false;
    EventUploader uploader(JsonlQueue<VehicleEvent> q) => EventUploader(
      queue: q,
      deviceId: 'bpv-1',
      only: VehicleEventType.deviceHealth,
      maxAge: const Duration(hours: 24),
      clock: () => clock,
      sender: _Sender((events) {
        if (!online) throw EventSendException.later();
        batches.add([for (final e in events) e.id]);
      }),
    );
    // Left by an earlier use of the phone in one bus.
    var queue = await open();
    await queue.add(VehicleEvent.tagGone(id: 'old-tag', tagId: 't', time: now));
    var u = uploader(queue);
    await u.record(VehicleEvent.tagGone(id: 'tag', tagId: 't', time: now));
    await u.record(health('morning', now));
    await u.idle;
    expect(u.lastError, isNull, reason: 'waiting is no error to show');
    expect(queue.peek(9).map((e) => e.id), ['morning']);

    clock = now.add(const Duration(hours: 20));
    queue = await open();
    u = uploader(queue);
    await u.record(health('evening', clock));
    await u.idle;
    expect(queue.length, 2);

    clock = now.add(const Duration(hours: 25));
    online = true;
    await u.flush();
    expect(batches, [
      ['evening'],
    ]);
    expect(queue.isEmpty, isTrue);
    expect((await file.readAsString()).trim(), isEmpty);
  });

  test("a waiting start or end of the driver holds the events; another person's or a note does not", () async {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    final outbox = ShiftOutbox();
    expect(await outbox.startOrEndWaits('driver'), isFalse);
    for (final kind in OutboxKind.values) {
      await SharedPreferencesAsync().setString(
        ShiftOutbox.key,
        jsonEncode([OutboxItem(kind: kind, clientId: 'c', userId: 'driver', shiftId: 's', at: now, vehicleId: 'v', checklistId: 'l', answers: const {}, text: 'n').toJson()]),
      );
      final holds = kind == OutboxKind.start || kind == OutboxKind.end;
      expect(await outbox.items(), hasLength(1), reason: '$kind');
      expect(await outbox.startOrEndWaits('driver'), holds, reason: '$kind');
      expect(await outbox.startOrEndWaits(null), holds);
      expect(await outbox.startOrEndWaits('other'), isFalse);
    }
  });

  test('a start the server refused, and its end, hold up only their own shift', () async {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    final outbox = ShiftOutbox();
    Future<void> waiting(List<OutboxItem> items) =>
        SharedPreferencesAsync().setString(ShiftOutbox.key, jsonEncode([for (final i in items) i.toJson()]));
    OutboxItem item(OutboxKind kind, String shift, {bool refused = false}) =>
        OutboxItem(kind: kind, clientId: '$kind$shift', userId: 'driver', shiftId: shift, at: now, vehicleId: 'v', refused: refused);
    final monday = [item(OutboxKind.start, 'monday', refused: true), item(OutboxKind.end, 'monday')];
    await waiting(monday);
    expect(await outbox.startOrEndWaits('driver', currentShiftId: 'tuesday'), isFalse);
    expect(await outbox.startOrEndWaits('driver', currentShiftId: 'monday'), isTrue);
    await waiting([...monday, item(OutboxKind.start, 'tuesday')]);
    expect(await outbox.startOrEndWaits('driver', currentShiftId: 'tuesday'), isTrue);
  });

  test('removeWhere and an add at the same time lose nothing', () async {
    final dir = await Directory.systemTemp.createTemp('remove_where_test');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/events.jsonl');
    final q = await JsonlQueue.open<VehicleEvent>(file, toJson: (e) => e.toJson(), fromJson: VehicleEvent.fromJson);
    await q.add(health('old', now));
    await q.add(health('kept', now));
    await Future.wait([q.removeWhere((e) => e.id == 'old'), q.add(health('new', now))]);
    final again = await JsonlQueue.open<VehicleEvent>(file, toJson: (e) => e.toJson(), fromJson: VehicleEvent.fromJson);
    expect(again.peek(9).map((e) => e.id), ['kept', 'new']);
  });
}

class _Sender implements EventSender {
  _Sender(this._send);
  final void Function(List<VehicleEvent> events) _send;
  @override
  Future<void> send(String deviceId, List<VehicleEvent> events) async => _send(events);
}
