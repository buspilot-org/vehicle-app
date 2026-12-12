import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

import '../ui/theme.dart';
import 'geo_point.dart';
import 'map_style.dart';
import 'road_map_data.dart';

/// [RoadMapBuilder] with MapLibre (Android, iOS).
Widget maplibreRoadMap(BuildContext context, RoadMapData data) => MapLibreRoadMap(data: data);

/// The route line, the stops and the bus; the camera follows the bus.
/// No gestures: nothing to pan or zoom while driving.
class MapLibreRoadMap extends StatefulWidget {
  const MapLibreRoadMap({super.key, required this.data});

  final RoadMapData data;

  /// Close enough to read the streets around the bus.
  static const followZoom = 16.0;

  @override
  State<MapLibreRoadMap> createState() => _MapLibreRoadMapState();
}

const _srcLine = 'bp-line';
const _srcStops = 'bp-stops';
const _srcBus = 'bp-bus';

class _MapLibreRoadMapState extends State<MapLibreRoadMap> {
  MapLibreMapController? _c;
  bool _ready = false;
  bool _drawing = false;
  bool _again = false;

  /// The line drawn last (the source changes only with another trip).
  List<GeoPoint>? _drawnLine;
  GeoPoint? _cameraAt;

  @override
  void didUpdateWidget(MapLibreRoadMap old) {
    super.didUpdateWidget(old);
    unawaited(_draw());
  }

  static String _hex(Color c) => '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';

  static Map<String, Object?> _collection(List<Map<String, Object?>> features) => {'type': 'FeatureCollection', 'features': features};

  static List<double> _lonLat(GeoPoint p) => [p.lon, p.lat];

  Future<void> _addLayers(MapLibreMapController c) async {
    final bp = context.brand;
    final empty = _collection(const []);
    for (final id in [_srcLine, _srcStops, _srcBus]) {
      await c.addGeoJsonSource(id, empty);
    }
    await c.addLineLayer(
      _srcLine,
      'bp-line-casing',
      LineLayerProperties(lineColor: _hex(bp.surface), lineWidth: 10, lineJoin: 'round', lineCap: 'round'),
    );
    await c.addLineLayer(
      _srcLine,
      'bp-line',
      LineLayerProperties(
        lineColor: _hex(bp.primary),
        lineWidth: 6,
        lineJoin: 'round',
        lineCap: 'round',
        // Straight lines between the stops (no line from the engine): dashed.
        lineDasharray: ['case', ['get', 'straight'], ['literal', [1.5, 1.5]], ['literal', [1, 0]]],
      ),
    );
    // Passed stops small and muted; the next one large in the accent.
    await c.addCircleLayer(
      _srcStops,
      'bp-stops',
      CircleLayerProperties(
        circleRadius: ['match', ['get', 'kind'], 'next', 11, 'passed', 5, 7],
        circleColor: ['match', ['get', 'kind'], 'next', _hex(bp.accent), 'passed', _hex(bp.unknown), _hex(bp.surface)],
        circleStrokeColor: ['match', ['get', 'kind'], 'passed', _hex(bp.unknown), _hex(bp.primary)],
        circleStrokeWidth: 3,
      ),
    );
    await c.addCircleLayer(
      _srcBus,
      'bp-bus',
      CircleLayerProperties(circleRadius: 12, circleColor: _hex(bp.primary), circleStrokeColor: _hex(bp.onPrimary), circleStrokeWidth: 4),
    );
  }

  /// One drawing at a time; a change meanwhile draws once more after it.
  Future<void> _draw() async {
    final c = _c;
    if (c == null || !_ready || !mounted) return;
    if (_drawing) {
      _again = true;
      return;
    }
    _drawing = true;
    try {
      do {
        _again = false;
        await _drawNow(c);
      } while (_again && mounted);
    } on Object {
      // The map went away meanwhile (page swiped off): nothing to draw on.
    } finally {
      _drawing = false;
    }
  }

  Future<void> _drawNow(MapLibreMapController c) async {
    final d = widget.data;
    if (!identical(_drawnLine, d.line)) {
      _drawnLine = d.line;
      await c.setGeoJsonSource(
        _srcLine,
        _collection([
          if (d.line.length >= 2)
            {
              'type': 'Feature',
              'properties': {'straight': d.lineFromStops},
              'geometry': {'type': 'LineString', 'coordinates': [for (final p in d.line) _lonLat(p)]},
            },
        ]),
      );
    }
    await c.setGeoJsonSource(
      _srcStops,
      _collection([
        for (final s in d.stops)
          {
            'type': 'Feature',
            'properties': {'kind': s.kind.name},
            'geometry': {'type': 'Point', 'coordinates': _lonLat(s.point)},
          },
      ]),
    );
    final bus = d.bus;
    await c.setGeoJsonSource(
      _srcBus,
      _collection([
        if (bus != null)
          {
            'type': 'Feature',
            'properties': const <String, Object?>{},
            'geometry': {'type': 'Point', 'coordinates': _lonLat(bus)},
          },
      ]),
    );
    await _moveCamera(c, d);
  }

  /// The bus in the middle; without one, the whole line (or the next stop).
  Future<void> _moveCamera(MapLibreMapController c, RoadMapData d) async {
    final bus = d.bus;
    if (bus != null) {
      if (bus == _cameraAt) return;
      final first = _cameraAt == null;
      _cameraAt = bus;
      final update = CameraUpdate.newLatLngZoom(LatLng(bus.lat, bus.lon), MapLibreRoadMap.followZoom);
      await (first ? c.moveCamera(update) : c.animateCamera(update, duration: const Duration(milliseconds: 800)));
      return;
    }
    _cameraAt = null;
    final points = d.line.isNotEmpty ? d.line : [for (final s in d.stops) s.point];
    if (points.isEmpty) return;
    if (points.length == 1) {
      await c.moveCamera(CameraUpdate.newLatLngZoom(LatLng(points.first.lat, points.first.lon), MapLibreRoadMap.followZoom));
      return;
    }
    var south = 90.0, west = 180.0, north = -90.0, east = -180.0;
    for (final p in points) {
      south = math.min(south, p.lat);
      north = math.max(north, p.lat);
      west = math.min(west, p.lon);
      east = math.max(east, p.lon);
    }
    await c.moveCamera(
      CameraUpdate.newLatLngBounds(LatLngBounds(southwest: LatLng(south, west), northeast: LatLng(north, east)), left: 40, right: 40, top: 40, bottom: 40),
    );
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.data;
    final start = d.bus ?? (d.line.isNotEmpty ? d.line.first : (d.stops.isNotEmpty ? d.stops.first.point : const GeoPoint(35.68, 139.76)));
    return MapLibreMap(
      styleString: mapStyleFor(Localizations.localeOf(context).languageCode, Theme.of(context).brightness),
      initialCameraPosition: CameraPosition(target: LatLng(start.lat, start.lon), zoom: MapLibreRoadMap.followZoom),
      myLocationEnabled: false,
      // Nothing to pan or zoom while driving; swipes go to the pages.
      scrollGesturesEnabled: false,
      zoomGesturesEnabled: false,
      rotateGesturesEnabled: false,
      tiltGesturesEnabled: false,
      doubleClickZoomEnabled: false,
      compassEnabled: false,
      attributionButtonPosition: AttributionButtonPosition.bottomRight,
      onMapCreated: (c) => _c = c,
      onStyleLoadedCallback: () async {
        final c = _c;
        if (c == null || !mounted) return;
        _drawnLine = null;
        _cameraAt = null;
        try {
          await _addLayers(c);
        } on Object {
          return;
        }
        _ready = true;
        await _draw();
      },
    );
  }
}
