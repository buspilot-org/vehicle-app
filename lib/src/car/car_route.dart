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
/// Writes only when something changed: once per trip, or again when its
/// line arrives. A write that fails (no broker) is tried again with the
/// controller's next update.
class CarRouteHandover {
  CarRouteHandover(this.road, {CarRouteSink Function()? sink}) : _sink = (sink ?? KuksaCarRouteSink.new)() {
    road.addListener(_update);
    _update();
  }

  final RoadController road;
  final CarRouteSink _sink;

  /// The text the driver's screen has; null: not known (nothing written
  /// yet, or the last write failed).
  String? _written;
  bool _shuttleSet = false;
  bool _writing = false;
  bool _disposed = false;

  void _update() {
    if (_disposed) return;
    final trip = road.trip;
    if (trip == null) {
      // Nothing written yet: leave the driver's screen as it is.
      if (_written != null) unawaited(_write(''));
      return;
    }
    // The line also when no map is on screen (a car screen without one).
    road.wantLine();
    final line = road.tripLine;
    // Wait for the line once; without a connection the stops stand in.
    if (line == null && !road.offline) return;
    unawaited(_write(routeGeoJson(trip, line ?? const [])));
  }

  Future<void> _write(String text) async {
    if (text == _written || _writing) return;
    _writing = true;
    var ok = false;
    try {
      if (text.isNotEmpty && !_shuttleSet) {
        await _sink.shuttle();
        _shuttleSet = true;
      }
      await _sink.route(text);
      _written = text;
      ok = true;
    } on Object catch (e) {
      _written = null;
      debugPrint('car route: $e');
    } finally {
      _writing = false;
    }
    // Something changed while writing: write the latest. After a failure,
    // the controller's next update tries again.
    if (ok && !_disposed) _update();
  }

  /// The shift ended or the app closes: the route goes off the driver's
  /// screen.
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    road.removeListener(_update);
    try {
      if (_written != null && _written!.isNotEmpty) await _sink.route('');
    } on Object catch (e) {
      debugPrint('car route: $e');
    }
    await _sink.close().catchError((Object _) {});
  }
}

/// How far a stop may be from the line on the driver's screen.
const double stopsWithinMetres = 40;

/// The trip as the driver's screen reads it: a FeatureCollection with the
/// route line (the stops joined when the engine has none) and the stops in
/// order as Points with `kind: "stop"`, `name` (ja) and `name_en`.
///
/// Stops without a place, or more than [stopsWithinMetres] from the line
/// (the driver's screen refuses those), are left out and logged.
String routeGeoJson(RoadTrip trip, List<GeoPoint> line) {
  final stops = [
    for (final s in trip.stops)
      if (s.location != null) s,
  ];
  final points = line.length >= 2 ? line : [for (final s in stops) s.location!];
  final features = <Map<String, Object?>>[
    if (points.length >= 2)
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
