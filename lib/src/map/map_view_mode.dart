import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'geo_point.dart';

/// How the map follows the bus on large screens (vehicle-app#247): the four
/// views of maplibre-ivi's cockpit. Phones keep the plain map (no mode).
enum MapViewMode {
  /// Flat, turning with the bus; more of the road ahead shows.
  headingUp(zoom: 16, pitch: 0, ahead: 0.21),

  /// Flat, north at the top; an arrow on the bus shows its direction.
  northUp(zoom: 16, pitch: 0, ahead: 0, turns: false),

  /// Tilted, from higher up: more of the area around.
  overview(zoom: 15.5, pitch: 45, ahead: 0.2),

  /// Low behind the bus, looking far ahead.
  close(zoom: 17.5, pitch: 60, ahead: 0.25);

  const MapViewMode({required this.zoom, required this.pitch, required this.ahead, this.turns = true});

  final double zoom;

  /// Degrees from looking straight down; the maps allow up to 60.
  final double pitch;

  /// How far below the middle the bus sits, as a part of the map's height.
  final double ahead;

  /// The map turns with the bus.
  final bool turns;

  MapViewMode get next => values[(index + 1) % values.length];
}

/// The driver's choice of [MapViewMode], kept on this device only.
class MapViewChoice extends ValueNotifier<MapViewMode> {
  MapViewChoice() : super(MapViewMode.headingUp);

  static const _key = 'ui.map-view';
  bool _chosen = false;
  bool _disposed = false;

  /// Reads the stored choice; without one, or if it cannot be read, the
  /// default stays.
  Future<void> load() async {
    try {
      final stored = await SharedPreferencesAsync().getString(_key).timeout(const Duration(seconds: 2));
      final mode = MapViewMode.values.where((m) => m.name == stored).firstOrNull;
      if (mode != null && !_chosen && !_disposed) value = mode;
    } catch (e) {
      debugPrint('Map view not read: $e');
    }
  }

  /// Goes to the next view at once; if it cannot be stored, it still holds
  /// while the map is shown.
  Future<void> showNext() async {
    _chosen = true;
    value = value.next;
    try {
      await SharedPreferencesAsync().setString(_key, value.name);
    } catch (e) {
      debugPrint('Map view not stored: $e');
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// The direction the bus last drove in. A bus that stands keeps it: GPS
/// directions wander then, and the map would turn on the spot.
class BusHeading {
  GeoPoint? _at;
  double? _degrees;

  /// Metres the bus must have moved for a new direction to count.
  static const moved = 5.0;

  /// The direction to show, now that the bus is at [bus], going [heading]
  /// (degrees from north; null: unknown).
  double? update(GeoPoint? bus, double? heading) {
    if (bus == null || heading == null) return _degrees;
    final at = _at;
    if (at == null || _metres(at, bus) >= moved) {
      _at = bus;
      _degrees = heading % 360;
    }
    return _degrees;
  }
}

const _metresPerDegree = 111320.0;

double _metres(GeoPoint a, GeoPoint b) {
  final x = (b.lon - a.lon) * _metresPerDegree * math.cos(a.lat * math.pi / 180);
  final y = (b.lat - a.lat) * _metresPerDegree;
  return math.sqrt(x * x + y * y);
}

GeoPoint _offset(GeoPoint p, double metres, double degrees) {
  final a = degrees * math.pi / 180;
  return GeoPoint(
    p.lat + metres * math.cos(a) / _metresPerDegree,
    p.lon + metres * math.sin(a) / (_metresPerDegree * math.cos(p.lat * math.pi / 180)),
  );
}

/// Metres on the ground per logical pixel (512 px tiles, as in MapLibre).
double _metresPerPixel(double lat, double zoom) => 40075016.686 * math.cos(lat * math.pi / 180) / (512 * math.pow(2, zoom));

typedef FollowCamera = ({GeoPoint target, double zoom, double bearing, double pitch});

/// The camera that follows [bus] in [mode] on a map [height] logical pixels
/// high. While [heading] is unknown, north is at the top.
FollowCamera followCamera(GeoPoint bus, double? heading, MapViewMode mode, double height) {
  final bearing = mode.turns ? heading ?? 0.0 : 0.0;
  if (mode.ahead == 0 || height <= 0) return (target: bus, zoom: mode.zoom, bearing: bearing, pitch: mode.pitch);
  // The camera looks at a point ahead, so that the bus appears lower. The
  // eye is 1.5 map heights away from it (MapLibre's field of view, 36.87°):
  // with the map tilted, the ground towards the eye shows larger.
  final tilt = mode.pitch * math.pi / 180;
  final pixels = mode.ahead * 1.5 * height / (1.5 * math.cos(tilt) + mode.ahead * math.sin(tilt));
  final ahead = pixels * _metresPerPixel(bus.lat, mode.zoom);
  return (target: _offset(bus, ahead, bearing), zoom: mode.zoom, bearing: bearing, pitch: mode.pitch);
}

/// The arrow on the bus: which way it goes, about 13 pixels long at the
/// zoom of [mode]. Empty without a mode (phones), a bus or a direction.
Map<String, Object?> busArrowGeoJson(GeoPoint? bus, double? heading, MapViewMode? mode) {
  final features = <Map<String, Object?>>[];
  if (bus != null && heading != null && mode != null) {
    final px = _metresPerPixel(bus.lat, mode.zoom);
    List<double> corner(double pixels, double turn) {
      final p = _offset(bus, pixels * px, heading + turn);
      return [p.lon, p.lat];
    }

    final tip = corner(8, 0);
    features.add({
      'type': 'Feature',
      'properties': const <String, Object?>{},
      'geometry': {
        'type': 'Polygon',
        'coordinates': [
          [tip, corner(7.5, 140), corner(2.5, 180), corner(7.5, 220), tip],
        ],
      },
    });
  }
  return {'type': 'FeatureCollection', 'features': features};
}
