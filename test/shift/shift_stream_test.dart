import 'dart:async';
import 'dart:convert';
import 'dart:io' show SocketException;
import 'dart:math';

import 'package:buspilot_vehicle/src/shift/shift_stream.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// The shift's topic on the engine's stream (buspilot-org/server#286).
void main() {
  group('parseSse', () {
    test('reads complete events, skips pings and retry lines, keeps the rest', () {
      final r = parseSse(': ping\n\nretry: 5000\n\nevent: shift\ndata: {"topic":"shift:s1","v":1,"state":"abc"}\n\nevent: shi');
      expect(r.events.single.name, 'shift');
      expect(r.events.single.data, {'topic': 'shift:s1', 'v': 1, 'state': 'abc'});
      expect(r.rest, 'event: shi');
    });
    test('takes CRLF and data that is not JSON', () {
      final r = parseSse('event: end\r\ndata: oops\r\n\r\n');
      expect(r.events.single.name, 'end');
      expect(r.events.single.data, isNull);
    });
  });

  group('EngineShiftStream', () {
    late List<StreamController<List<int>>> bodies;
    late List<http.BaseRequest> requests;
    late List<int> statuses;
    late List<bool> refreshes;
    String? retryAfter;

    EngineShiftStream make() => EngineShiftStream(
      engineBase: 'https://engine.example',
      accessToken: ({required bool refresh}) async {
        refreshes.add(refresh);
        return 'token';
      },
      random: Random(1),
      client: () => MockClient.streaming((req, _) async {
        requests.add(req);
        final body = StreamController<List<int>>();
        bodies.add(body);
        final status = statuses.isEmpty ? 200 : statuses.removeAt(0);
        if (status != 200) unawaited(body.close());
        return http.StreamedResponse(body.stream, status, headers: {'retry-after': ?retryAfter});
      }),
    );

    setUp(() {
      bodies = [];
      requests = [];
      statuses = [];
      refreshes = [];
      retryAfter = null;
    });

    void send(String text) => bodies.last.add(utf8.encode(text));
    // The connection is cut (a network drop).
    void cut() => bodies.last.addError(const SocketException('cut'));

    test('asks for the topic with the token; connected, then changed', () {
      fakeAsync((async) {
        final events = <ShiftStreamEvent>[];
        final s = make()..follow('s1', events.add);
        async.flushMicrotasks();
        expect(requests.single.url.toString(), 'https://engine.example/v1/live/stream?topics=shift%3As1');
        expect(requests.single.headers['Authorization'], 'Bearer token');
        send('retry: 5000\n\nevent: shift\ndata: {"topic":"shift:s1","v":1,"state":"a"}\n\n');
        async.flushMicrotasks();
        expect(events, [ShiftStreamEvent.connected]);
        expect(s.live, isTrue);
        send('event: shift\ndata: {"topic":"shift:s1","v":1,"state":"b"}\n\n');
        async.flushMicrotasks();
        expect(events, [ShiftStreamEvent.connected, ShiftStreamEvent.changed]);
        s.stop();
        async.flushMicrotasks();
        expect(s.live, isFalse);
      });
    });

    test('gone: says so and stops', () {
      fakeAsync((async) {
        final events = <ShiftStreamEvent>[];
        make().follow('s1', events.add);
        async.flushMicrotasks();
        send('event: shift\ndata: {"v":1,"state":"a"}\n\nevent: gone\ndata: {"topic":"shift:s1","reason":"not_found"}\n\n');
        async.elapse(const Duration(seconds: 1));
        expect(events, [ShiftStreamEvent.connected, ShiftStreamEvent.gone]);
        async.elapse(const Duration(minutes: 10));
        expect(requests, hasLength(1));
      });
    });

    test('dropped after a while: down, back after 5 s; the same state is no change, another one is', () {
      fakeAsync((async) {
        final events = <ShiftStreamEvent>[];
        make().follow('s1', events.add);
        async.flushMicrotasks();
        send('event: shift\ndata: {"v":1,"state":"a"}\n\n');
        for (var i = 0; i < 4; i++) {
          async.elapse(const Duration(seconds: 20));
          send(': ping\n\n');
        }
        // Then quiet for 45 s (no pings): dropped.
        async.elapse(const Duration(seconds: 46));
        expect(events, [ShiftStreamEvent.connected, ShiftStreamEvent.down]);
        async.elapse(const Duration(seconds: 5));
        expect(requests, hasLength(2));
        send('event: shift\ndata: {"v":1,"state":"a"}\n\n');
        async.flushMicrotasks();
        expect(events.last, ShiftStreamEvent.connected);
        cut();
        async.elapse(const Duration(seconds: 7));
        expect(requests, hasLength(3));
        // Changed while there was no connection.
        send('event: shift\ndata: {"v":1,"state":"b"}\n\n');
        async.flushMicrotasks();
        expect(events.last, ShiftStreamEvent.changed);
      });
    });

    test('a connection that drops soon after it opened backs off', () {
      fakeAsync((async) {
        make().follow('s1', (_) {});
        for (var i = 0; i < 4; i++) {
          async.flushMicrotasks();
          send(': ping\n\nevent: shift\ndata: {"v":1,"state":"a"}\n\n');
          async.flushMicrotasks();
          cut();
          async.flushMicrotasks();
          // 5, 10, 20, 40 s (±20 %).
          async.elapse(Duration(seconds: (5 << i) * 6 ~/ 5 + 1));
        }
        expect(requests, hasLength(5));
        cut();
        async.elapse(const Duration(seconds: 60));
        expect(requests, hasLength(5), reason: 'the next wait is about 80 s');
      });
    });

    test('429 waits for Retry-After; token_expired reconnects with the token as it is', () {
      fakeAsync((async) {
        statuses = [429];
        retryAfter = '30';
        make().follow('s1', (_) {});
        async.flushMicrotasks();
        async.elapse(const Duration(seconds: 29));
        expect(requests, hasLength(1));
        async.elapse(const Duration(seconds: 2));
        expect(requests, hasLength(2));
        send('event: end\ndata: {"reason":"token_expired"}\n\n');
        async.elapse(const Duration(seconds: 2));
        expect(requests, hasLength(3));
        expect(refreshes, everyElement(isFalse));
      });
    });

    test('follow replaces a running stream: the old one is closed and says nothing more', () {
      fakeAsync((async) {
        final a = <ShiftStreamEvent>[];
        final s = make()..follow('s1', a.add);
        async.flushMicrotasks();
        final first = bodies.last;
        s.follow('s2', (_) {});
        async.flushMicrotasks();
        expect(requests.last.url.queryParameters['topics'], 'shift:s2');
        first.add(utf8.encode('event: shift\ndata: {"v":1,"state":"a"}\n\n'));
        async.elapse(const Duration(minutes: 5));
        expect(a, isEmpty);
      });
    });

    test('401: a fresh token next; an engine without the topic (400): no more tries', () {
      fakeAsync((async) {
        statuses = [401, 400];
        make().follow('s1', (_) {});
        async.flushMicrotasks();
        async.elapse(const Duration(seconds: 7));
        expect(requests, hasLength(2));
        expect(refreshes, [false, true]);
        async.elapse(const Duration(minutes: 10));
        expect(requests, hasLength(2));
      });
    });

    test('no engine: nothing', () {
      fakeAsync((async) {
        EngineShiftStream(engineBase: '', accessToken: ({required bool refresh}) async => 't').follow('s1', (_) {});
        async.elapse(const Duration(minutes: 1));
      });
    });
  });
}
