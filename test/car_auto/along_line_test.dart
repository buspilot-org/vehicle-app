import 'package:buspilot_vehicle/src/car_auto/along_line.dart';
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
}
