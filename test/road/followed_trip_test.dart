// The next stop moves on without signal, from the phone's own positions
// (vehicle-app#186).
import 'package:buspilot_vehicle/src/check/system_check.dart';
import 'package:buspilot_vehicle/src/map/geo_point.dart';
import 'package:buspilot_vehicle/src/road/followed_trip.dart';
import 'package:buspilot_vehicle/src/road/kept_trip.dart';
import 'package:buspilot_vehicle/src/road/on_road_screen.dart';
import 'package:buspilot_vehicle/src/road/road_controller.dart';
import 'package:buspilot_vehicle/src/road/road_trip.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../helpers/localized_app.dart';
import '../helpers/road_fakes.dart';

final t0 = DateTime(2026, 11, 30, 7, 40);

/// Metres to degrees around 34.69° N, east and north of a base point.
GeoPoint at(double east, [double north = 0]) => GeoPoint(34.69 + north / 111320, 135.18 + east / 91530);

/// Stops at [places]; the first [reached] ones departed, the first at t0.
RoadTrip trip(List<GeoPoint?> places, {int reached = 1, bool standing = false, String status = 'active', DateTime? leftAt}) => RoadTrip.fromLiveJson({
  'trip': {
    'id': roadTripId,
    'status': status,
    'startedAt': t0.toIso8601String(),
    'stops': [
      for (final (i, p) in places.indexed)
        {
          'sequence': i + 1,
          'state': i >= reached ? 'upcoming' : (standing && i == reached - 1 ? 'arrived' : 'departed'),
          'stop': {
            'name': {'ja': 'Stop ${i + 1}', 'en': 'Stop ${i + 1}'},
            if (p != null) 'location': [p.lon, p.lat],
          },
          'scheduledArrival': t0.add(Duration(minutes: 2 * i)).toIso8601String(),
          'scheduledDeparture': t0.add(Duration(minutes: 2 * i)).toIso8601String(),
          if (i < reached) 'arrivedAt': (leftAt ?? t0).toIso8601String(),
          if (i < reached && !(standing && i == reached - 1)) 'departedAt': (leftAt ?? t0).toIso8601String(),
        },
    ],
  },
});

/// The bus along [points], one position every 10 s from [start].
List<PhoneFix> drive(List<GeoPoint> points, {DateTime? start, double accuracy = 8}) => [
  for (final (i, p) in points.indexed) PhoneFix(point: p, time: (start ?? t0).add(Duration(seconds: 10 * (i + 1))), accuracy: accuracy, bearing: 90),
];

/// East from [from] to [to] metres, [step] metres each 10 s.
List<GeoPoint> east(double from, double to, {double step = 90}) => [for (var x = from; x <= to; x += step) at(x)];

List<StopState> states(RoadTrip t) => [for (final s in t.stops) s.state];

const up = StopState.upcoming, arr = StopState.arrived, dep = StopState.departed, pas = StopState.passed;

void main() {
  group('followTrip', () {
    final line = [at(0), at(1000), at(2000), at(3000)];

    test('on the way: the same next stop, the bus where the phone is', () {
      final t = followTrip(trip(line), drive(east(100, 700)));
      expect(states(t), [dep, up, up, up]);
      expect(t.bus!.lon, closeTo(at(640).lon, 1e-9));
      expect(t.heading, 90);
    });

    test('standing at the next stop: arrived; driving off: departed', () {
      final fixes = drive([...east(100, 910), at(1000), at(1003), at(1002)]);
      expect(states(followTrip(trip(line), fixes)), [dep, arr, up, up]);
      final on = [...fixes, ...drive(east(1090, 1360), start: fixes.last.time)];
      final t = followTrip(trip(line), on);
      expect(states(t), [dep, dep, up, up]);
      expect(t.stops[1].arrivedAt, fixes[fixes.length - 2].time);
      expect(RoadView.of(t, on.last.time).ringStop!.sequence, 3);
    });

    test('driving past a stop without a halt: passed, also between two positions', () {
      expect(states(followTrip(trip(line), drive(east(190, 1460, step: 180)))), [dep, pas, up, up]);
    });

    test('one position away is not leaving (GPS jitter)', () {
      final t = followTrip(trip(line), drive([at(950), at(1000), at(1002), at(1000, 160), at(1001)]));
      expect(states(t), [dep, arr, up, up]);
    });

    test('a stop no position was near: passed at the one after it', () {
      final fixes = [...drive([at(300)]), ...drive([at(1500), at(1700), at(1880), at(1960)], start: t0.add(const Duration(minutes: 5)))];
      expect(states(followTrip(trip(line), fixes)), [dep, pas, up, up]);
    });

    test('a later stop near the way never counts (out and back on one road)', () {
      // Stop 4 is across the road from stop 2, the end of the road is stop 3.
      final back = [at(0), at(1000), at(2000), at(1000, 20), at(0, 20)];
      final t = followTrip(trip(back), drive([...east(100, 910), at(1000), at(1000), at(1090), at(1180), at(1270)]));
      expect(states(t), [dep, dep, up, up, up]);
    });

    test('a loop that starts and ends at the same place: not at its end yet', () {
      final loop = [at(0), at(1000), at(0)];
      expect(states(followTrip(trip(loop, standing: true), drive([at(0), at(1), at(0)]))), [arr, up, up]);
    });

    test('two stops close together: one after the other', () {
      final close = [at(0), at(500), at(580), at(2000)];
      final t = followTrip(trip(close), drive([...east(100, 460), at(500), at(500), at(560), at(580), at(580)]));
      expect(states(t), [dep, dep, arr, up]);
    });

    test('the last stop is only ever arrived at', () {
      final t = trip([at(0), at(1000)]);
      expect(states(followTrip(t, drive(east(100, 1500)))), [dep, up]);
      expect(states(followTrip(t, drive([...east(100, 910), at(1000), at(1000)]))), [dep, arr]);
    });

    test('nothing from before the last stop known, nor from a poor position', () {
      final t = trip(line, leftAt: t0.add(const Duration(minutes: 10)));
      expect(identical(followTrip(t, drive([at(1000), at(1000), at(1000)])), t), isTrue);
      final poor = trip(line);
      expect(identical(followTrip(poor, drive([at(1000), at(1000), at(1000)], accuracy: 900)), poor), isTrue);
    });

    test('a planned trip, and stops without a place, stay as they are', () {
      final planned = trip(line, reached: 0, status: 'planned');
      expect(identical(followTrip(planned, drive(east(0, 2000))), planned), isTrue);
      expect(states(followTrip(trip([null, null, null]), drive(east(0, 2000)))), [dep, up, up]);
    });
  });

  group('RoadController', () {
    final line = [at(0), at(1000), at(2000), at(3000)];
    late DateTime now;
    late List<PhoneFix> queue;
    late FakeRoadApi api;

    setUp(() {
      SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
      now = t0;
      queue = [];
      api = FakeRoadApi(tripNow: trip(line));
    });

    RoadController make({KeptTrips? kept}) {
      final c = RoadController(
        api: api,
        vehicleId: 'v2',
        clock: () => now,
        kept: kept,
        shiftId: 's1',
        unsentFixes: (after) async => [...queue.where((f) => f.time.isAfter(after))],
      );
      addTearDown(c.dispose);
      return c;
    }

    /// The bus stands at stop 2, no signal.
    Future<RoadController> offlineAtStop2({KeptTrips? kept}) async {
      final c = make(kept: kept);
      await c.refresh();
      api.fail = const EngineCheckException(null);
      queue = drive([...east(100, 910), at(1000), at(1000)]);
      now = queue.last.time;
      await c.refresh();
      await pumpEventQueue();
      return c;
    }

    test('with signal the positions are not read', () async {
      queue = drive([at(1000), at(1000), at(1000)]);
      final c = make();
      await c.refresh();
      await pumpEventQueue();
      expect(states(c.trip!), [dep, up, up, up]);
      expect(c.followsPhone, isFalse);
    });

    test('without signal the next stop moves on', () async {
      final c = await offlineAtStop2();
      expect(states(c.trip!), [dep, arr, up, up]);
      expect(c.followsPhone, isTrue);
      queue.addAll(drive(east(1090, 1360), start: queue.last.time));
      await c.refresh();
      await pumpEventQueue();
      expect(c.view!.ringStop!.sequence, 3);
    });

    test('the signal returns: no step back while positions are still being sent', () async {
      final c = await offlineAtStop2();
      api.fail = null;
      await c.refresh();
      await pumpEventQueue();
      expect(c.offline, isFalse);
      expect(states(c.trip!), [dep, arr, up, up], reason: 'the engine has not got them yet');
      // All sent; the engine works them in.
      queue.clear();
      await c.refresh();
      await pumpEventQueue();
      expect(states(c.trip!), [dep, arr, up, up]);
      api.tripNow = trip(line, reached: 2, standing: true, leftAt: now);
      await c.refresh();
      await pumpEventQueue();
      expect(c.followsPhone, isFalse);
      expect(identical(c.trip, api.tripNow), isTrue);
    });

    test("the engine's answer counts in the end, also when it differs", () async {
      final c = await offlineAtStop2();
      api.fail = null;
      queue.clear();
      await c.refresh();
      await pumpEventQueue();
      now = now.add(RoadController.catchUpFor);
      await c.refresh();
      await pumpEventQueue();
      expect(states(c.trip!), [dep, up, up, up]);
      expect(c.followsPhone, isFalse);
    });

    test('another trip, or none: nothing of the old one stays', () async {
      final c = await offlineAtStop2();
      api
        ..fail = null
        ..tripNow = null;
      await c.refresh();
      await pumpEventQueue();
      expect(c.trip, isNull);
      expect(c.followsPhone, isFalse);
    });

    test('a restart without signal: carries on from the kept trip as the engine sent it', () async {
      final kept = KeptTrips();
      final first = await offlineAtStop2(kept: kept);
      expect((await kept.load())!.trip.stops[1].state, up, reason: "the engine's trip is kept, not the phone's");
      first.pause();
      final c = make(kept: kept)..start();
      await pumpEventQueue();
      c.pause();
      expect(states(c.trip!), [dep, arr, up, up]);
    });

    test('a stop reached is kept at once', () async {
      final kept = KeptTrips();
      final c = make(kept: kept);
      await c.refresh();
      await pumpEventQueue();
      now = now.add(const Duration(seconds: 15));
      api.tripNow = trip(line, reached: 2, leftAt: now);
      await c.refresh();
      await pumpEventQueue();
      expect(lastReached((await kept.load())!.trip), 1);
    });

    test('positions that cannot be read: as before, the last trip', () async {
      final c = RoadController(api: api, vehicleId: 'v2', clock: () => now, unsentFixes: (_) async => throw StateError('x'));
      addTearDown(c.dispose);
      await c.refresh();
      api.fail = const EngineCheckException(null);
      await c.refresh();
      await pumpEventQueue();
      expect(states(c.trip!), [dep, up, up, up]);
      expect(c.offline, isTrue);
    });

    testWidgets('the screen says where the next stop comes from', (tester) async {
      final c = (await tester.runAsync(offlineAtStop2))!;
      await tester.pumpWidget(localizedApp(OnRoadScreen(controller: c), branded: true));
      await tester.pump();
      expect(find.textContaining("The next stop is shown from this phone's location"), findsOneWidget);
      expect(find.textContaining('Stop 2'), findsWidgets);
    });
  });
}
