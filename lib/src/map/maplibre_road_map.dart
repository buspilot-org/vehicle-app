import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show debugPrint, listEquals;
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

  /// What was drawn last: the map is told only about changes (the screen
  /// rebuilds every few seconds for its clock).
  List<GeoPoint>? _drawnLine;
  bool? _drawnStraight;
  String? _drawnStops;
  GeoPoint? _drawnBus;
  bool _busDrawn = false;
  GeoPoint? _cameraAt;
  bool _framed = false;

  void _forget() {
    _drawnLine = null;
    _drawnStraight = null;
    _drawnStops = null;
    _drawnBus = null;
    _busDrawn = false;
    _cameraAt = null;
    _framed = false;
  }

  @override
  void didUpdateWidget(MapLibreRoadMap old) {
    super.didUpdateWidget(old);
    unawaited(_draw());
  }

  static String _hex(Color c) => '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';

  static Map<String, Object?> _collection(List<Map<String, Object?>> features) => {'type': 'FeatureCollection', 'features': features};

  static List<double> _lonLat(GeoPoint p) => [p.lon, p.lat];

  /// White edges in both themes: they show on the light and the dark map.
  static const _edge = '#ffffff';

  /// Each layer on its own: one that fails is logged, the others still draw.
  Future<bool> _addLayers(MapLibreMapController c) async {
    final bp = context.brand;
    final empty = _collection(const []);
    var ok = true;
    Future<void> step(String what, Future<void> Function() add) async {
      try {
        await add();
      } on Object catch (e) {
        ok = false;
        debugPrint('road map: $what failed: $e');
      }
    }

    for (final id in [_srcLine, _srcStops, _srcBus]) {
      await step('source $id', () => c.addGeoJsonSource(id, empty));
    }
    await step(
      'line casing',
      () => c.addLineLayer(_srcLine, 'bp-line-casing', const LineLayerProperties(lineColor: _edge, lineWidth: 10, lineJoin: 'round', lineCap: 'round')),
    );
    // The engine's line solid; straight lines between the stops (no line
    // from the engine) dashed. Two layers with a constant dash each: a dash
    // from a feature property is not drawn on Android and iOS.
    final line = LineLayerProperties(lineColor: _hex(bp.primary), lineWidth: 6, lineJoin: 'round', lineCap: 'round');
    await step('line', () => c.addLineLayer(_srcLine, 'bp-line', line, filter: ['!=', ['get', 'straight'], true]));
    await step(
      'straight line',
      () => c.addLineLayer(
        _srcLine,
        'bp-line-straight',
        LineLayerProperties(lineColor: _hex(bp.primary), lineWidth: 6, lineJoin: 'round', lineDasharray: const [1.5, 1.5]),
        filter: ['==', ['get', 'straight'], true],
      ),
    );
    // Passed stops small and muted; the next one large in the accent.
    await step(
      'stops',
      () => c.addCircleLayer(
        _srcStops,
        'bp-stops',
        CircleLayerProperties(
          circleRadius: ['match', ['get', 'kind'], 'next', 11, 'passed', 5, 7],
          circleColor: ['match', ['get', 'kind'], 'next', _hex(bp.accent), 'passed', _hex(bp.unknown), _edge],
          circleStrokeColor: ['match', ['get', 'kind'], 'passed', _edge, _hex(bp.primary)],
          circleStrokeWidth: 3,
        ),
      ),
    );
    await step(
      'bus',
      () => c.addCircleLayer(_srcBus, 'bp-bus', CircleLayerProperties(circleRadius: 12, circleColor: _hex(bp.primary), circleStrokeColor: _edge, circleStrokeWidth: 4)),
    );
    return ok;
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
    } on Object catch (e) {
      // The map went away meanwhile (page swiped off), or the style is
      // changing: the next change or style load draws again.
      debugPrint('road map: drawing failed: $e');
      _forget();
    } finally {
      _drawing = false;
    }
  }

  Future<void> _drawNow(MapLibreMapController c) async {
    final d = widget.data;
    if (!(identical(_drawnLine, d.line) || listEquals(_drawnLine, d.line)) || _drawnStraight != d.lineFromStops) {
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
      // Only once it is drawn: a failed update is tried again.
      _drawnLine = d.line;
      _drawnStraight = d.lineFromStops;
    }
    final stopsKey = [for (final s in d.stops) '${s.sequence}:${s.kind.name}:${s.point.lat},${s.point.lon}'].join(' ');
    if (stopsKey != _drawnStops) {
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
      _drawnStops = stopsKey;
    }
    final bus = d.bus;
    if (!_busDrawn || bus != _drawnBus) {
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
      _drawnBus = bus;
      _busDrawn = true;
    }
    await _moveCamera(c, d);
  }

  /// The bus in the middle; without one, the whole line (or the next stop).
  Future<void> _moveCamera(MapLibreMapController c, RoadMapData d) async {
    final bus = d.bus;
    if (bus != null) {
      if (bus == _cameraAt) return;
      final first = _cameraAt == null;
      _cameraAt = bus;
      _framed = false;
      final update = CameraUpdate.newLatLngZoom(LatLng(bus.lat, bus.lon), MapLibreRoadMap.followZoom);
      await (first ? c.moveCamera(update) : c.animateCamera(update, duration: const Duration(milliseconds: 800)));
      return;
    }
    // Without a bus: the whole line, once (again when the bus goes away).
    if (_framed && _cameraAt == null) return;
    _cameraAt = null;
    final points = d.line.isNotEmpty ? d.line : [for (final s in d.stops) s.point];
    if (points.isEmpty) return;
    _framed = true;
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
        _forget();
        _ready = false;
        // Draw what could be added; a missing layer was logged.
        await _addLayers(c);
        if (!mounted) return;
        _ready = true;
        await _draw();
      },
    );
  }
}
