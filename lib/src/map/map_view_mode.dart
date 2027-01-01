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
  MapViewChoice() : this._('ui.map-view');

  /// The car's screen (Android Auto) has a choice of its own.
  MapViewChoice.inCar() : this._('ui.car-map-view');

  MapViewChoice._(this._key) : super(MapViewMode.headingUp);

  final String _key;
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

  /// Where the last piece of way began, and the direction given there.
  GeoPoint? _from;
  double? _fromHeading;

  /// The directions given do not fit the way the bus takes.
  bool _wrong = false;

  /// Pieces of way in a row that they did not fit.
  int _odd = 0;

  /// At the last place, by its speed: also when it only crawls.
  bool _stands = false;

  /// Metres the bus must have moved for a new direction to count, when its
  /// speed is unknown.
  static const moved = 10.0;

  /// The same for the direction from one place to the next, when the bus
  /// gives none: further than positions wander.
  static const movedFar = 25.0;

  /// Below this speed a direction does not count, unless the bus moved
  /// [movedFar] since the last one.
  static const slowKmh = 5.0;

  /// A direction this far from the way the bus took does not fit (degrees).
  static const _misfit = 50.0;

  /// Given at both ends of a piece of way, these are the same direction: in
  /// a loop or a U-turn a right one changes (degrees).
  static const _same = 30.0;

  /// A longer piece of way can have bends in it and proves nothing (m).
  static const _pieceAtMost = 60.0;

  /// The direction to show, now that the bus is at [bus], going [heading]
  /// (degrees from north) at [speedKmh]. Null, 0 or less: unknown, as some
  /// phones and cars send 0 until they know it; a bus that really goes
  /// north is recognised by its places.
  ///
  /// Some phones keep sending one direction whichever way they go: when the
  /// same one fits neither end of three pieces of way in a row, the places tell
  /// the direction until it fits again.
  double? update(GeoPoint? bus, double? heading, {double? speedKmh}) {
    if (bus == null) return _degrees;
    _stands = speedKmh != null && speedKmh < slowKmh;
    if (_misfits(bus, heading, speedKmh)) heading = null;
    final at = _at;
    if (at == null) {
      _at = bus;
      if (heading != null && heading > 0) _degrees = heading % 360;
      return _degrees;
    }
    final far = metresBetween(at, bus);
    // Far all the same: a car that does not send its speed (0).
    if (speedKmh != null && speedKmh < slowKmh && far < movedFar) return _degrees;
    if (heading != null && heading > 0) {
      if (speedKmh == null && far < moved && _degrees != null) return _degrees;
      _degrees = heading % 360;
    } else {
      if (far < movedFar) return _degrees;
      _degrees = _bearing(at, bus);
    }
    _at = bus;
    return _degrees;
  }

  /// Whether the direction may be one from before: a standing bus has none of
  /// its own, or the bus, now at [bus], went on without a new one. It may have
  /// gone round a corner since. Ask after [update], for the same place.
  bool isOld(GeoPoint? bus) => _stands || (bus != null && _at != null && metresBetween(_at!, bus) >= moved);

  bool _misfits(GeoPoint bus, double? heading, double? speedKmh) {
    final from = _from;
    final way = from == null ? 0.0 : metresBetween(from, bus);
    if (from != null && way < movedFar) return _wrong;
    final began = _fromHeading;
    if (from != null && (speedKmh == null || speedKmh >= slowKmh)) {
      if (heading != null && heading > 0 && began != null && began > 0) {
        final went = _bearing(from, bus);
        if (_apart(went, heading) <= _misfit || _apart(went, began) <= _misfit) {
          _wrong = false;
          _odd = 0;
        } else if (way <= _pieceAtMost && _apart(began, heading) < _same) {
          if (++_odd > 2) _wrong = true; // two: one GPS jump, there and back
        } else {
          _odd = 0;
        }
      }
    }
    _from = bus;
    _fromHeading = heading;
    return _wrong;
  }

  static double _apart(double a, double b) => ((a - b + 540) % 360 - 180).abs();
}

const _metresPerDegree = 111320.0;

double metresBetween(GeoPoint a, GeoPoint b) {
  final x = (b.lon - a.lon) * _metresPerDegree * math.cos(a.lat * math.pi / 180);
  final y = (b.lat - a.lat) * _metresPerDegree;
  return math.sqrt(x * x + y * y);
}

double _bearing(GeoPoint a, GeoPoint b) =>
    math.atan2((b.lon - a.lon) * math.cos(a.lat * math.pi / 180), b.lat - a.lat) * 180 / math.pi % 360;

GeoPoint _offset(GeoPoint p, double metres, double degrees) {
  final a = degrees * math.pi / 180;
  return GeoPoint(
    p.lat + metres * math.cos(a) / _metresPerDegree,
    p.lon + metres * math.sin(a) / (_metresPerDegree * math.cos(p.lat * math.pi / 180)),
  );
}

/// Metres on the ground per logical pixel (512 px tiles, as in MapLibre).
double _metresPerPixel(double lat, double zoom) => 40075016.686 * math.cos(lat * math.pi / 180) / (512 * math.pow(2, zoom));

/// Where the bus is and its direction.
typedef BusPose = ({GeoPoint at, double? heading});

/// The bus on its way between two positions, [t] from 0 to 1; it turns the
/// shorter way.
BusPose poseBetween(BusPose a, BusPose b, double t) {
  final from = a.heading, to = b.heading;
  return (
    at: GeoPoint(a.at.lat + (b.at.lat - a.at.lat) * t, a.at.lon + (b.at.lon - a.at.lon) * t),
    heading: from == null || to == null ? to : (from + ((to - from + 540) % 360 - 180) * t) % 360,
  );
}

/// Whether the map lets the bus glide from [a] to [b]: a step while driving,
/// not a jump to another place.
bool glides(GeoPoint a, GeoPoint b) => metresBetween(a, b) < 100;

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
