import 'dart:math' as math;

import 'package:buspilot_vehicle/src/car_auto/along_line.dart';
import 'package:buspilot_vehicle/src/car_auto/turns.dart';
import 'package:buspilot_vehicle/src/map/geo_point.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/drive_fakes.dart';
import '../helpers/palace_loop.dart';

/// The turns told on the car's screen, from the line alone (vehicle-app#256).
void main() {
  List<Turn> of(List<(double, double)> xy) {
    final at = [0.0];
    for (var i = 1; i < xy.length; i++) {
      at.add(at.last + math.sqrt(math.pow(xy[i].$1 - xy[i - 1].$1, 2) + math.pow(xy[i].$2 - xy[i - 1].$2, 2)));
    }
    return turnsOf(xy, at);
  }

  /// 100 m north, then for each (degrees to the right, radius) an arc and
  /// [gap] metres straight on.
  List<(double, double)> path(List<(double, double)> arcs, {double gap = 100}) {
    var x = 0.0, y = 0.0, d = 0.0;
    final out = [(x, y)];
    void go(double m) {
      x += m * math.sin(d);
      y += m * math.cos(d);
      out.add((x, y));
    }

    go(100);
    for (final (degrees, radius) in arcs) {
      final turn = degrees * math.pi / 180;
      final pieces = radius == 0 ? 1 : math.max(3, (turn.abs() * radius / 5).round());
      for (var i = 0; i < pieces; i++) {
        d += turn / pieces / 2;
        if (radius > 0) go(turn.abs() * radius / pieces);
        d += turn / pieces / 2;
      }
      go(gap);
    }
    return out;
  }

  List<TurnKind> kinds(List<Turn> t) => [for (final x in t) x.kind];

  test('a real route round the palace: each corner once, where it is, and no bend', () {
    final line = [for (final (lat, lon) in palaceLoop) GeoPoint(lat, lon)];
    // A stop on the far side, as the line begins and ends at the same place.
    final along = AlongLine(line, [line.first, line[line.length ~/ 2], line.last]);
    final half = along.ahead(line.first, 1, heading: 190)!;
    final rest = along.ahead(line[line.length ~/ 2], 2)!;
    final turns = [...half.turns, for (final t in rest.turns) (at: t.at + half.metres, kind: t.kind)];
    // Compared with the turns a route service gives for this way.
    const right = TurnKind.right, left = TurnKind.left;
    expect(kinds(turns), [right, left, right, left, right, right, left, right, left, right]);
    const places = [138, 360, 1190, 3306, 3436, 3746, 5699, 5885, 5963, 6196];
    for (final (i, t) in turns.indexed) {
      expect(t.at, closeTo(places[i], 15));
    }
  });

  test('street corners, also rounded ones, but no wide bends', () {
    for (final radius in [0.0, 8.0, 15.0, 25.0]) {
      expect(kinds(of(path([(90, radius)]))), [TurnKind.right], reason: '$radius m');
      expect(kinds(of(path([(-90, radius)]))), [TurnKind.left], reason: '$radius m');
    }
    for (final radius in [40.0, 60.0, 150.0]) {
      expect(of(path([(90, radius), (-120, radius)])), isEmpty, reason: '$radius m');
    }
    expect(of(path([(30, 0), (-30, 0)])), isEmpty);
    expect(kinds(of(path([(140, 0)]))), [TurnKind.sharpRight]);
  });

  test('a wide sharp corner is one turn', () {
    for (final degrees in [130.0, 150.0, 170.0]) {
      for (final radius in [10.0, 15.0]) {
        expect(kinds(of(path([(degrees, radius)]))), [TurnKind.sharpRight], reason: '$degrees, $radius m');
      }
    }
    expect(kinds(of(path([(155, 0)]))), [TurnKind.sharpRight]);
  });

  test('two corners close together are two turns, each where it is', () {
    for (final gap in [15.0, 20.0, 25.0, 30.0, 35.0, 60.0]) {
      final same = of([(0, 0), (0, 200), (gap, 200), (gap, 0)]), other = of([(0, 0), (0, 200), (gap, 200), (gap, 400)]);
      expect(kinds(same), [TurnKind.right, TurnKind.right], reason: '$gap m');
      expect(kinds(other), [TurnKind.right, TurnKind.left], reason: '$gap m');
      for (final t in [same, other]) {
        expect(t.first.at, closeTo(200, 5), reason: '$gap m');
        expect(t.last.at, closeTo(200 + gap, 10), reason: '$gap m');
      }
    }
  });

  test('a station rotary: in, round, out; never the other way', () {
    for (final radius in [12.0, 15.0, 20.0, 25.0, 30.0]) {
      final t = kinds(of(path([(-60, 8), (300, radius), (-60, 8)], gap: 3)..removeLast()));
      const right = {TurnKind.right, TurnKind.sharpRight};
      // Round a small one, the way in is too short to be told.
      if (radius >= 20) expect(t.first, TurnKind.left, reason: '$radius m $t');
      final round = t.skipWhile((k) => k == TurnKind.left).toList();
      expect(round.first, isIn(right), reason: '$radius m $t');
      expect(round.skipWhile(right.contains), everyElement(TurnKind.left), reason: '$radius m $t');
      expect(t, isNot(contains(TurnKind.around)), reason: '$radius m');
      expect(t.length, inInclusiveRange(1, 4), reason: '$radius m $t');
    }
  });

  test('in to a stop and out again, from a corner', () {
    for (final way in [15.0, 20.0, 30.0, 38.0, 60.0]) {
      final t = of([(0, 0), (0, 200), (-way, 200), (0, 200), (0, 400)]);
      expect(kinds(t), [TurnKind.left, TurnKind.around, TurnKind.left], reason: '$way m');
      expect(t[1].at, closeTo(200 + way, 2));
    }
  });

  test('turning round at a stop is told after it, not before', () {
    final line = [for (final y in [0, 100, 200, 260, 200, 100, 0]) GeoPoint(35 + y / 111320, 139)];
    final a = AlongLine([...line, const GeoPoint(35, 138.999)], [line.first, line[3], const GeoPoint(35, 138.999)]);
    expect(a.ahead(line[1], 1, heading: 0)!.turns, isEmpty);
    expect(a.ahead(line[3], 2)!.turns.first.kind, TurnKind.around);
  });

  test('turning round a little before a stop is told before it', () {
    // Six metres wide, the stop on the other side of the road.
    GeoPoint p(double x, double y) => GeoPoint(35 + y / 111320, 139 + x / 91187);
    final line = [p(0, 0), p(0, 100), p(0, 200), p(6, 200), p(6, 100), p(6, 0), p(100, 0)];
    for (final after in [10.0, 15.0, 19.0]) {
      final stop = p(6, 200 - after);
      final ahead = AlongLine(line, [line.first, stop, line.last]).ahead(line[1], 1, heading: 0);
      expect(ahead?.turns.map((t) => t.kind), [TurnKind.around], reason: '$after m');
    }
  });

  test('back the way it came', () {
    final there = path([(90, 10)]);
    expect(kinds(of([...there, ...there.reversed.skip(1)])), [TurnKind.right, TurnKind.around, TurnKind.left]);
  });

  test('a recorded drive, with GPS that wanders', () {
    for (var seed = 1; seed <= 20; seed++) {
      final d = recordedOutAndBack(noise: 2, seed: seed);
      final a = AlongLine(d.points, [d.points.first, d.points.last]);
      final there = a.ahead(d.points.first, 1, heading: 90);
      expect(there, isNull, reason: 'it begins and ends at the same place');
      final xy = [
        for (final p in d.points)
          ((p.lon - d.points.first.lon) * 111320 * math.cos(d.points.first.lat * math.pi / 180), (p.lat - d.points.first.lat) * 111320),
      ];
      expect(kinds(of(xy)), [TurnKind.left, TurnKind.around, TurnKind.right], reason: 'seed $seed');
    }
  });

  test('a bus bay is no turn', () {
    expect(of([(0, 0), (0, 100), (4, 106), (4, 130), (0, 136), (0, 250)]), isEmpty);
  });

  test('a line that only joins the stops tells nothing', () {
    expect(of([(0, 0), (0, 800), (900, 800), (900, 0), (0, 0)]), isEmpty);
    expect(of([(0, 0), (0, 80)]), isEmpty);
    // Also where the stops are near each other.
    final stops = [for (final (x, y) in [(0, 0), (0, 2), (2, 2), (2, 4), (4, 4)]) GeoPoint(35 + y / 1000, 139 + x / 1000)];
    expect(AlongLine(stops, stops).ahead(stops[1], 2, heading: 90)!.turns, isEmpty);
    // A stop in any order has no place here.
    expect(AlongLine(stops, [...stops.take(3), null, stops.last]).ahead(stops[1], 2, heading: 90)!.turns, isEmpty);
  });
}
