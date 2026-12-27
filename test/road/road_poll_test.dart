// The road poll, light on the engine and on mobile data (vehicle-app#131).
import 'dart:convert';

import 'package:buspilot_vehicle/src/check/system_check.dart';
import 'package:buspilot_vehicle/src/road/road_api.dart';
import 'package:buspilot_vehicle/src/road/road_controller.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import '../helpers/road_fakes.dart';

void main() {
  final t0 = DateTime(2026, 11, 30, 7, 43);

  group('RoadController', () {
    test('while a trip is known: only the trip; the check every 3 min', () async {
      var now = t0;
      final api = FakeRoadApi(tripNow: demoTrip());
      final c = RoadController(api: api, vehicleId: 'v2', clock: () => now);
      addTearDown(c.dispose);
      await c.refresh();
      expect(api.calls, ['check v2', 'trip $roadTripId']);
      api.calls.clear();
      for (var i = 0; i < 11; i++) {
        now = now.add(const Duration(seconds: 15));
        await c.refresh();
      }
      expect(api.calls, List.filled(11, 'trip $roadTripId'));
      api.calls.clear();
      now = now.add(const Duration(seconds: 15));
      await c.refresh();
      expect(api.calls, ['check v2', 'trip $roadTripId'], reason: '3 min since the last check');
    });

    test('a planned trip: the check every time, so a trip moved to another bus or replaced shows at once', () async {
      final api = FakeRoadApi(tripNow: demoTrip(reached: 0, status: 'planned'), tripStatus: 'due');
      final c = RoadController(api: api, vehicleId: 'v2', clock: () => t0);
      addTearDown(c.dispose);
      await c.refresh();
      api.calls.clear();
      await c.refresh();
      expect(api.calls, ['check v2', 'trip $roadTripId']);
      // The office moves it to another bus: the check no longer names it.
      api.tripStatus = 'none';
      await c.refresh();
      expect(c.trip, isNull);
    });

    test('the trip starts: the check comes with it (the status dash is fresh)', () async {
      final api = FakeRoadApi(tripNow: demoTrip(reached: 0, status: 'planned'), tripStatus: 'due', riders: 'not_visible');
      final c = RoadController(api: api, vehicleId: 'v2', clock: () => t0);
      addTearDown(c.dispose);
      await c.refresh();
      expect(c.check!.ridersStatus, 'not_visible');
      api.tripNow = demoTrip();
      api.tripStatus = 'running';
      api.riders = 'visible';
      await c.refresh();
      expect(c.trip!.active, isTrue);
      expect(c.check!.ridersStatus, 'visible');
      api.calls.clear();
      await c.refresh();
      expect(api.calls, ['trip $roadTripId'], reason: 'running now: only the trip');
    });

    test('the trip ends or goes away: the check at once', () async {
      final api = FakeRoadApi(tripNow: demoTrip());
      final c = RoadController(api: api, vehicleId: 'v2', clock: () => t0);
      addTearDown(c.dispose);
      await c.refresh();
      api.calls.clear();
      api.tripNow = demoTrip(status: 'completed');
      await c.refresh();
      expect(api.calls, ['trip $roadTripId', 'check v2', 'trip $roadTripId']);
      expect(c.trip, isNull);
      api.calls.clear();
      // No trip: the check each time (at the slower idle pace).
      await c.refresh();
      expect(api.calls.first, 'check v2');
    });

    // A car screen (vehicle-app#245).
    test('asks for the trip as soon as the engine has a new position; not without a trip, offline or paused', () {
      fakeAsync((async) {
        final sent = ValueNotifier(0);
        final api = FakeRoadApi(tripNow: demoTrip());
        final c = RoadController(api: api, vehicleId: 'v2', clock: () => t0, positionSent: sent);
        c.start();
        async.flushMicrotasks();
        api.calls.clear();
        async.elapse(const Duration(seconds: 10));
        expect(api.calls, isEmpty);
        sent.value++;
        async.flushMicrotasks();
        expect(api.calls, ['trip $roadTripId']);
        // The next poll counts from that call.
        async.elapse(const Duration(seconds: 14));
        expect(api.calls, hasLength(1));
        async.elapse(const Duration(seconds: 1));
        expect(api.calls, hasLength(2));

        api.fail = const EngineCheckException(503);
        async.elapse(const Duration(seconds: 45));
        api.calls.clear();
        sent.value++;
        async.elapse(const Duration(seconds: 4));
        expect(api.calls, isEmpty, reason: 'the engine is in trouble: the longer wait stays');
        // No connection: the position that went through says it is back.
        api.fail = const EngineCheckException(null);
        async.elapse(const Duration(seconds: 60));
        api.calls.clear();
        sent.value++;
        async.elapse(const Duration(seconds: 4));
        expect(api.calls, hasLength(1));
        // Failed again: once is enough, the longer wait goes on.
        sent.value++;
        async.elapse(const Duration(seconds: 4));
        expect(api.calls, hasLength(1));
        api.fail = null;
        async.elapse(const Duration(seconds: 60));
        expect(c.offline, isFalse);

        c.pause();
        api.calls.clear();
        sent.value++;
        async.elapse(const Duration(seconds: 60));
        expect(api.calls, isEmpty);

        api.tripNow = null;
        api.tripStatus = 'none';
        c.start();
        async.flushMicrotasks();
        api.calls.clear();
        sent.value++;
        async.flushMicrotasks();
        expect(api.calls, isEmpty, reason: 'no trip: the slow pace');
        c.dispose();
        sent.value++;
        async.flushMicrotasks();
        expect(api.calls, isEmpty);
      });
    });

    test('offline while following a trip: keeps it, and asks only for the trip again', () async {
      final api = FakeRoadApi(tripNow: demoTrip());
      final c = RoadController(api: api, vehicleId: 'v2', clock: () => t0);
      addTearDown(c.dispose);
      await c.refresh();
      api.calls.clear();
      api.fail = const EngineCheckException(null);
      await c.refresh();
      expect(c.offline, isTrue);
      expect(c.trip, isNotNull);
      api.fail = null;
      await c.refresh();
      expect(c.offline, isFalse);
      expect(api.calls, ['trip $roadTripId', 'trip $roadTripId']);
    });

    testWidgets('polls every 15 s with a trip, every 60 s without; start checks again', (tester) async {
      final api = FakeRoadApi(tripNow: demoTrip());
      final c = RoadController(api: api, vehicleId: 'v2', clock: () => t0);
      addTearDown(c.dispose);
      c.start();
      await tester.pump();
      expect(api.calls, ['check v2', 'trip $roadTripId']);
      api.calls.clear();
      await tester.pump(const Duration(seconds: 15));
      expect(api.calls, ['trip $roadTripId']);
      api.tripNow = null;
      api.calls.clear();
      await tester.pump(const Duration(seconds: 15));
      expect(api.calls, ['trip $roadTripId', 'check v2']);
      expect(c.trip, isNull);
      api.calls.clear();
      await tester.pump(const Duration(seconds: 59));
      expect(api.calls, isEmpty, reason: 'no trip: every 60 s');
      await tester.pump(const Duration(seconds: 1));
      expect(api.calls, ['check v2']);
      c.pause();
      api.tripNow = demoTrip();
      api.calls.clear();
      await tester.pump(const Duration(minutes: 5));
      expect(api.calls, isEmpty, reason: 'paused');
      c.start();
      await tester.pump();
      expect(api.calls, ['check v2', 'trip $roadTripId']);
      c.pause();
    });
  });

  group('back from the background (vehicle-app#132)', () {
    test('within 30 s: only the trip; later: the check too', () async {
      var now = t0;
      final api = FakeRoadApi(tripNow: demoTrip());
      final c = RoadController(api: api, vehicleId: 'v2', clock: () => now);
      addTearDown(c.dispose);
      c.start();
      await pumpEventQueue();
      expect(api.calls, ['check v2', 'trip $roadTripId']);
      c.pause();
      api.calls.clear();
      now = now.add(const Duration(seconds: 20));
      c.start();
      await pumpEventQueue();
      expect(api.calls, ['trip $roadTripId'], reason: 'a quick look at another app');
      c.pause();
      api.calls.clear();
      now = now.add(const Duration(seconds: 30));
      c.start();
      await pumpEventQueue();
      expect(api.calls, ['check v2', 'trip $roadTripId']);
      c.pause();
    });
  });

  test('a refused check is counted (the shift may have moved to another bus)', () async {
    final api = FakeRoadApi(tripNow: demoTrip());
    final c = RoadController(api: api, vehicleId: 'v2', clock: () => t0);
    addTearDown(c.dispose);
    await c.refresh();
    expect(c.checkRefusals, 0);
    api.fail = const EngineCheckException(null);
    await c.refresh();
    expect(c.checkRefusals, 0, reason: 'offline is not a refusal');
    api.fail = const EngineCheckException(404);
    await c.refresh();
    expect(c.checkRefusals, 1);
  });

  test('failed calls in a row: the poll waits twice, then four times as long; a call that works resets it (vehicle-app#135)', () async {
    final api = FakeRoadApi(tripNow: demoTrip());
    final c = RoadController(api: api, vehicleId: 'v2', clock: () => t0);
    addTearDown(c.dispose);
    await c.refresh();
    expect(c.nextInterval, const Duration(seconds: 15));
    api.fail = const EngineCheckException(503);
    await c.refresh();
    expect(c.nextInterval, const Duration(seconds: 30));
    await c.refresh();
    await c.refresh();
    expect(c.nextInterval, const Duration(seconds: 60));
    api.fail = null;
    await c.refresh();
    expect(c.nextInterval, const Duration(seconds: 15));
    // A refusal is no reason to wait longer: the bus may be this phone's
    // again any moment (idle pace, 60 s).
    api.fail = const EngineCheckException(404);
    await c.refresh();
    await c.refresh();
    expect(c.nextInterval, const Duration(seconds: 60));
  });

  group('EngineCheck', () {
    test("the bus's open shift, when the answer says", () {
      final open = EngineCheck.fromJson({'v': 1, 'shift': {'id': 's1'}, 'vehicle': {'followed': false}}, 'ja');
      expect((open.shiftKnown, open.openShiftId), (true, 's1'));
      final none = EngineCheck.fromJson({'v': 1, 'shift': null, 'vehicle': {'followed': false}}, 'ja');
      expect((none.shiftKnown, none.openShiftId), (true, null));
      final older = EngineCheck.fromJson({'v': 1, 'vehicle': {'followed': false}}, 'ja');
      expect(older.shiftKnown, isFalse);
    });
  });

  group('EngineRoadApi', () {
    final body = jsonEncode({
      'trip': {
        'id': roadTripId,
        'status': 'active',
        'stops': [
          {'sequence': 1, 'name': {'ja': 'A', 'en': 'A'}, 'state': 'departed'},
          {'sequence': 2, 'name': {'ja': 'B', 'en': 'B'}, 'state': 'upcoming'},
        ],
      },
    });

    EngineRoadApi api(http.Client http) => EngineRoadApi(
      service: null,
      SupabaseClient('https://db.example.org', 'key'),
      positionsUrl: 'https://engine.example.org/v1/positions',
      httpClient: http,
      accessToken: ({required bool refresh}) async => 'token',
    );

    test('sends the last ETag; a 304 reuses the trip it has', () async {
      final seen = <String?>[];
      final a = api(MockClient((req) async {
        seen.add(req.headers['If-None-Match']);
        if (req.headers['If-None-Match'] == '"t1"') return http.Response('', 304);
        return http.Response(body, 200, headers: {'etag': '"t1"', 'content-type': 'application/json'});
      }));
      final first = await a.trip(roadTripId);
      final second = await a.trip(roadTripId);
      expect(seen, [null, '"t1"']);
      expect(second, same(first));
      expect(second!.stops, hasLength(2));
    });

    test('a 404 forgets the trip; another trip gets no ETag', () async {
      final seen = <String?>[];
      var gone = false;
      final a = api(MockClient((req) async {
        seen.add(req.headers['If-None-Match']);
        if (gone) return http.Response('{"error":"not found"}', 404);
        return http.Response(body, 200, headers: {'etag': '"t1"'});
      }));
      await a.trip(roadTripId);
      gone = true;
      expect(await a.trip(roadTripId), isNull);
      gone = false;
      await a.trip(roadTripId);
      await a.trip('other');
      expect(seen, [null, '"t1"', null, null]);
    });

    test('after a 401 the retry sends the ETag too, and a 304 reuses the trip', () async {
      final seen = <String>[];
      var refreshed = 0;
      final a = EngineRoadApi(
        service: null,
        SupabaseClient('https://db.example.org', 'key'),
        positionsUrl: 'https://engine.example.org/v1/positions',
        accessToken: ({required bool refresh}) async {
          if (refresh) refreshed++;
          return refreshed > 0 ? 'new' : 'old';
        },
        httpClient: MockClient((req) async {
          final token = req.headers['Authorization']!;
          seen.add('$token ${req.headers['If-None-Match']}');
          if (seen.length == 2) return http.Response('', 401);
          if (req.headers['If-None-Match'] == '"t1"') return http.Response('', 304);
          return http.Response(body, 200, headers: {'etag': '"t1"'});
        }),
      );
      final first = await a.trip(roadTripId);
      final second = await a.trip(roadTripId);
      expect(seen, ['Bearer old null', 'Bearer old "t1"', 'Bearer new "t1"']);
      expect(second, same(first));
    });

    test('a 304 without a trip it has is not trusted', () async {
      final a = api(MockClient((req) async => http.Response('', 304)));
      await expectLater(a.trip(roadTripId), throwsA(isA<EngineCheckException>()));
    });
  });
}
