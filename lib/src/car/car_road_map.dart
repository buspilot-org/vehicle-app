import 'dart:async';
import 'dart:convert';
import 'dart:ffi' show DynamicLibrary;
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ValueListenable, listEquals;
import 'package:material_ui/material_ui.dart';
import 'package:maplibre_ivi/maplibre_ivi.dart' as ivi;
import 'package:path_provider/path_provider.dart';

import '../map/geo_point.dart';
import '../map/map_style.dart';
import '../map/map_theme.dart';
import '../map/map_view_mode.dart';
import '../map/road_map_data.dart';
import '../map/road_map_layer.dart' show RoadMapBuilder;
import '../ui/theme.dart';
import 'car_positions.dart';

/// [RoadMapBuilder] for a car screen (vehicle-app#153): MapLibre Native
/// through dkastl/maplibre-ivi, as `maplibre_gl` has no Linux version.
/// Draws what the phone's map draws, in the same colours, and the bus where
/// [car] says it is ([CarRoadMap.car]).
RoadMapBuilder carRoadMap(ValueListenable<CarFix?>? car) =>
    (context, data) => CarRoadMap(data: data, car: car);

/// Whether the map's native library loads (`MAPLIBRE_IVI_LIBRARY`, else
/// `libmaplibre_ivi.so` on the library path) and has every call the map
/// needs. Without it the on-the-road screen has no map column, rather than
/// an error in the driver's view.
bool get carMapAvailable => _available ??= _probe();
bool? _available;

/// The calls the plugin needs, and `set_geojson` for the route.
const _needed = [
  'mlivi_map_create',
  'mlivi_map_texture_id',
  'mlivi_map_set_size',
  'mlivi_map_set_style_url',
  'mlivi_map_jump_to',
  'mlivi_map_move_by',
  'mlivi_map_scale_by',
  'mlivi_map_rotate_by',
  'mlivi_map_pitch_by',
  'mlivi_map_destroy',
  'mlivi_last_error',
  'mlivi_map_set_geojson',
];

bool _probe() {
  final path = Platform.environment['MAPLIBRE_IVI_LIBRARY'];
  try {
    final lib = DynamicLibrary.open(path != null && path.isNotEmpty ? path : 'libmaplibre_ivi.so');
    final missing = [for (final n in _needed) if (!lib.providesSymbol(n)) n];
    if (missing.isEmpty) return true;
    debugPrint('car map: map library too old, missing ${missing.join(', ')}');
    return false;
  } on Object catch (e) {
    debugPrint('car map: no map library: $e');
    return false;
  }
}

const _srcLine = 'bp-line';
const _srcStops = 'bp-stops';
const _srcBus = 'bp-bus';
const _srcArrow = 'bp-bus-arrow';

/// White edges in both themes, as on the phone.
const _edge = '#ffffff';

String _hex(Color c) => '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';

/// The colours the map's layers use.
typedef CarMapColours = ({Color primary, Color accent, Color unknown});

/// Adds the map's sources (empty) and layers on top of [style] (a parsed
/// MapLibre style), as the phone's map adds them at runtime
/// (`maplibre_road_map.dart`): maplibre-ivi takes its sources from the
/// style. Relative URLs in it are made absolute against [base], since it
/// is loaded from a file.
@visibleForTesting
Map<String, dynamic> carMapStyle(Map<String, dynamic> style, Uri base, CarMapColours colours) {
  _absoluteUrls(style, base);
  final sources = (style['sources'] as Map<String, dynamic>?) ?? <String, dynamic>{};
  style['sources'] = sources;
  for (final id in [_srcLine, _srcStops, _srcBus, _srcArrow]) {
    sources[id] = {'type': 'geojson', 'data': roadBusGeoJson(null)};
  }
  final primary = _hex(colours.primary);
  const round = {'line-join': 'round', 'line-cap': 'round'};
  final layers = <dynamic>[...?(style['layers'] as List?)];
  style['layers'] = layers;
  layers.addAll([
    {
      'id': 'bp-line-casing',
      'type': 'line',
      'source': _srcLine,
      'layout': round,
      'paint': {'line-color': _edge, 'line-width': 10},
    },
    {
      'id': 'bp-line',
      'type': 'line',
      'source': _srcLine,
      'filter': ['!=', ['get', 'straight'], true],
      'layout': round,
      'paint': {'line-color': primary, 'line-width': 6},
    },
    {
      'id': 'bp-line-straight',
      'type': 'line',
      'source': _srcLine,
      'filter': ['==', ['get', 'straight'], true],
      'layout': {'line-join': 'round'},
      'paint': {
        'line-color': primary,
        'line-width': 6,
        'line-dasharray': [1.5, 1.5],
      },
    },
    {
      'id': 'bp-stops',
      'type': 'circle',
      'source': _srcStops,
      'paint': {
        'circle-radius': ['match', ['get', 'kind'], 'next', 11, 'passed', 5, 7],
        'circle-color': ['match', ['get', 'kind'], 'next', _hex(colours.accent), 'passed', _hex(colours.unknown), _edge],
        'circle-stroke-color': ['match', ['get', 'kind'], 'passed', _edge, primary],
        'circle-stroke-width': 3,
      },
    },
    {
      'id': 'bp-bus',
      'type': 'circle',
      'source': _srcBus,
      'paint': {'circle-radius': 12, 'circle-color': primary, 'circle-stroke-color': _edge, 'circle-stroke-width': 4},
    },
    {
      'id': 'bp-bus-arrow',
      'type': 'fill',
      'source': _srcArrow,
      'paint': {'fill-color': _edge},
    },
  ]);
  return style;
}

void _absoluteUrls(Map<String, dynamic> style, Uri base) {
  String fix(String url) {
    if (url.contains('://') || url.startsWith('mapbox:')) return url;
    // Keep `{fontstack}`-style placeholders as they are.
    return base.resolve(url).toString().replaceAll('%7B', '{').replaceAll('%7D', '}');
  }

  for (final key in ['sprite', 'glyphs']) {
    if (style[key] is String) style[key] = fix(style[key] as String);
  }
  // Several sprites: `[{id, url}]`.
  if (style['sprite'] is List) {
    for (final s in style['sprite'] as List) {
      if (s is Map && s['url'] is String) s['url'] = fix(s['url'] as String);
    }
  }
  final sources = style['sources'];
  if (sources is Map) {
    for (final s in sources.values) {
      if (s is! Map) continue;
      if (s['url'] is String) s['url'] = fix(s['url'] as String);
      if (s['type'] == 'geojson' && s['data'] is String) s['data'] = fix(s['data'] as String);
      if (s['tiles'] is List) s['tiles'] = [for (final t in s['tiles'] as List) t is String ? fix(t) : t];
    }
  }
}

/// The style's attributions as plain text (the sources' `attribution`,
/// HTML stripped), for the line the map must show.
@visibleForTesting
String carMapAttribution(Map<String, dynamic> style) {
  final parts = <String>{};
  final sources = style['sources'];
  if (sources is Map) {
    for (final s in sources.values) {
      final a = s is Map ? s['attribution'] : null;
      if (a is! String) continue;
      final text = a
          .replaceAll(RegExp(r'<[^>]*>'), '')
          .replaceAll('&copy;', '©')
          .replaceAll('&nbsp;', ' ')
          .replaceAll('&amp;', '&')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
      if (text.isNotEmpty) parts.add(text);
    }
  }
  return parts.join(' ');
}

/// A style ready for the map: a file URL and its attribution line.
typedef _ReadyStyle = ({String url, String attribution, String cachePath});

final _styles = <String, Future<_ReadyStyle>>{};

/// The app's cache folder for the map (per user, `XDG_CACHE_HOME`).
Future<Directory> _cacheDir() async {
  final dir = Directory('${(await getApplicationCacheDirectory()).path}/map');
  await dir.create(recursive: true);
  return dir;
}

/// Fetches the style once per URL and colours, adds the route's layers and
/// writes it to a file in the cache folder, one per style (maplibre-ivi
/// takes a style by URL).
Future<_ReadyStyle> _readyStyle(String url, CarMapColours colours) {
  final key = '$url ${colours.primary} ${colours.accent} ${colours.unknown}';
  return _styles.putIfAbsent(key, () async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
    try {
      return await () async {
        final base = Uri.parse(url);
        final res = await (await client.getUrl(base)).close();
        if (res.statusCode != 200) throw HttpException('style: ${res.statusCode}');
        final text = await res.transform(utf8.decoder).join();
        final style = carMapStyle(jsonDecode(text) as Map<String, dynamic>, base, colours);
        final name = 'style-${key.hashCode.toUnsigned(32).toRadixString(16)}.json';
        final dir = await _cacheDir();
        final file = File('${dir.path}/$name');
        await file.writeAsString(jsonEncode(style), flush: true);
        return (url: Uri.file(file.path).toString(), attribution: carMapAttribution(style), cachePath: '${dir.path}/tiles.db');
      }().timeout(const Duration(seconds: 30));
    } on Object {
      // Try again next time (no connection yet).
      unawaited(Future<void>(() => _styles.remove(key)));
      rethrow;
    } finally {
      client.close(force: true);
    }
  });
}

/// The camera that shows [points] in a view of [size] logical pixels with
/// [padding] around them (Web Mercator, 512 px tiles as MapLibre Native).
@visibleForTesting
ivi.MapCamera fitCamera(List<GeoPoint> points, Size size, {double padding = 40, double maxZoom = 16}) {
  double y(double lat) {
    final s = math.sin(lat.clamp(-85.0, 85.0) * math.pi / 180);
    return 0.5 - math.log((1 + s) / (1 - s)) / (4 * math.pi);
  }

  var south = 90.0, west = 180.0, north = -90.0, east = -180.0;
  for (final p in points) {
    south = math.min(south, p.lat);
    north = math.max(north, p.lat);
    west = math.min(west, p.lon);
    east = math.max(east, p.lon);
  }
  final dx = (east - west) / 360;
  final dy = (y(south) - y(north)).abs();
  final w = math.max(1.0, size.width - 2 * padding);
  final h = math.max(1.0, size.height - 2 * padding);
  final zx = dx <= 0 ? maxZoom : math.log(w / (512 * dx)) / math.ln2;
  final zy = dy <= 0 ? maxZoom : math.log(h / (512 * dy)) / math.ln2;
  final midY = (y(south) + y(north)) / 2;
  final lat = math.atan(_sinh(math.pi * (1 - 2 * midY))) * 180 / math.pi;
  return ivi.MapCamera(latitude: lat, longitude: (west + east) / 2, zoom: math.min(maxZoom, math.min(zx, zy)));
}

/// What the map shows: the bus, and where the camera looks. The bus is where
/// the car itself says it is ([car]), else where the engine last saw it. The
/// camera follows it on the trip; while the engine gives no place (the trip
/// is only due, or the bus is off its route) it shows the whole line and the
/// bus, so that the driver sees the way to it.
@visibleForTesting
({GeoPoint? bus, bool follow, List<GeoPoint> frame}) carMapView(RoadMapData d, CarFix? car) {
  final bus = car == null ? d.bus : GeoPoint(car.lat, car.lon);
  final follow = bus != null && (d.bus != null || d.offline);
  return (bus: bus, follow: follow, frame: follow || d.framed.isEmpty ? const [] : [...d.framed, ?bus]);
}

/// Whether [p] lies outside the box around [points].
@visibleForTesting
bool outsideOf(GeoPoint p, List<GeoPoint> points) =>
    points.every((q) => q.lat < p.lat) ||
    points.every((q) => q.lat > p.lat) ||
    points.every((q) => q.lon < p.lon) ||
    points.every((q) => q.lon > p.lon);

double _sinh(double x) => (math.exp(x) - math.exp(-x)) / 2;

/// The route line, the stops and the bus; the camera follows the bus. No
/// gestures: nothing to pan or zoom while driving.
class CarRoadMap extends StatefulWidget {
  const CarRoadMap({super.key, required this.data, this.car});

  final RoadMapData data;

  /// Where the car itself says it is (vehicle-app#245); null, or a null
  /// value: not known now, then the bus is where the engine last saw it, up
  /// to half a minute ago.
  final ValueListenable<CarFix?>? car;

  /// As on the phone: close enough to read the streets around the bus.
  static const followZoom = 16.0;

  @override
  State<CarRoadMap> createState() => _CarRoadMapState();
}

class _CarRoadMapState extends State<CarRoadMap> {
  final _c = ivi.MapLibreMapController();

  /// The style shown; a new one (theme, language) replaces it on the same
  /// map once it is ready, and the map keeps the route's data meanwhile.
  _ReadyStyle? _style;

  /// The style wanted (URL and colours), and whether it is being loaded.
  String? _want;
  bool _loading = false;
  Timer? _retry;

  /// What the map has: it is told only about changes (the screen rebuilds
  /// every few seconds for its clock).
  List<GeoPoint>? _drawnLine;
  bool? _drawnStraight;
  String? _drawnStops;
  bool _busDrawn = false;

  /// The bus as the map has it, what it was last asked to show, and the way
  /// from one to the other.
  BusPose? _shown;
  ({GeoPoint? bus, double? heading, MapViewMode? mode})? _wanted;
  Timer? _glide;

  /// How long the camera and the bus take to the next position.
  static const _step = Duration(seconds: 1);
  int _drawnGeneration = -1;
  final _heading = BusHeading();

  /// What the camera follows: the bus, its direction, the view and the
  /// map's height; null: it does not follow.
  (GeoPoint, double?, MapViewMode?, double)? _cameraAt;
  bool _framed = false;
  List<GeoPoint> _framedPoints = const [];
  Size _size = Size.zero;

  /// Tries left when the map refused the data (not created yet).
  int _tries = 0;

  void _loadStyle(String url, CarMapColours colours) {
    final want = '$url ${colours.primary} ${colours.accent} ${colours.unknown}';
    if (want == _want && (_loading || _retry != null || _style != null)) return;
    _want = want;
    _loading = true;
    _retry?.cancel();
    _retry = null;
    _readyStyle(url, colours).then(
      (s) {
        if (!mounted || _want != want) return;
        _loading = false;
        setState(() => _style = s);
      },
      onError: (Object e) {
        debugPrint('car map: style not loaded: $e');
        if (!mounted || _want != want) return;
        _loading = false;
        // Again in a while; meanwhile the column stays calm (empty, or the
        // style shown so far).
        _retry = Timer(const Duration(seconds: 30), () {
          _retry = null;
          if (mounted) setState(() => _want = null);
        });
      },
    );
  }

  /// Draws what changed. The map refuses data only before it is created:
  /// then again shortly.
  void _draw() {
    if (!_c.isReady || !mounted) return;
    if (_c.generation != _drawnGeneration) {
      // A new map (created anew): it has nothing yet.
      _drawnLine = null;
      _drawnStraight = null;
      _drawnStops = null;
      _busDrawn = false;
      _glide?.cancel();
      _cameraAt = null;
      _framed = false;
      _drawnGeneration = _c.generation;
    }
    final d = widget.data;
    var missed = false;
    bool put(String id, Map<String, Object?> geojson) {
      final ok = _c.setGeoJson(id, jsonEncode(geojson));
      if (!ok) missed = true;
      return ok;
    }

    if (!(identical(_drawnLine, d.line) || listEquals(_drawnLine, d.line)) || _drawnStraight != d.lineFromStops) {
      if (put(_srcLine, roadLineGeoJson(d))) {
        _drawnLine = d.line;
        _drawnStraight = d.lineFromStops;
      }
    }
    final stopsKey = [for (final s in d.stops) '${s.sequence}:${s.kind.name}:${s.point.lat},${s.point.lon}'].join(' ');
    if (stopsKey != _drawnStops && put(_srcStops, roadStopsGeoJson(d))) _drawnStops = stopsKey;
    final fix = widget.car?.value;
    final view = carMapView(d, fix);
    final bus = view.bus;
    final heading = _heading.update(bus, fix == null ? d.heading : fix.headingDeg, speedKmh: fix?.speedKmh);
    // The arrow has its size at the zoom the camera follows with.
    final want = (bus: bus, heading: heading, mode: view.follow ? d.mode : null);
    if (!_busDrawn || want != _wanted) {
      _glide?.cancel();
      final from = _shown;
      final to = bus == null ? null : (at: bus, heading: heading);
      // With the camera, which takes the same time: else the bus would hop
      // ahead on the screen once a second and drift back.
      if (_busDrawn && _cameraAt != null && view.follow && from != null && to != null && from.at != to.at && glides(from.at, to.at)) {
        _wanted = want;
        final clock = Stopwatch()..start();
        _glide = Timer.periodic(const Duration(milliseconds: 50), (timer) {
          final t = math.min(1.0, clock.elapsedMicroseconds / _step.inMicroseconds);
          if (!_c.isReady || !_putBus(poseBetween(from, to, t), want.mode)) {
            timer.cancel();
            _busDrawn = false; // drawn anew with the next change
          } else if (t == 1) {
            timer.cancel();
          }
        });
      } else if (_putBus(to, want.mode)) {
        _wanted = want;
        _busDrawn = true;
      } else {
        missed = true;
      }
    }
    _moveCamera(view, heading);
    if (!missed) {
      _tries = 0;
    } else if (_tries++ < 60) {
      // About half a minute; after that the next change tries again.
      Future<void>.delayed(const Duration(milliseconds: 500), _draw);
    }
  }

  bool _putBus(BusPose? pose, MapViewMode? mode) {
    final ok =
        _c.setGeoJson(_srcBus, jsonEncode(roadBusGeoJson(pose?.at))) &&
        _c.setGeoJson(_srcArrow, jsonEncode(busArrowGeoJson(pose?.at, pose?.heading, mode)));
    if (ok) _shown = pose;
    return ok;
  }

  void _moveCamera(({GeoPoint? bus, bool follow, List<GeoPoint> frame}) view, double? heading) {
    final bus = view.bus;
    if (view.follow && bus != null) {
      final mode = widget.data.mode;
      final at = (bus, heading, mode, _size.height);
      if (at == _cameraAt) return;
      final first = _cameraAt == null;
      _cameraAt = at;
      _framed = false;
      final c = mode == null ? (target: bus, zoom: CarRoadMap.followZoom, bearing: 0.0, pitch: 0.0) : followCamera(bus, heading, mode, _size.height);
      final camera = ivi.MapCamera(latitude: c.target.lat, longitude: c.target.lon, zoom: c.zoom, bearing: c.bearing, pitch: c.pitch);
      first ? _c.jumpTo(camera) : _c.easeTo(camera, _step);
      return;
    }
    // Once, and again when the bus is not in the picture (its place became
    // known, or it drove away from the line).
    if (_framed && _cameraAt == null && (bus == null || !outsideOf(bus, _framedPoints))) return;
    _cameraAt = null;
    final points = view.frame;
    if (points.isEmpty || _size.isEmpty) return;
    _framed = true;
    _framedPoints = points;
    _c.jumpTo(fitCamera(points, _size, maxZoom: CarRoadMap.followZoom));
  }

  @override
  void initState() {
    super.initState();
    widget.car?.addListener(_draw);
  }

  @override
  void didUpdateWidget(CarRoadMap old) {
    super.didUpdateWidget(old);
    if (old.car != widget.car) {
      old.car?.removeListener(_draw);
      widget.car?.addListener(_draw);
    }
    _draw();
  }

  @override
  void dispose() {
    widget.car?.removeListener(_draw);
    _retry?.cancel();
    _glide?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bp = context.brand;
    final url = mapStyleFor(Localizations.localeOf(context).languageCode, Theme.of(context).brightness, MapThemeScope.of(context));
    _loadStyle(url, (primary: bp.primary, accent: bp.accent, unknown: bp.unknown));
    final style = _style;
    if (style == null) return const SizedBox.expand();
    final d = widget.data;
    final start = carMapView(d, widget.car?.value).bus ?? (d.line.isNotEmpty ? d.line.first : (d.stops.isNotEmpty ? d.stops.first.point : const GeoPoint(35.68, 139.76)));
    // The map is created on the first layout; draw once it is there.
    WidgetsBinding.instance.addPostFrameCallback((_) => _draw());
    return LayoutBuilder(
      builder: (context, constraints) {
        _size = constraints.biggest;
        return Stack(
          children: [
            // Nothing to pan or zoom while driving.
            IgnorePointer(
              // One map for good: a new style URL is set on it (a new map
              // would leave the controller without one).
              child: ivi.MapLibreMap(
                styleUrl: style.url,
                controller: _c,
                initialCamera: ivi.MapCamera(latitude: start.lat, longitude: start.lon, zoom: CarRoadMap.followZoom),
                cachePath: style.cachePath,
              ),
            ),
            if (style.attribution.isNotEmpty)
              Positioned(left: 4, right: 4, bottom: 2, child: CarMapCredit(style.attribution)),
          ],
        );
      },
    );
  }
}

/// The map's credit, bottom right. On more lines where the map is narrow: the
/// licences ask for the whole text.
@visibleForTesting
class CarMapCredit extends StatelessWidget {
  const CarMapCredit(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.bottomRight,
    child: DecoratedBox(
      decoration: BoxDecoration(color: Theme.of(context).colorScheme.surface.withValues(alpha: 0.7), borderRadius: BorderRadius.circular(4)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
        child: Text(text, textAlign: TextAlign.end, style: Theme.of(context).textTheme.labelSmall),
      ),
    ),
  );
}
