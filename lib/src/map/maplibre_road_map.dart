import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show debugPrint, listEquals;
import 'package:material_ui/material_ui.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

import '../device/own_position.dart';
import '../ui/theme.dart';
import 'geo_point.dart';
import 'map_style.dart';
import 'map_theme.dart';
import 'map_view_mode.dart';
import 'road_map_data.dart';
import 'road_map_layer.dart' show RoadMapBuilder;
import 'style_fallback.dart';

/// [RoadMapBuilder] with MapLibre (Android, iOS); [own] is this device's own
/// place, for tablets.
RoadMapBuilder maplibreRoadMap(OwnPosition? own) =>
    (context, data) => MapLibreRoadMap(data: data, own: own);

/// Where the bus is on the map: a tablet's own place while it follows the
/// bus on its trip (vehicle-app#249), else where the engine last saw it. A
/// phone's map ([RoadMapData.mode] null) has the engine's only.
@visibleForTesting
({GeoPoint? bus, double? heading, double? speedKmh}) roadMapBus(RoadMapData d, OwnFix? own) =>
    own == null || !wantsOwnPosition(d)
    ? (bus: d.bus, heading: d.heading, speedKmh: null)
    : (bus: own.at, heading: own.heading, speedKmh: own.speedKmh);

/// Whether the map follows the bus in one of the large screens' views; also
/// without a connection, as on the car screen.
@visibleForTesting
bool wantsOwnPosition(RoadMapData d) => d.mode != null && (d.bus != null || d.offline);

/// The route line, the stops and the bus; the camera follows the bus.
/// No gestures: nothing to pan or zoom while driving.
class MapLibreRoadMap extends StatefulWidget {
  const MapLibreRoadMap({super.key, required this.data, this.own});

  final RoadMapData data;
  final OwnPosition? own;

  /// Close enough to read the streets around the bus.
  static const followZoom = 16.0;

  @override
  State<MapLibreRoadMap> createState() => _MapLibreRoadMapState();
}

const _srcLine = 'bp-line';
const _srcStops = 'bp-stops';
const _srcBus = 'bp-bus';
const _srcArrow = 'bp-bus-arrow';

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
  bool _busDrawn = false;
  final _heading = BusHeading();

  /// The bus as the map has it, what it was last asked to show, and the way
  /// from one to the other.
  BusPose? _shown;
  ({GeoPoint? bus, double? heading, MapViewMode? mode})? _wanted;
  Timer? _glide;

  /// How long the camera and the bus take to the next position.
  static const _step = Duration(seconds: 1);
  double _height = 0;

  /// What the camera follows: the bus, its direction, the view and the
  /// map's height; null: it does not follow.
  (GeoPoint, double?, MapViewMode?, double)? _cameraAt;
  bool _framed = false;

  void _forget() {
    _drawnLine = null;
    _drawnStraight = null;
    _drawnStops = null;
    _busDrawn = false;
    _glide?.cancel();
    _cameraAt = null;
    _framed = false;
  }

  /// The map's own style for the language and theme.
  String? _style;

  /// Without it (no signal), the line and stops on a plain background.
  late final _fallback = StyleFallback(() {
    if (mounted) setState(_newMap);
  });

  /// Nothing can be drawn until the next style is there.
  void _newMap() {
    _glide?.cancel();
    _c = null;
    _ready = false;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _fallback.connection(offline: widget.data.offline);
    final style = mapStyleFor(Localizations.localeOf(context).languageCode, Theme.of(context).brightness, MapThemeScope.of(context));
    if (style == _style) return;
    _style = style;
    if (!_fallback.plain) _ready = false;
    final wasPlain = _fallback.plain;
    _fallback.wanted();
    if (wasPlain != _fallback.plain) _newMap();
  }

  @override
  void initState() {
    super.initState();
    widget.own?.addListener(_drawSoon);
    _wantOwn();
  }

  void _drawSoon() => unawaited(_draw());

  /// Not while building: a place that goes away tells its listeners.
  void _wantOwn() {
    final own = widget.own;
    if (own == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) own.want(wantsOwnPosition(widget.data));
    });
  }

  @override
  void dispose() {
    _glide?.cancel();
    widget.own?.removeListener(_drawSoon);
    widget.own?.want(false);
    _fallback.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(MapLibreRoadMap old) {
    super.didUpdateWidget(old);
    if (old.own != widget.own) {
      old.own?.removeListener(_drawSoon);
      old.own?.want(false);
      widget.own?.addListener(_drawSoon);
    }
    _wantOwn();
    _fallback.connection(offline: widget.data.offline);
    unawaited(_draw());
  }

  static String _hex(Color c) => '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';

  /// White edges in both themes: they show on the light and the dark map.
  static const _edge = '#ffffff';

  /// Each layer on its own: one that fails is logged, the others still draw.
  Future<bool> _addLayers(MapLibreMapController c) async {
    final bp = context.brand;
    final empty = roadBusGeoJson(null);
    var ok = true;
    Future<void> step(String what, Future<void> Function() add) async {
      try {
        await add();
      } on Object catch (e) {
        ok = false;
        debugPrint('road map: $what failed: $e');
      }
    }

    for (final id in [_srcLine, _srcStops, _srcBus, _srcArrow]) {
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
    await step('bus arrow', () => c.addFillLayer(_srcArrow, 'bp-bus-arrow', const FillLayerProperties(fillColor: _edge)));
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
      await c.setGeoJsonSource(_srcLine, roadLineGeoJson(d));
      // Only once it is drawn: a failed update is tried again.
      _drawnLine = d.line;
      _drawnStraight = d.lineFromStops;
    }
    final stopsKey = [for (final s in d.stops) '${s.sequence}:${s.kind.name}:${s.point.lat},${s.point.lon}'].join(' ');
    if (stopsKey != _drawnStops) {
      await c.setGeoJsonSource(_srcStops, roadStopsGeoJson(d));
      _drawnStops = stopsKey;
    }
    if (!mounted || !identical(c, _c)) return; // gone meanwhile
    final (:bus, heading: given, :speedKmh) = roadMapBus(d, widget.own?.value);
    final heading = _heading.update(bus, given, speedKmh: speedKmh);
    final want = (bus: bus, heading: heading, mode: d.mode);
    if (!_busDrawn || want != _wanted) {
      _glide?.cancel();
      final from = _shown;
      final to = bus == null ? null : (at: bus, heading: heading);
      // With the camera, which takes the same time: else the bus would hop
      // ahead on the screen with every position (as in the car's map).
      if (d.mode != null && _busDrawn && _cameraAt != null && from != null && to != null && from.at != to.at && glides(from.at, to.at)) {
        _startGlide(c, from, to, d.mode);
      } else {
        await _putBus(c, to, d.mode);
        _busDrawn = true;
      }
      _wanted = want;
    }
    await _moveCamera(c, d, bus, heading);
  }

  void _startGlide(MapLibreMapController c, BusPose from, BusPose to, MapViewMode? mode) {
    final clock = Stopwatch()..start();
    var busy = false;
    _glide = Timer.periodic(const Duration(milliseconds: 100), (timer) async {
      if (busy) return; // the map still draws the last step
      final t = math.min(1.0, clock.elapsedMicroseconds / _step.inMicroseconds);
      busy = true;
      try {
        await _putBus(c, poseBetween(from, to, t), mode);
      } on Object catch (e) {
        debugPrint('road map: bus not moved: $e');
        // A newer glide or drawing goes on without this one.
        if (timer.isActive) _busDrawn = false;
        timer.cancel();
      }
      busy = false;
      if (t == 1) timer.cancel();
    });
  }

  Future<void> _putBus(MapLibreMapController c, BusPose? pose, MapViewMode? mode) async {
    _shown = pose;
    await Future.wait([
      c.setGeoJsonSource(_srcBus, roadBusGeoJson(pose?.at)),
      c.setGeoJsonSource(_srcArrow, busArrowGeoJson(pose?.at, pose?.heading, mode)),
    ]);
  }

  /// Follows the bus in the chosen view (phones: the bus in the middle);
  /// without one, the whole line (or the next stop), flat and north up.
  Future<void> _moveCamera(MapLibreMapController c, RoadMapData d, GeoPoint? bus, double? heading) async {
    if (bus != null) {
      final mode = d.mode;
      final at = (bus, heading, mode, _height);
      if (at == _cameraAt) return;
      // A phone's map moves only with the bus.
      if (mode == null && _cameraAt?.$1 == bus && _cameraAt?.$3 == null) return;
      final first = _cameraAt == null;
      _cameraAt = at;
      _framed = false;
      final v = mode == null ? (target: bus, zoom: MapLibreRoadMap.followZoom, bearing: 0.0, pitch: 0.0) : followCamera(bus, heading, mode, _height);
      final update = CameraUpdate.newCameraPosition(
        CameraPosition(target: LatLng(v.target.lat, v.target.lon), zoom: v.zoom, bearing: v.bearing, tilt: v.pitch),
      );
      final moved = first
          ? c.moveCamera(update)
          : mode == null
          ? c.animateCamera(update, duration: const Duration(milliseconds: 800))
          // Evenly, as the bus glides.
          : c.easeCamera(update, duration: _step, interpolation: CameraAnimationInterpolation.linear);
      if (first || mode == null) {
        await moved;
      } else {
        // Answers only once it is there: a tap for the next view does not
        // wait for that.
        unawaited(moved.then((_) {}, onError: (Object e) {
          debugPrint('road map: camera failed: $e');
          _cameraAt = null; // again with the next change
        }));
      }
      return;
    }
    // Without a bus: the whole line, once (again when the bus goes away).
    if (_framed && _cameraAt == null) return;
    _cameraAt = null;
    final points = d.framed;
    if (points.isEmpty) return;
    _framed = true;
    // The bounds below keep the camera's turn and tilt.
    if (d.mode != null) {
      await c.moveCamera(
        CameraUpdate.newCameraPosition(CameraPosition(target: LatLng(points.first.lat, points.first.lon), zoom: MapLibreRoadMap.followZoom)),
      );
    }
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
    final plain = _fallback.plain;
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxHeight != _height) {
          _height = constraints.maxHeight;
          // Another size: the bus keeps its place on the map.
          WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_draw()));
        }
        return _map(context, start, plain);
      },
    );
  }

  Widget _map(BuildContext context, GeoPoint start, bool plain) {
    return MapLibreMap(
      // Another map for the plain style: on iOS a map whose first style never
      // loads takes no other one.
      key: ValueKey(plain),
      styleString: plain ? plainMapStyle(_hex(context.brand.background)) : _style!,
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
      onMapCreated: (c) {
        if (plain == _fallback.plain) _c = c;
      },
      onStyleLoadedCallback: () async {
        final c = _c;
        if (c == null || !mounted || plain != _fallback.plain) return;
        _fallback.loaded(wasPlain: plain);
        _forget();
        _ready = false;
        // Draw what could be added; a missing layer was logged.
        await _addLayers(c);
        if (!mounted || !identical(c, _c)) return;
        _ready = true;
        await _draw();
      },
    );
  }
}
