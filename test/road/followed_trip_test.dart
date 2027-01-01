// The next stop moves on without signal, from the phone's own positions
// (vehicle-app#186).
import 'dart:math';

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

/// [t] after [fixes] on the line through [way].
({RoadTrip trip, bool current}) follow(RoadTrip t, List<GeoPoint> way, List<PhoneFix> fixes, {DateTime? now}) =>
    TripFollower.of(t, way)!.follow(fixes, now ?? fixes.last.time);

void main() {
  group('TripFollower', () {
    final line = [at(0), at(1000), at(2000), at(3000)];
    List<StopState> after(List<GeoPoint> points, {RoadTrip? t, List<GeoPoint>? way}) => states(follow(t ?? trip(line), way ?? line, drive(points)).trip);

    test('on the way: the same next stop, the bus where the phone is', () {
      final f = follow(trip(line), line, drive(east(100, 700)));
      expect(states(f.trip), [dep, up, up, up]);
      expect(f.trip.bus!.lon, closeTo(at(640).lon, 1e-9));
      expect(f.trip.heading, 90);
      expect(f.current, isTrue);
    });

    test('standing at the next stop: arrived; driving off: departed', () {
      final fixes = drive([...east(100, 910), at(1000), at(1003), at(1002)]);
      expect(states(follow(trip(line), line, fixes).trip), [dep, arr, up, up]);
      final on = [...fixes, ...drive(east(1090, 1360), start: fixes.last.time)];
      final t = follow(trip(line), line, on).trip;
      expect(states(t), [dep, dep, up, up]);
      expect(RoadView.of(t, on.last.time).ringStop!.sequence, 3);
    });

    test('driving past a stop without a halt: passed', () {
      expect(after(east(190, 1460, step: 180)), [dep, pas, up, up]);
    });

    test('a red light before the stop: not left before the bus is beyond it', () {
      final before = [...east(100, 910), at(975), at(976), at(977)];
      expect(after(before), [dep, arr, up, up]);
      expect(after([...before, at(985), at(1000), at(1000)]), [dep, arr, up, up]);
      expect(after([...east(100, 820), at(900), at(901), at(902)]), [dep, up, up, up], reason: 'a light farther away');
    });

    test('one wrong position (GPS): nothing moves on', () {
      expect(after([at(100), at(200), at(980), at(300), at(400)]), [dep, up, up, up]);
      expect(after([at(100), at(200), at(700), at(300), at(400)]), [dep, up, up, up]);
      expect(after([...east(100, 910), at(1000), at(1002), at(1160), at(1001)]), [dep, arr, up, up]);
    });

    test('a stop across the road, served on the way back', () {
      // Out to 2000 and back 15 m beside it; stop 2 is on the way back.
      final way = [at(0), at(2000), at(2000, 15), at(0, 15)];
      final t = trip([at(0), at(1000, 20), at(0, 20)]);
      final out = [...east(100, 910), at(1000), at(1001), at(1002), ...east(1090, 1900)];
      expect(after(out, t: t, way: way), [dep, up, up], reason: 'halted across the road, but not served yet');
      final back = [...out, at(2000), at(2000, 15), for (var x = 1910.0; x > 1050; x -= 90) at(x, 15), at(1000, 15), at(1000, 15), at(1000, 15)];
      expect(after(back, t: t, way: way), [dep, arr, up]);
    });

    test('a stop on a side street, near the one after it', () {
      // Along to 800, back a bit, up to stop 2 and back to stop 3 at 800.
      final way = [at(0), at(850), at(850, 400), at(500, 400), at(500, 60), at(780, 60), at(800, 0)];
      final t = trip([at(0), at(500, 400), at(800)]);
      expect(after([...east(100, 640), at(720), at(800), at(800), at(801)], t: t, way: way), [dep, up, up]);
    });

    test('a loop that starts and ends at the same place: not at its end yet', () {
      final loop = [at(0), at(1000), at(1000, 800), at(0, 800), at(0)];
      final t = trip([at(0), at(1000, 800), at(0)], standing: true);
      expect(after([at(0), at(1), at(0), at(1)], t: t, way: loop), [arr, up, up]);
      expect(after([at(0), ...east(90, 990)], t: t, way: loop), [dep, up, up]);
    });

    test('stops passed while the trip was not read: caught up along the line', () {
      final far = [for (var i = 0; i < 9; i++) at(i * 1000)];
      final fixes = drive([at(6400), at(6490), at(6580)], start: t0.add(const Duration(minutes: 10)));
      expect(states(follow(trip(far), far, fixes).trip), [dep, pas, pas, pas, pas, pas, pas, up, up]);
    });

    test('a stop without a place holds nothing up', () {
      final t = trip([at(0), null, at(2000), at(3000)]);
      expect(after(east(100, 1400), t: t), [dep, up, up, up]);
      expect(after(east(100, 2300), t: t), [dep, pas, pas, up]);
    });

    test('the last stop is only ever arrived at', () {
      final t = trip([at(0), at(1000)]);
      final on = [at(0), at(1600)];
      expect(after(east(100, 1500), t: t, way: on), [dep, up]);
      expect(after([...east(100, 910), at(1000), at(1000)], t: t, way: on), [dep, arr]);
    });

    test('away from the line, before the last stop known, a poor position: nothing', () {
      final off = follow(trip(line), line, drive([at(1000, 300), at(1000, 300)]));
      expect(states(off.trip), [dep, up, up, up]);
      expect(off.current, isFalse);
      final late = trip(line, leftAt: t0.add(const Duration(minutes: 10)));
      expect(identical(follow(late, line, drive([at(1000), at(1000)])).trip, late), isTrue);
      final poor = trip(line);
      expect(identical(follow(poor, line, drive([at(1000), at(1000)], accuracy: 900)).trip, poor), isTrue);
    });

    test('positions that stopped coming no longer say where the bus is', () {
      final driving = drive(east(100, 700));
      final later = follow(trip(line), line, driving, now: driving.last.time.add(const Duration(minutes: 3)));
      expect(later.current, isFalse);
      expect(later.trip.bus, isNull);
      // Standing: the tracking pauses.
      final standing = drive([...east(100, 910), at(1000), at(1000)]);
      expect(follow(trip(line), line, standing, now: standing.last.time.add(const Duration(minutes: 14))).current, isTrue);
    });

    test('no line, or a planned trip: not followed', () {
      expect(TripFollower.of(trip(line), null), isNull);
      expect(TripFollower.of(trip(line), const []), isNull);
      expect(TripFollower.of(trip(line, reached: 0, status: 'planned'), line), isNull);
    });

    test('waiting near the start of a loop: not at its end, however long', () {
      // Out at y = 0, back at y = 90; the bus waits at y = 70.
      final way = [at(0), at(2000), at(2000, 90), at(0, 90)];
      final t = trip([at(0), at(1000), at(1500, 90), at(0, 90)]);
      final waiting = [for (var i = 0; i < 60; i++) at(i.isEven ? 3 : 0, 70)];
      expect(after(waiting, t: t, way: way), [dep, up, up, up]);
      final parked = [
        for (var i = 1; i < 4; i++) PhoneFix(point: at(0, 70), time: t0.add(Duration(minutes: 15 * i))),
      ];
      expect(states(follow(t, way, parked).trip), [dep, up, up, up]);
      expect(after([...waiting, at(80), ...east(170, 1200)], t: t, way: way), [dep, pas, up, up]);
    });

    test('a detour on the road back, against its direction: no stop skipped', () {
      final way = [at(0), at(2000), at(2000, 90), at(0, 90)];
      final t = trip([at(0), at(700), at(1200), at(2000), at(0, 90)]);
      for (final step in [12.0, 25.0, 90.0]) {
        expect(after([at(100), at(200), for (var x = 300.0; x < 1400; x += step) at(x, 90)], t: t, way: way), [dep, up, up, up, up], reason: '$step m');
      }
    });

    test('a stop the line comes by twice: the way back, and not said to be followed', () {
      final way = [at(0), at(2000), at(2000, 20), at(0, 20)];
      final t = trip([at(0), at(1000, 2), at(0, 20)]);
      final f = follow(t, way, drive(east(100, 1500)));
      expect(states(f.trip), [dep, up, up]);
      expect(f.current, isFalse);
    });

    test('out and back on the same road, the end of it a stop', () {
      final way = [at(0), at(2000), at(0)];
      final t = trip([at(0), at(1000), at(2000), at(1000), at(0)]);
      final out = [...east(100, 1900), at(2000), at(2000), at(2000)];
      expect(after(out, t: t, way: way), [dep, pas, arr, up, up]);
      expect(after([...out, for (var x = 1910.0; x > 800; x -= 90) at(x)], t: t, way: way), [dep, pas, dep, pas, up]);
    });

    test('stops that do not fit the line, or the next one away from it: not said to be followed', () {
      expect(TripFollower.of(trip([at(0), at(2000), at(1000)]), line), isNull);
      expect(TripFollower.of(trip([at(0, 500), at(2000, 500)]), line), isNull);
      expect(follow(trip([at(0), at(1000, 60), at(2000)]), line, drive(east(100, 700))).current, isFalse);
    });

    test('parked: a position every 15 min still says where the bus is', () {
      final standing = drive([...east(100, 910), at(1000), at(1000)]);
      final beat = PhoneFix(point: at(1004), time: standing.last.time.add(const Duration(minutes: 15)));
      expect(follow(trip(line), line, [...standing, beat], now: beat.time.add(const Duration(minutes: 5))).current, isTrue);
    });

    test('waiting near the start of a loop with GPS noise: no stop skipped', () {
      for (final turn in [300.0, 500.0, 1000.0]) {
        final way = [at(0), at(turn), at(turn, 90), at(0, 90)];
        final t = trip([at(0), at(turn / 2), at(turn / 2, 90), at(0, 90)]);
        for (final noise in [8.0, 15.0, 25.0]) {
          for (final minutes in [0, 5]) {
            for (final (x, y) in [(0.0, 45.0), (-60.0, 90.0), (40.0, 90.0)]) {
              for (var seed = 0; seed < 25; seed++) {
                final r = Random(seed);
                double off() => noise * sqrt(-2 * log(1 - r.nextDouble())) * cos(2 * pi * r.nextDouble());
                final fixes = [
                  for (var i = 1; i <= 60; i++)
                    PhoneFix(point: at(x + off(), y + off()), time: t0.add(Duration(minutes: minutes, seconds: 10 * i))),
                ];
                expect(states(follow(t, way, fixes).trip).skip(1), everyElement(up), reason: 'turn $turn, noise $noise, gap $minutes min, at $x/$y, seed $seed');
              }
            }
          }
        }
      }
    });

    test('a road back 25 or 40 m away: no stop skipped, and not said to be followed', () {
      for (final y in [25.0, 40.0]) {
        final f = follow(trip([at(0), at(1000, 2), at(0, y)]), [at(0), at(2000), at(2000, y), at(0, y)], drive(east(100, 1500)));
        expect(states(f.trip), [dep, up, up], reason: '$y m');
        expect(f.current, isFalse, reason: '$y m');
        expect(f.trip.bus, isNotNull, reason: 'the bus itself is known');
      }
    });

    test('found again after a detour, with a position every 1 to 10 s', () {
      final way = [at(0), at(5000)];
      final t = trip([at(0), at(600), at(3000), at(5000)]);
      for (final s in [1, 2, 5, 10]) {
        final step = 9.0 * s;
        final path = [
          for (var x = step; x < 400; x += step) at(x),
          for (var y = 0.0; y < 300; y += step) at(400, y),
          for (var x = 400.0; x < 1000; x += step) at(x, 300),
          for (var y = 300.0; y > 0; y -= step) at(1000, y),
          for (var x = 1000.0; x < 2300; x += step) at(x),
        ];
        final fixes = [for (final (i, p) in path.indexed) PhoneFix(point: p, time: t0.add(Duration(seconds: s * (i + 1))))];
        final f = follow(t, way, fixes);
        expect(states(f.trip), [dep, pas, up, up], reason: 'every $s s');
        expect(f.current, isTrue, reason: 'every $s s');
      }
    });

    test('a loop that ends 30 m from its stop is followed', () {
      final way = [at(0), at(1000), at(1000, 500), at(0, 500), at(0, 30)];
      final t = trip([at(0), at(500), at(500, 500), at(0)]);
      final f = follow(t, way, drive(east(100, 800)));
      expect(states(f.trip), [dep, pas, up, up]);
      expect(f.current, isTrue);
    });

    test('parked after one step of GPS noise: still says where the bus is', () {
      final parked = drive([...east(100, 910), at(1000), at(1015)]);
      final beat = PhoneFix(point: at(1004), time: parked.last.time.add(const Duration(minutes: 15)));
      expect(follow(trip(line), line, [...parked, beat], now: beat.time.add(const Duration(minutes: 5))).current, isTrue);
    });

    test('a halt beside the line after a gap, near the turn: no stop skipped', () {
      final way = [at(0), at(2000), at(2000, 90), at(0, 90)];
      final t = trip([at(0), at(500), at(1900), at(2000, 45), at(1000, 90), at(0, 90)]);
      for (final x in [1650.0, 1750.0, 1850.0]) {
        for (final y in [55.0, 65.0, 75.0]) {
          for (final gap in [40, 240]) {
            final halt = [
              for (var i = 0; i < 12; i++) PhoneFix(point: at(x + (i.isEven ? 3 : 0), y), time: t0.add(Duration(seconds: gap + 10 * i))),
            ];
            expect(states(follow(t, way, halt).trip).skip(2), everyElement(up), reason: '$x/$y after $gap s');
          }
        }
      }
    });

    test('a short detour against the road back, a position every 1 to 3 s: no stop skipped', () {
      final way = [at(0), at(2000), at(2000, 90), at(0, 90)];
      final t = trip([at(0), at(1000), at(1850), at(2000, 45), at(0, 90)]);
      for (final s in [1, 2, 3]) {
        final step = 7.0 * s;
        final path = [
          for (var x = step; x < 1700; x += step) at(x),
          for (var y = 0.0; y < 90; y += step) at(1700, y),
          for (var x = 1700.0; x < 1985; x += step) at(x, 90),
        ];
        final fixes = [for (final (i, p) in path.indexed) PhoneFix(point: p, time: t0.add(Duration(seconds: s * (i + 1))))];
        expect(states(follow(t, way, fixes).trip), [dep, pas, up, up, up], reason: 'every $s s');
      }
    });

    test('a halt far from the line: not said to be followed, no old place on the map', () {
      final t = trip([at(0), at(1000), at(5000)]);
      final away = [for (var x = 600.0; x < 3000; x += 90) at(x, 400)];
      final f = follow(t, [at(0), at(5000)], drive([...east(90, 540), ...away, away.last, away.last, away.last]));
      expect(f.current, isFalse);
      expect(f.trip.bus, isNull);
    });

    test('normal drives with drifting GPS noise: every stop shown, none early, none late', () {
      final winding = [for (var x = 0.0; x <= 6000; x += 20) at(x, 150 * sin(x / 180))];
      final outAndBack = [for (var x = 0.0; x <= 3000; x += 20) at(x), for (var x = 2980.0; x >= 0; x -= 20) at(x)];
      for (final (name, way, stopEvery) in [('winding', winding, 45), ('out and back', outAndBack, 50)]) {
        double x(GeoPoint p) => (p.lon - at(0).lon) / (at(1).lon - at(0).lon);
        double y(GeoPoint p) => (p.lat - at(0).lat) / (at(0, 1).lat - at(0).lat);
        final along = [0.0];
        for (var i = 1; i < way.length; i++) {
          along.add(along.last + sqrt(pow(x(way[i]) - x(way[i - 1]), 2) + pow(y(way[i]) - y(way[i - 1]), 2)));
        }
        final stopAt = [for (var i = 0; i < way.length - 20; i += stopEvery) i, way.length - 1];
        final t = trip([for (final i in stopAt) way[i]]);
        for (final every in [1, 10]) {
          for (final speed in [8.0, 25.0]) {
            for (var seed = 0; seed < 8; seed++) {
              final r = Random(seed);
              double off() => sqrt(-2 * log(1 - r.nextDouble())) * cos(2 * pi * r.nextDouble());
              final keep = exp(-every / 60);
              var dx = 0.0, dy = 0.0, m = 0.0, halt = 0, stop = 1;
              final fixes = <PhoneFix>[];
              final truth = <double>[];
              for (var s = 1; m < along.last - 1; s++) {
                if (halt > 0) {
                  halt--;
                } else {
                  final to = along[stopAt[stop]];
                  if (m < to && m + speed >= to) {
                    m = to;
                    if (r.nextBool()) halt = 25;
                    if (stop < stopAt.length - 1) stop++;
                  } else {
                    m = min(m + speed, along.last);
                  }
                }
                if (s % every != 0) continue;
                dx = keep * dx + 8 * sqrt(1 - keep * keep) * off();
                dy = keep * dy + 8 * sqrt(1 - keep * keep) * off();
                final i = max(1, along.indexWhere((a) => a >= m));
                final f = (m - along[i - 1]) / (along[i] - along[i - 1]);
                fixes.add(
                  PhoneFix(
                    point: at(x(way[i - 1]) * (1 - f) + x(way[i]) * f + dx, y(way[i - 1]) * (1 - f) + y(way[i]) * f + dy),
                    time: t0.add(Duration(seconds: s)),
                  ),
                );
                truth.add(m);
              }
              final follower = TripFollower.of(t, way)!;
              final why = '$name, every $every s, $speed m/s, seed $seed';
              final passedAt = <int, DateTime>{};
              for (var n = 1; n <= fixes.length; n++) {
                final now = fixes[n - 1].time;
                final base = lastReached(follower.follow(fixes.sublist(0, n), now).trip);
                expect(along[stopAt[base]] - truth[n - 1], lessThan(80), reason: 'early: stop $base, $why');
                for (var i = 1; i < stopAt.length - 1; i++) {
                  if (truth[n - 1] > along[stopAt[i]] + 50) passedAt.putIfAbsent(i, () => now);
                  if (passedAt[i] case final since? when base < i) {
                    expect(now.difference(since).inSeconds, lessThan(90), reason: 'late: stop $i, $why');
                  }
                }
              }
            }
          }
        }
      }
    });

    test('a long trip with many positions is quick', () {
      final way = [for (var i = 0; i <= 5000; i++) at(i * 10)];
      final t = trip([for (var i = 0; i <= 50; i++) at(i * 1000)]);
      final fixes = drive([for (var i = 0; i < 2400; i++) at(20.0 * i)]);
      final w = Stopwatch()..start();
      expect(lastReached(follow(t, way, fixes).trip), greaterThan(40));
      expect(w.elapsedMilliseconds, lessThan(2000));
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
      api = FakeRoadApi(tripNow: trip(line))..lineNow = line;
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
      await pumpEventQueue();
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

    test('without a line: the last trip, nothing guessed', () async {
      api.lineNow = const [];
      final c = await offlineAtStop2();
      expect(states(c.trip!), [dep, up, up, up]);
      expect(c.followsPhone, isFalse);
    });

    test('a position dated ahead does not hide the others', () async {
      final c = await offlineAtStop2();
      queue.add(PhoneFix(point: at(1000), time: now.add(const Duration(days: 1))));
      now = now.add(const Duration(minutes: 1));
      await c.refresh();
      await pumpEventQueue();
      queue.insertAll(queue.length - 1, drive(east(1090, 1360), start: now));
      now = now.add(const Duration(minutes: 1));
      await c.refresh();
      await pumpEventQueue();
      expect(c.view!.ringStop!.sequence, 3);
    });

    test('no new positions: no longer said to be from this phone', () async {
      final c = await offlineAtStop2();
      now = now.add(const Duration(minutes: 20));
      await c.refresh();
      await pumpEventQueue();
      expect(c.followsPhone, isFalse);
      expect(states(c.trip!), [dep, arr, up, up], reason: 'what was seen still holds');
    });

    testWidgets('while the screen shows, the positions are read by themselves; not after a pause', (tester) async {
      final c = make()..start();
      await tester.pump();
      api.fail = const EngineCheckException(null);
      await c.refresh();
      queue = drive([...east(100, 910), at(1000), at(1000)]);
      now = queue.last.time;
      await tester.pump(c.followEvery);
      await tester.pump();
      expect(states(c.trip!), [dep, arr, up, up]);
      c.pause();
      queue.addAll(drive(east(1090, 1360), start: now));
      now = queue.last.time;
      await tester.pump(c.followEvery * 3);
      expect(states(c.trip!), [dep, arr, up, up]);
    });

    test('without signal the next stop moves on', () async {
      final c = await offlineAtStop2();
      expect(states(c.trip!), [dep, arr, up, up]);
      expect(c.followsPhone, isTrue);
      queue.addAll(drive(east(1090, 1360), start: queue.last.time));
      now = queue.last.time;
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
      expect(find.textContaining("The next stop is shown from this device's location"), findsOneWidget);
      expect(find.textContaining('Stop 2'), findsWidgets);
    });
  });
}
