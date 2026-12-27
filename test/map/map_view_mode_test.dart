import 'dart:math' as math;

import 'package:buspilot_vehicle/src/map/geo_point.dart';
import 'package:buspilot_vehicle/src/map/map_view_mode.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

/// How the map follows the bus on large screens (vehicle-app#247).
void main() {
  const bus = GeoPoint(35.68, 139.76);
  const height = 500.0;
  double north(GeoPoint p) => (p.lat - bus.lat) * 111320;
  double east(GeoPoint p) => (p.lon - bus.lon) * 111320 * math.cos(bus.lat * math.pi / 180);

  /// Where the bus shows below the middle, as a part of the map's height:
  /// a pinhole camera 1.5 map heights from the point it looks at.
  double below(FollowCamera c) {
    final px = 40075016.686 * math.cos(bus.lat * math.pi / 180) / (512 * math.pow(2, c.zoom));
    final d = math.sqrt(math.pow(north(c.target), 2) + math.pow(east(c.target), 2)) / px;
    final tilt = c.pitch * math.pi / 180;
    return 1.5 * d * math.cos(tilt) / (1.5 * height - d * math.sin(tilt));
  }

  test('each view: turning or not, and the bus where it should be', () {
    for (final m in MapViewMode.values) {
      final c = followCamera(bus, 90, m, height);
      expect(c.bearing, m == MapViewMode.northUp ? 0 : 90, reason: m.name);
      expect(c.pitch, inInclusiveRange(0, 60));
      expect(below(c), closeTo(m.ahead, 0.01), reason: m.name);
      // Looking ahead: the bus drives east.
      expect(north(c.target), closeTo(0, 0.1));
      if (m != MapViewMode.northUp) expect(east(c.target), greaterThan(50), reason: m.name);
    }
    expect(followCamera(bus, 90, MapViewMode.northUp, height).target, bus);
    expect(followCamera(bus, null, MapViewMode.headingUp, height).bearing, 0, reason: 'direction unknown');
    expect(followCamera(bus, 90, MapViewMode.headingUp, 0).target, bus, reason: 'no size yet');
  });

  test('a tap goes round all views', () {
    var m = MapViewMode.headingUp;
    final seen = <MapViewMode>[for (var i = 0; i < 4; i++) m = m.next];
    expect(seen.toSet(), MapViewMode.values.toSet());
    expect(seen.last, MapViewMode.headingUp);
  });

  test('a standing bus keeps its direction', () {
    final h = BusHeading();
    expect(h.update(null, null), isNull);
    expect(h.update(bus, null), isNull);
    expect(h.update(bus, 90), 90);
    expect(h.update(GeoPoint(bus.lat + 2 / 111320, bus.lon), 200), 90, reason: 'moved 2 m');
    // Slowly round a corner: the small steps add up.
    expect(h.update(GeoPoint(bus.lat + 6 / 111320, bus.lon), 10), 10);
    expect(h.update(GeoPoint(bus.lat + 20 / 111320, bus.lon), null), 10, reason: 'unknown now');
    expect(h.update(GeoPoint(bus.lat + 40 / 111320, bus.lon), -10), 350);
  });

  test('the arrow points where the bus goes; none on phones', () {
    final f = (busArrowGeoJson(bus, 90, MapViewMode.northUp)['features']! as List).single as Map;
    final ring = ((f['geometry'] as Map)['coordinates'] as List).single as List;
    expect(ring.first, ring.last);
    final tip = ring.first as List<double>;
    expect(tip[0], greaterThan(bus.lon));
    expect(tip[1], closeTo(bus.lat, 1e-7));
    for (final none in [busArrowGeoJson(bus, 90, null), busArrowGeoJson(bus, null, MapViewMode.close), busArrowGeoJson(null, 90, MapViewMode.close)]) {
      expect(none['features'], isEmpty);
    }
  });

  group('the choice', () {
    test('is kept on the device', () async {
      SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
      final a = MapViewChoice();
      await a.load();
      expect(a.value, MapViewMode.headingUp);
      await a.showNext();
      final b = MapViewChoice();
      await b.load();
      expect(b.value, MapViewMode.northUp);
      // A tap before the stored choice was read wins.
      final c = MapViewChoice();
      final loading = c.load();
      await c.showNext();
      await loading;
      expect(c.value, MapViewMode.northUp);
      // Closed meanwhile: nothing happens.
      final d = MapViewChoice();
      final late = d.load();
      d.dispose();
      await late;
    });

    test('something unknown stored: the default', () async {
      SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.withData({'ui.map-view': 'sideways'});
      final a = MapViewChoice();
      await a.load();
      expect(a.value, MapViewMode.headingUp);
    });
  });
}
