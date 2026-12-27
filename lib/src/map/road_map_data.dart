import '../road/road_trip.dart';
import 'geo_point.dart';
import 'map_view_mode.dart';

/// How a stop shows on the map.
enum MapStopKind {
  /// The bus has been there.
  passed,

  /// The stop the driving view is about.
  next,

  /// Still to come.
  ahead,
}

class MapStop {
  const MapStop({required this.sequence, required this.point, required this.kind});

  final int sequence;
  final GeoPoint point;
  final MapStopKind kind;
}

/// What the map view draws (vehicle-app#127). Plain data, so that the
/// phone's map and the car screen's map (vehicle-app#137) draw the same.
class RoadMapData {
  const RoadMapData({required this.line, required this.stops, this.lineFromStops = false, this.bus, this.heading, this.offline = false, this.mode});

  /// The route line; at least two points, or empty.
  final List<GeoPoint> line;

  /// The engine has no line for the trip: straight lines between the stops,
  /// as far as their order is clear.
  final bool lineFromStops;

  /// The stops with a place, in order.
  final List<MapStop> stops;

  /// Where the bus is; null when the engine does not show it (not running,
  /// no fresh position, off the route).
  final GeoPoint? bus;

  /// Degrees from north, clockwise; null when unknown.
  final double? heading;

  /// The last call to the engine failed: probably no signal, so no map
  /// background either.
  final bool offline;

  /// How the map follows the bus; null: flat, north up, without the arrow
  /// (phones).
  final MapViewMode? mode;

  /// What the map frames while there is no bus: the engine's line, else all
  /// the stops (also those the joined line leaves out).
  List<GeoPoint> get framed => line.isNotEmpty && !lineFromStops ? line : [for (final s in stops) s.point];

  /// Something to draw.
  bool get drawable => line.length >= 2 || stops.isNotEmpty || bus != null;

  /// From the screen's view and the line the engine has for the trip
  /// (null: not loaded yet or none; the stops then stand in).
  static RoadMapData of(RoadView view, List<GeoPoint>? line, {bool offline = false, MapViewMode? mode}) {
    final trip = view.trip;
    final next = view.ringStop?.sequence;
    final nextIndex = view.ring == RingMode.anyOrder
        ? trip.openFrom ?? -1
        : next == null
        ? -1
        : trip.stops.indexWhere((s) => s.sequence == next);
    final stops = [
      for (final (i, s) in trip.stops.indexed)
        if (s.location != null)
          MapStop(
            sequence: s.sequence,
            point: s.location!,
            kind: s.sequence == next
                ? MapStopKind.next
                // Behind the bus but never reached (skipped): passed, as in
                // the stop list.
                : s.reached || (nextIndex >= 0 && i < nextIndex)
                ? MapStopKind.passed
                : MapStopKind.ahead,
          ),
    ];
    final own = line != null && line.length >= 2;
    // Joined only as far as the order is clear (vehicle-app#201): a line
    // through the stops after it would show one.
    final joined = [for (final s in trip.settledStops) ?s.location];
    return RoadMapData(
      line: own ? line : (joined.length >= 2 ? joined : const []),
      lineFromStops: !own,
      stops: stops,
      bus: trip.bus,
      heading: trip.heading,
      offline: offline,
      mode: mode,
    );
  }
}

/// The GeoJSON of the map's three sources, the same for the phone's map and
/// the car screen's map (vehicle-app#153).
Map<String, Object?> _collection(List<Map<String, Object?>> features) => {'type': 'FeatureCollection', 'features': features};

List<double> _lonLat(GeoPoint p) => [p.lon, p.lat];

/// The line; `straight` when it joins the stops (drawn dashed).
Map<String, Object?> roadLineGeoJson(RoadMapData d) => _collection([
  if (d.line.length >= 2)
    {
      'type': 'Feature',
      'properties': {'straight': d.lineFromStops},
      'geometry': {'type': 'LineString', 'coordinates': [for (final p in d.line) _lonLat(p)]},
    },
]);

/// The stops, with their `kind` (passed, next, ahead).
Map<String, Object?> roadStopsGeoJson(RoadMapData d) => _collection([
  for (final s in d.stops)
    {
      'type': 'Feature',
      'properties': {'kind': s.kind.name},
      'geometry': {'type': 'Point', 'coordinates': _lonLat(s.point)},
    },
]);

/// The bus, if shown.
Map<String, Object?> roadBusGeoJson(GeoPoint? bus) => _collection([
  if (bus != null)
    {
      'type': 'Feature',
      'properties': const <String, Object?>{},
      'geometry': {'type': 'Point', 'coordinates': _lonLat(bus)},
    },
]);
