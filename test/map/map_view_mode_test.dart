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

  GeoPoint up(double metres) => GeoPoint(bus.lat + metres / 111320, bus.lon);

  test('a standing bus keeps its direction', () {
    final h = BusHeading();
    expect(h.update(null, null), isNull);
    expect(h.update(bus, 90), 90);
    expect(h.update(up(4), 200), 90, reason: 'moved 4 m');
    // Slowly round a corner: the small steps add up.
    expect(h.update(up(8), 200), 90);
    expect(h.update(up(12), 20), 20);
    // With the car's speed: only while it drives, then at once.
    expect(h.update(up(30), 200, speedKmh: 3), 20);
    expect(h.update(up(31), 30, speedKmh: 20), 30);
    // A car that sends no speed.
    expect(h.update(up(60), 80, speedKmh: 0), 80);
  });

  test('0 is no direction: the places tell it', () {
    for (final unknown in [0.0, -1.0, null]) {
      final h = BusHeading();
      expect(h.update(bus, unknown), isNull);
      expect(h.update(up(5), 90), 90, reason: 'the first one known counts at once');
      expect(h.update(up(25), unknown), 90, reason: 'at a red light, $unknown');
      expect(h.update(up(25), unknown, speedKmh: 0), 90);
      // Really north, and back.
      expect(h.update(up(60), unknown), closeTo(0, 0.01));
      expect(h.update(up(20), unknown), closeTo(180, 0.01));
    }
  });

  test('a phone that keeps saying north while the bus goes elsewhere: the places tell it', () {
    final h = BusHeading();
    GeoPoint? at;
    double? go(double north, double east, double said) {
      final from = at ?? bus;
      at = GeoPoint(from.lat + north / 111320, from.lon + east / (111320 * math.cos(from.lat * math.pi / 180)));
      return h.update(at, said, speedKmh: 34);
    }

    double? last;
    for (var i = 0; i < 12; i++) {
      last = go(-9, 0, 356);
    }
    expect(last, closeTo(180, 1));
    for (var i = 0; i < 12; i++) {
      last = go(0, -9, 356);
    }
    expect(last, closeTo(270, 1));
    // It works again: at once from the next piece of way.
    for (var i = 0; i < 6; i++) {
      last = go(0, -9, 268);
    }
    expect(last, 268);
  });

  test('a phone that says the right direction is followed at once, also round a corner', () {
    final h = BusHeading();
    var at = bus;
    for (var i = 0; i < 8; i++) {
      at = GeoPoint(at.lat - 9 / 111320, at.lon);
      expect(h.update(at, 180, speedKmh: 34), 180);
    }
    for (var i = 0; i < 8; i++) {
      at = GeoPoint(at.lat, at.lon - 9 / (111320 * math.cos(at.lat * math.pi / 180)));
      expect(h.update(at, 270, speedKmh: 34), 270, reason: 'step $i');
    }
  });

  test('a right direction is never doubted: loops, U-turns, jumps, places far apart', () {
    double apart(double a, double b) => ((a - b + 540) % 360 - 180).abs();
    GeoPoint go(GeoPoint from, double degrees, double metres) {
      final r = degrees * math.pi / 180;
      return GeoPoint(
        from.lat + metres * math.cos(r) / 111320,
        from.lon + metres * math.sin(r) / (111320 * math.cos(from.lat * math.pi / 180)),
      );
    }

    // Straight, round by [turn] degrees, straight again; one place a second.
    for (final turn in [180.0, 270.0]) {
      for (final radius in [10.0, 13.0, 16.0, 25.0]) {
        for (var start = 0.0; start < 25; start += 3) {
          final h = BusHeading();
          var at = bus, dir = 40.0, gone = -60.0 - start;
          final length = radius * turn * math.pi / 180;
          while (gone < length + 60) {
            at = go(at, dir, 4);
            gone += 4;
            if (gone > 0 && gone <= length) dir = (dir + 4 / radius * 180 / math.pi) % 360;
            if (dir == 0) dir = 0.1;
            expect(apart(h.update(at, dir, speedKmh: 14.4)!, dir), lessThan(1), reason: '$turn round $radius m, $gone');
          }
        }
      }
    }

    // An older place behind the bus, then one place far to the side.
    final h = BusHeading();
    var at = bus;
    for (var i = 0; i < 10; i++) {
      at = go(at, 10, 9);
      h.update(at, 10, speedKmh: 34);
    }
    expect(h.update(go(at, 190, 40), 10, speedKmh: 34), 10);
    at = go(at, 10, 9);
    expect(h.update(at, 10, speedKmh: 34), 10);
    expect(h.update(go(at, 100, 30), 10, speedKmh: 34), 10);
    for (var i = 0; i < 4; i++) {
      at = go(at, 10, 9);
      expect(h.update(at, 10, speedKmh: 34), 10);
    }

    // A place every 10 s, with corners.
    final slow = BusHeading();
    var dir = 20.0;
    for (var i = 0; i < 20; i++) {
      if (i % 3 == 2) dir = (dir + 90) % 360;
      at = go(at, dir, i < 4 ? 30 : 83);
      expect(slow.update(at, dir), dir, reason: 'place $i');
    }
  });

  test('between two positions the bus moves evenly and turns the shorter way', () {
    final to = (at: GeoPoint(bus.lat + 0.0001, bus.lon - 0.0002), heading: 10.0 as double?);
    final half = poseBetween((at: bus, heading: 350), to, 0.5);
    expect(half.at.lat, closeTo(bus.lat + 0.00005, 1e-9));
    expect(half.at.lon, closeTo(bus.lon - 0.0001, 1e-9));
    expect(half.heading, closeTo(0, 1e-6));
    expect(poseBetween((at: bus, heading: 350), to, 1).heading, closeTo(10, 1e-6));
    expect(poseBetween(to, (at: bus, heading: 350), 1).heading, closeTo(350, 1e-6));
    expect(poseBetween((at: bus, heading: null), to, 0.1).heading, 10);
    expect(glides(bus, up(20)), isTrue);
    expect(glides(bus, up(300)), isFalse);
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
      // The car's screen has a choice of its own.
      final inCar = MapViewChoice.inCar();
      await inCar.load();
      expect(inCar.value, MapViewMode.headingUp);
      await inCar.showNext();
      await inCar.showNext();
      final phone = MapViewChoice();
      await phone.load();
      expect(phone.value, MapViewMode.northUp);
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

  test('a direction is old while the bus stands, and once it went on without a new one (vehicle-app#289)', () {
    final h = BusHeading();
    expect(h.isOld(bus), isFalse, reason: 'nothing known yet');
    h.update(bus, 90, speedKmh: 20);
    expect(h.isOld(bus), isFalse);
    h.update(bus, 90, speedKmh: 0);
    expect(h.isOld(bus), isTrue, reason: 'it stands');
    h.update(up(30), 90, speedKmh: 20);
    expect(h.isOld(up(30)), isFalse, reason: 'it drives');
    // Without a speed or a direction: by the way since.
    expect(h.update(up(38), null), 90);
    expect(h.isOld(up(38)), isFalse, reason: 'GPS wanders');
    expect(h.update(up(42), null), 90);
    expect(h.isOld(up(42)), isTrue);
    h.update(up(56), null);
    expect(h.isOld(up(56)), isFalse, reason: 'worked out anew');
  });
}
