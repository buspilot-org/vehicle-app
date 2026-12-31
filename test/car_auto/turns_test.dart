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

  test('two corners close together are two turns', () {
    for (final gap in [15.0, 30.0]) {
      expect(kinds(of(path([(90, 0), (-90, 0), (0, 0)], gap: gap))), containsAllInOrder([TurnKind.right, TurnKind.left]));
    }
    expect(kinds(of(path([(90, 0), (90, 0), (0, 0)], gap: 40))), [TurnKind.right, TurnKind.right]);
  });

  test('a station rotary: in, round, out; never the other way', () {
    for (final radius in [15.0, 20.0, 30.0]) {
      final t = kinds(of([...path([(-60, 8), (300, radius), (-60, 8)], gap: 3), (0, -200)]));
      expect(t.first, TurnKind.left, reason: '$radius m');
      expect(t.length, inInclusiveRange(2, 3), reason: '$radius m $t');
    }
  });

  test('back the way it came', () {
    final there = path([(90, 10)]);
    expect(kinds(of([...there, ...there.reversed.skip(1)])), [TurnKind.right, TurnKind.around, TurnKind.left]);
  });

  test('a recorded drive, with GPS that wanders', () {
    for (var seed = 1; seed <= 5; seed++) {
      final d = recordedOutAndBack(noise: 4, seed: seed);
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
  });
}
