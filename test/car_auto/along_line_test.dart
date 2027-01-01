import 'package:buspilot_vehicle/src/car_auto/along_line.dart';
import 'package:buspilot_vehicle/src/car_auto/turns.dart';
import 'package:buspilot_vehicle/src/map/geo_point.dart';
import 'package:flutter_test/flutter_test.dart';

/// Metres east and north of a corner in Kobe.
GeoPoint at(double x, double y) => GeoPoint(34.69 + y / 111320, 135.19 + x / (111320 * 0.82226));

void main() {
  test('counts along the road, not straight across', () {
    final a = AlongLine([at(0, 0), at(1000, 0), at(1000, 1000)], [at(0, 0), at(1000, 1000)]);
    expect(a.toStop(at(500, 10), 1), closeTo(1500, 5));
    expect(a.toStop(at(1000, 900), 1), closeTo(100, 5));
  });

  test('a road driven there and back: the place counts between the stops before and after it', () {
    final a = AlongLine([at(0, 0), at(1000, 0), at(0, 0)], [at(0, 0), at(500, 0), at(1000, 0), at(500, 0), at(0, 0)]);
    expect(a.toStop(at(300, 0), 1), closeTo(200, 5));
    expect(a.toStop(at(800, 0), 2), closeTo(200, 5));
    expect(a.toStop(at(800, 0), 3), closeTo(300, 5), reason: 'on the way back');
    expect(a.toStop(at(300, 0), 4), closeTo(300, 5));
  });

  test('off the line, or a stop without a place: no number', () {
    final a = AlongLine([at(0, 0), at(1000, 0)], [at(0, 0), null, at(1000, 0), at(500, 400)]);
    expect(a.toStop(at(500, 200), 2), isNull);
    expect(a.toStop(at(500, 0), 1), isNull);
    expect(a.toStop(at(500, 0), 3), isNull, reason: 'the stop is not on the line');
    expect(a.toStop(at(500, 0), 2), closeTo(500, 5));
  });

  test('at the stop it is 0, not less', () {
    final a = AlongLine([at(0, 0), at(500, 0), at(500, 0), at(1000, 0)], [at(0, 0), at(500, 0), at(1000, 0)]);
    expect(a.toStop(at(520, 0), 1), closeTo(0, 1));
  });

  test('out and back without a stop at the end: the direction tells which way, without it no number', () {
    final a = AlongLine([at(0, 0), at(1000, 0), at(200, 0)], [at(0, 0), at(200, 0)]);
    expect(a.toStop(at(500, 5), 1, heading: 90), isNull, reason: 'the line passes the stop twice');
    final b = AlongLine([at(0, 0), at(1000, 0), at(200, 0), at(200, 500)], [at(0, 0), at(200, 500)]);
    expect(b.toStop(at(500, 5), 1, heading: 92), closeTo(1800, 5));
    expect(b.toStop(at(500, 5), 1, heading: 268), closeTo(800, 5));
    expect(b.toStop(at(500, 5), 1), isNull);
  });

  test('a stop served only on the way back, across the road: no number rather than a wrong one', () {
    final a = AlongLine([at(0, 0), at(1000, 0), at(0, 0)], [at(0, 0), at(500, 10), at(0, 0)]);
    expect(a.toStop(at(300, 0), 1, heading: 90), isNull);
    expect(a.toStop(at(300, 0), 2, heading: 270), closeTo(300, 5));
  });

  group('near a corner', () {
    // East, right at (500, 0), south, left at (500, -400), east to the stop.
    final line = [
      for (var x = 0.0; x <= 500; x += 100) at(x, 0),
      for (var y = -100.0; y >= -400; y -= 100) at(500, y),
      for (var x = 600.0; x <= 900; x += 100) at(x, -400),
    ];
    final a = AlongLine(line, [at(0, 0), at(900, -400)]);
    TurnKind? next(GeoPoint bus, {double? heading, bool old = false}) => a.ahead(bus, 1, heading: heading, headingIsOld: old)?.turns.first.kind;

    test('no direction yet, a little beside the road: the bus has not turned (#288)', () {
      // Nearer to the road after the corner.
      for (final (x, y) in [(495.0, -8.0), (490.0, -15.0), (485.0, -20.0), (480.0, -24.0)]) {
        expect(next(at(x, y)), TurnKind.right, reason: '$x, $y');
      }
      expect(next(at(500, -34)), TurnKind.left, reason: 'clearly after it');
      // An old one that fits no road near is as good as none.
      expect(next(at(490, -15), heading: 0, old: true), TurnKind.right);
      expect(next(at(490, -15), heading: 0), TurnKind.left);
    });

    test('an old direction does not put the bus after the corner (#288)', () {
      for (final before in [27.0, 40.0, 55.0]) {
        final ahead = a.ahead(at(500 - before, 0), 1, heading: 180, headingIsOld: true)!;
        expect(ahead.turns.first.kind, TurnKind.right, reason: '$before m before');
        expect(ahead.turns.first.at, closeTo(before, 3));
      }
    });

    test('a bus that went round the corner with its old direction has turned (#289)', () {
      for (final after in [27.0, 34.0, 55.0]) {
        final ahead = a.ahead(at(500, -after), 1, heading: 90, headingIsOld: true)!;
        expect(ahead.turns.first.kind, TurnKind.left, reason: '$after m after');
        expect(ahead.metres, closeTo(800 - after, 3));
      }
    });

    test('a direction that is not old counts, however far off GPS is', () {
      for (final (x, y) in [(497.0, -24.0), (488.0, -34.0), (495.0, -45.0)]) {
        expect(next(at(x, y), heading: 90), TurnKind.right, reason: '$x, $y');
      }
      expect(next(at(500, -8), heading: 180), TurnKind.left, reason: 'the new one: done at once');
      // In to a yard: it fits no road, and tells nothing again.
      expect(next(at(500, -15), heading: 270), TurnKind.left);
    });

    test('an old direction still tells the side of a road driven there and back', () {
      // North, then back south 30 m beside it, then east.
      final b = AlongLine(
        [for (var y = 0.0; y <= 300; y += 50) at(0, y), for (var y = 300.0; y >= 0; y -= 50) at(30, y), at(300, 0)],
        [at(0, 0), at(300, 0)],
      );
      for (final x in [0.0, 12.0, 30.0]) {
        expect(b.ahead(at(x, 100), 1, heading: 0, headingIsOld: true)!.metres, closeTo(800, 5), reason: '$x m');
        expect(b.ahead(at(x, 100), 1, heading: 180, headingIsOld: true)!.metres, closeTo(370, 5), reason: '$x m');
      }
    });

    test('round a corner in to a road driven there and back: no number rather than a wrong one', () {
      final b = AlongLine(
        [for (var x = 0.0; x <= 500; x += 50) at(x, 0), for (var y = -50.0; y >= -300; y -= 50) at(500, y), for (var y = -250.0; y <= 0; y += 50) at(500, y), for (var x = 550.0; x <= 900; x += 50) at(x, 0)],
        [at(0, 0), at(900, 0)],
      );
      expect(b.ahead(at(500, -55), 1, heading: 90, headingIsOld: true), isNull);
      expect(b.ahead(at(500, -55), 1, heading: 180)!.metres, closeTo(945, 5));
    });

    test('20 m before a corner, GPS does not overrule an old direction', () {
      expect(a.ahead(at(480, 0), 1, heading: 180, headingIsOld: true)!.metres, closeTo(800, 3));
    });

    test('a turn before the stop the bus just left is not told again', () {
      final b = AlongLine(line, [at(0, 0), at(500, -15), at(900, -400)]);
      expect(b.ahead(at(500, -15), 2)!.turns.first.kind, TurnKind.left);
    });
  });

  test('no such stop', () {
    expect(AlongLine([at(0, 0), at(1000, 0)], []).toStop(at(1, 0), -1), isNull);
  });
}
