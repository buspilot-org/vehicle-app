import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:maplibre_ivi_vehicle/maplibre_ivi_vehicle.dart';

import '../map/geo_point.dart';
import '../road/road_controller.dart';
import '../road/road_trip.dart';
import '../shift/shift_models.dart';
import 'car_positions.dart';

/// Where a car screen hands the trip to the driver's screen: the KUKSA
/// signals of dkastl/maplibre-ivi (vehicle-app#152).
abstract class CarRouteSink {
  /// GeoJSON text, or an empty string for no route.
  Future<void> route(String geojson);

  /// Tells the driver's screen to show a bus with its stops.
  Future<void> shuttle();

  Future<void> close();
}

/// [CarRouteSink] over the KUKSA Databroker
/// (`Vehicle.Cabin.Infotainment.Navigation.Route.GeoJSON`,
/// `Vehicle.Cabin.Infotainment.Demo.Mode`).
class KuksaCarRouteSink implements CarRouteSink {
  KuksaCarRouteSink([String? address]) : _publisher = KuksaPublisher(address ?? kuksaAddress());

  final KuksaPublisher _publisher;

  @override
  Future<void> route(String geojson) => _publisher.publishRoute(geojson);

  @override
  Future<void> shuttle() => _publisher.publishDemoMode(DemoMode.shuttle);

  @override
  Future<void> close() => _publisher.close();
}

/// Hands the trip of the shift's bus to the driver's screen while it runs
/// or is due (vehicle-app#152): its route line and its stops, and clears
/// it when the trip ends, goes away or the shift ends ([dispose]).
///
/// Writes only when something changed (another trip, or its line
/// arriving), and again every [refreshEvery], so that a broker that
/// restarted gets the route back. One write at a time, the latest state
/// last; a write that fails is tried again with the controller's next
/// update.
class CarRouteHandover {
  CarRouteHandover(
    this.road, {
    CarRouteSink Function()? sink,
    DateTime Function()? clock,
    this.refreshEvery = const Duration(minutes: 5),
    this.writeTimeout = const Duration(seconds: 5),
  }) : _sink = (sink ?? KuksaCarRouteSink.new)(),
       _now = clock ?? DateTime.now {
    road.addListener(_update);
    _update();
  }

  final RoadController road;
  final CarRouteSink _sink;
  final DateTime Function() _now;

  /// How often an unchanged route is written again.
  final Duration refreshEvery;

  /// A write that takes longer counts as failed (a broker that does not
  /// answer).
  final Duration writeTimeout;

  /// The text the driver's screen should have; null: leave it alone.
  String? _want;

  /// The text it has, as far as known; null: unknown.
  String? _written;
  DateTime? _writtenAt;

  /// A route of this handover may be on the driver's screen (also when its
  /// write failed or is still on its way).
  bool _mayShow = false;
  bool _shuttleSet = false;
  Future<void>? _writing;
  bool _disposed = false;

  void _update() {
    if (_disposed) return;
    final trip = road.trip;
    if (trip == null) {
      // Nothing of ours shown: leave the driver's screen as it is.
      _want = _mayShow ? '' : null;
    } else {
      // The line also when no map is on screen (a car screen without one).
      road.wantLine();
      final line = road.tripLine;
      // Wait for the line once; without it (no connection, or the engine
      // has none or cannot give it) the stops stand in.
      if (line == null && !road.offline && road.lineFailedFor != trip.id) return;
      final text = routeGeoJson(trip, line ?? const []);
      // No route while the order of the stops is open: one of ours goes off
      // the screen, anything else on it stays.
      _want = text.isEmpty && trip.openFrom != null && !_mayShow ? null : text;
    }
    final at = _writtenAt;
    if (_want == _written && at != null && _now().difference(at) >= refreshEvery) {
      // Again now and then: the broker may have restarted and lost it.
      _written = null;
      _shuttleSet = false;
    }
    _kick();
  }

  void _kick() {
    if (_disposed || _writing != null || _want == null || _want == _written) return;
    _writing = _write().then((ok) {
      _writing = null;
      // Changed just as the write ended: write the latest. After a failure,
      // the controller's next update tries again.
      if (ok) _kick();
    });
  }

  /// Writes until the driver's screen has [_want]; false after a failure.
  Future<bool> _write() async {
    while (!_disposed) {
      final text = _want;
      if (text == null || text == _written) return true;
      try {
        if (text.isNotEmpty) {
          _mayShow = true;
          if (!_shuttleSet) {
            await _sink.shuttle().timeout(writeTimeout);
            _shuttleSet = true;
          }
        }
        await _sink.route(text).timeout(writeTimeout);
        _written = text;
        _writtenAt = _now();
        if (text.isEmpty) _mayShow = false;
      } on Object catch (e) {
        // Unknown now; the next update tries again.
        _written = null;
        _shuttleSet = false;
        debugPrint('car route: $e');
        return false;
      }
    }
    return true;
  }

  /// The shift ended or the app closes: the route goes off the driver's
  /// screen (after a write still on its way).
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    road.removeListener(_update);
    await _writing;
    try {
      if (_mayShow) await _sink.route('').timeout(writeTimeout);
    } on Object catch (e) {
      debugPrint('car route: $e');
    }
    await _sink.close().catchError((Object _) {});
  }
}

/// How far a stop may be from the line: the driver's screen allows 40 m,
/// measured a little differently.
const double stopsWithinMetres = 38;

/// The trip as the driver's screen reads it: a FeatureCollection with the
/// route line (the stops joined when the engine has none) and the stops in
/// order as Points with `kind: "stop"`, `name` (ja) and `name_en`.
///
/// Stops whose order is still open (vehicle-app#201) are left out until it is
/// clear which one comes next: the driver's screen reads them as a sequence.
///
/// Stops without a place, or more than [stopsWithinMetres] from the line
/// (the driver's screen refuses those), are left out and logged. Without a
/// line of two points: an empty text (no route).
String routeGeoJson(RoadTrip trip, List<GeoPoint> line) {
  final stops = [
    for (final s in trip.settledStops)
      if (s.location != null) s,
  ];
  final points = line.length >= 2 ? line : [for (final s in stops) s.location!];
  if (points.length < 2) return '';
  final features = <Map<String, Object?>>[
    {
      'type': 'Feature',
      'properties': {'kind': 'route'},
      'geometry': {
        'type': 'LineString',
        'coordinates': [
          for (final p in points) [p.lon, p.lat],
        ],
      },
    },
  ];
  for (final s in stops) {
    final at = s.location!;
    final ja = i18nText(s.name, 'ja');
    final en = i18nText(s.name, 'en');
    final off = distanceToLine(at, points);
    if (off > stopsWithinMetres) {
      debugPrint('car route: stop "$ja" left out, ${off.round()} m from the line');
      continue;
    }
    features.add({
      'type': 'Feature',
      'properties': {'kind': 'stop', 'name': ja, if (en.isNotEmpty && en != ja) 'name_en': en},
      'geometry': {
        'type': 'Point',
        'coordinates': [at.lon, at.lat],
      },
    });
  }
  return jsonEncode({'type': 'FeatureCollection', 'features': features});
}

/// Metres from [p] to the nearest point of [line] (a flat projection,
/// fine over a few kilometres); infinite for no line.
@visibleForTesting
double distanceToLine(GeoPoint p, List<GeoPoint> line) {
  if (line.isEmpty) return double.infinity;
  const m = 111320.0;
  final kx = m * math.cos(p.lat * math.pi / 180);
  (double, double) xy(GeoPoint q) => ((q.lon - p.lon) * kx, (q.lat - p.lat) * m);
  var best = double.infinity;
  var (ax, ay) = xy(line.first);
  if (line.length == 1) return math.sqrt(ax * ax + ay * ay);
  for (final q in line.skip(1)) {
    final (bx, by) = xy(q);
    final dx = bx - ax, dy = by - ay;
    final len2 = dx * dx + dy * dy;
    final t = len2 == 0 ? 0.0 : ((-ax * dx - ay * dy) / len2).clamp(0.0, 1.0);
    final cx = ax + t * dx, cy = ay + t * dy;
    best = math.min(best, math.sqrt(cx * cx + cy * cy));
    (ax, ay) = (bx, by);
  }
  return best;
}
