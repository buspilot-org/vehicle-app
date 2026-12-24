// The next call when the connection is back (vehicle-app#207): soon, once,
// a little spread, and not while the engine itself is the problem.
import 'dart:async';

import 'package:buspilot_vehicle/src/check/system_check.dart';
import 'package:buspilot_vehicle/src/map/geo_point.dart';
import 'package:buspilot_vehicle/src/road/followed_trip.dart';
import 'package:buspilot_vehicle/src/road/road_controller.dart';
import 'package:buspilot_vehicle/src/road/road_trip.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/road_fakes.dart';

/// Answers only when told to.
class _SlowRoadApi extends FakeRoadApi {
  _SlowRoadApi({super.tripNow});
  Completer<void>? hold;

  @override
  Future<RoadTrip?> trip(String tripInstanceId) async {
    calls.add('trip $tripInstanceId');
    // As it was when the call began.
    final failing = this.fail;
    await hold?.future;
    if (failing != null) throw failing;
    return tripNow;
  }
}

void main() {
  const noSignal = EngineCheckException(null);
  late DateTime now;
  late StreamController<void> back;
  late FakeRoadApi api;
  late List<PhoneFix> queue;

  /// How often a call was brought forward.
  late int early;

  setUp(() {
    now = DateTime(2026, 11, 30, 7, 43);
    back = StreamController<void>.broadcast(sync: true);
    api = FakeRoadApi(tripNow: demoTrip());
    queue = [];
    early = 0;
  });
  tearDown(() => back.close());

  RoadController make({double random = 0.5, bool fixes = false}) {
    final c = RoadController(
      api: api,
      vehicleId: 'v2',
      clock: () => now,
      connectionBack: back.stream,
      random: () {
        early++;
        return random;
      },
      unsentFixes: fixes ? (after) async => [...queue.where((f) => f.time.isAfter(after))] : null,
    );
    addTearDown(c.dispose);
    return c;
  }

  /// Clock and timers go on together, second by second.
  Future<void> wait(WidgetTester tester, int seconds) async {
    for (var i = 0; i < seconds; i++) {
      now = now.add(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
    }
  }

  /// Started, then without signal until the wait is at its longest (60 s,
  /// just begun); the calls so far are forgotten.
  Future<RoadController> lost(WidgetTester tester, {double random = 0.5, bool fixes = false, EngineCheckException fail = noSignal}) async {
    final c = make(random: random, fixes: fixes)..start();
    await tester.pump();
    api.fail = fail;
    await wait(tester, 15 + 30 + 60);
    expect(c.offline, isTrue);
    expect(c.nextInterval, const Duration(seconds: 60));
    api.calls.clear();
    return c;
  }

  testWidgets('signal back: one call within 3 s, then the usual pace', (tester) async {
    final c = await lost(tester);
    api.fail = null;
    back.add(null);
    await tester.pump();
    expect(api.calls, isEmpty, reason: 'spread: not in the same moment');
    await wait(tester, 2);
    expect(api.calls, ['trip $roadTripId']);
    expect(c.offline, isFalse);
    await wait(tester, 14);
    expect(api.calls, hasLength(1));
    await wait(tester, 1);
    expect(api.calls, hasLength(2));
    c.pause();
  });

  testWidgets('the call falls where the random number says', (tester) async {
    for (final (random, ms) in [(0.0, 0), (0.25, 750), (0.99, 2970)]) {
      final c = await lost(tester, random: random);
      back.add(null);
      if (ms > 0) {
        await tester.pump(Duration(milliseconds: ms - 1));
        expect(api.calls, isEmpty, reason: '$random');
      }
      await tester.pump(const Duration(milliseconds: 1));
      expect(api.calls, hasLength(1), reason: '$random');
      c.pause();
      api
        ..fail = null
        ..calls.clear();
    }
  });

  testWidgets('several reports in a row: one call, not put off', (tester) async {
    final c = await lost(tester, random: 0.9);
    api.fail = null;
    back.add(null);
    await wait(tester, 1);
    back.add(null);
    await wait(tester, 1);
    back.add(null);
    await wait(tester, 1);
    expect(api.calls, hasLength(1));
    back.add(null);
    await wait(tester, 10);
    expect(api.calls, hasLength(1), reason: 'connected: a report changes nothing');
    c.pause();
  });

  testWidgets('that call fails too: the waits start again from the shortest', (tester) async {
    final c = await lost(tester);
    back.add(null);
    await wait(tester, 2);
    expect(api.calls, hasLength(1));
    expect(c.nextInterval, const Duration(seconds: 30));
    c.pause();
  });

  testWidgets('without a trip: not after up to 4 min', (tester) async {
    api.tripNow = null;
    final c = make()..start();
    await tester.pump();
    api.fail = noSignal;
    await wait(tester, 60 + 120);
    expect(c.nextInterval, const Duration(minutes: 4));
    api
      ..fail = null
      ..calls.clear();
    back.add(null);
    await wait(tester, 2);
    expect(api.calls, ['check v2']);
    expect(c.offline, isFalse);
    c.pause();
  });

  testWidgets('the engine answers with errors: the long wait stays', (tester) async {
    final c = await lost(tester, fail: const EngineCheckException(503));
    back.add(null);
    await wait(tester, 50);
    expect(api.calls, isEmpty);
    expect(c.nextInterval, const Duration(seconds: 60));
    c.pause();
  });

  testWidgets('the token ran out without signal: again at the usual pace once, until it is renewed', (tester) async {
    final c = await lost(tester, fail: const EngineCheckException(401));
    back.add(null);
    await wait(tester, 2);
    expect(api.calls, hasLength(1));
    expect(c.nextInterval, const Duration(seconds: 15));
    await wait(tester, 15);
    expect(api.calls, hasLength(2));
    expect(c.nextInterval, const Duration(seconds: 30), reason: 'still refused: longer again');
    api.fail = null;
    await wait(tester, 30);
    expect(c.offline, isFalse);
    c.pause();
  });

  testWidgets('back during a call from outside the poll: one call soon after it failed', (tester) async {
    final slow = api = _SlowRoadApi(tripNow: demoTrip());
    final c = await lost(tester);
    slow.hold = Completer();
    unawaited(c.refresh());
    back.add(null);
    api.fail = null;
    slow.hold!.complete();
    slow.hold = null;
    await wait(tester, 2);
    expect(api.calls, hasLength(2));
    expect(c.offline, isFalse);
    await wait(tester, 14);
    expect(api.calls, hasLength(2));
    c.pause();
  });

  testWidgets('back while paused, with a call from before still running: one call soon after it failed', (tester) async {
    final slow = api = _SlowRoadApi(tripNow: demoTrip());
    final c = await lost(tester);
    slow.hold = Completer();
    await wait(tester, 60);
    c.pause();
    back.add(null);
    api.fail = null;
    c.start();
    await tester.pump();
    slow.hold!.complete();
    slow.hold = null;
    await wait(tester, 2);
    expect(c.offline, isFalse);
    expect(api.calls.where((x) => x.startsWith('trip')), hasLength(2));
    c.pause();
  });

  testWidgets('back while a call is still running: no second one beside it, one soon after it failed', (tester) async {
    final slow = api = _SlowRoadApi(tripNow: demoTrip());
    final c = await lost(tester);
    slow.hold = Completer();
    await wait(tester, 60);
    expect(api.calls, hasLength(1));
    api.fail = null;
    back.add(null);
    await wait(tester, 5);
    expect(api.calls, hasLength(1));
    slow.hold!.complete();
    slow.hold = null;
    await wait(tester, 2);
    expect(api.calls, hasLength(2));
    expect(c.offline, isFalse);
    await wait(tester, 13);
    expect(api.calls, hasLength(2));
    c.pause();
  });

  testWidgets('back while a call is running that works: no extra call', (tester) async {
    final slow = api = _SlowRoadApi(tripNow: demoTrip());
    final c = await lost(tester);
    api.fail = null;
    slow.hold = Completer();
    await wait(tester, 60);
    back.add(null);
    slow.hold!.complete();
    slow.hold = null;
    await wait(tester, 10);
    expect(api.calls, hasLength(1));
    expect(c.offline, isFalse);
    c.pause();
  });

  testWidgets('listened to only while the screen follows the trip', (tester) async {
    final c = make();
    expect(back.hasListener, isFalse);
    c.start();
    await tester.pump();
    expect(back.hasListener, isTrue);
    back.add(null);
    c.pause();
    expect(back.hasListener, isFalse);
    api.calls.clear();
    await wait(tester, 60);
    expect(api.calls, isEmpty);
    c.start();
    await tester.pump();
    expect(back.hasListener, isTrue);
    c.pause();
    expect(back.hasListener, isFalse);
  });

  group('kept positions go out, no report from Android', () {
    PhoneFix fix() => PhoneFix(point: const GeoPoint(34.69, 135.18), time: now);

    /// The phone records one every 5 s; [sent] empties the queue each time.
    Future<void> drive(WidgetTester tester, int seconds, {bool sent = false}) async {
      for (var i = 0; i < seconds; i += 5) {
        if (sent) queue.clear();
        queue.add(fix());
        await wait(tester, 5);
      }
    }

    testWidgets('they were stuck and go out: one call soon', (tester) async {
      final c = await lost(tester, fixes: true);
      await drive(tester, 65);
      expect(api.calls, hasLength(1), reason: 'the long wait');
      api
        ..fail = null
        ..calls.clear();
      queue.clear();
      await wait(tester, 13);
      expect(api.calls, hasLength(1));
      expect(c.offline, isFalse);
      c.pause();
    });

    testWidgets('the engine still does not answer then: the waits stay long', (tester) async {
      final c = await lost(tester, fixes: true);
      await drive(tester, 65);
      api.calls.clear();
      queue.clear();
      await wait(tester, 13);
      expect(api.calls, hasLength(1));
      expect(c.nextInterval, const Duration(seconds: 60));
      c.pause();
    });

    testWidgets('they go out during a call that then fails: one call soon, the waits stay long', (tester) async {
      final slow = api = _SlowRoadApi(tripNow: demoTrip());
      final c = await lost(tester, fixes: true);
      await drive(tester, 55);
      slow.hold = Completer();
      await drive(tester, 5);
      expect(api.calls, hasLength(1));
      queue.clear();
      await wait(tester, 12);
      expect(api.calls, hasLength(1), reason: 'still running');
      slow.hold!.complete();
      slow.hold = null;
      await wait(tester, 2);
      expect(api.calls, hasLength(2));
      expect(c.nextInterval, const Duration(seconds: 60));
      c.pause();
    });

    testWidgets("Android's report after such a hint: still one call, the waits start again", (tester) async {
      final c = await lost(tester, random: 0.99, fixes: true);
      await drive(tester, 65);
      api.calls.clear();
      queue.clear();
      for (var i = 0; i < 15 && early == 0; i++) {
        await wait(tester, 1);
      }
      expect(early, 1);
      expect(api.calls, isEmpty);
      back.add(null);
      await wait(tester, 4);
      expect(api.calls, hasLength(1));
      expect(c.nextInterval, const Duration(seconds: 30));
      c.pause();
    });

    testWidgets('they go out all the time, only the trip does not answer: the long wait stays', (tester) async {
      final c = await lost(tester, fixes: true);
      await drive(tester, 180, sent: true);
      expect(api.calls, hasLength(3));
      c.pause();
    });
  });
}
