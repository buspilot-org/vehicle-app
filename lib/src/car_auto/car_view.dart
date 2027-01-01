import 'dart:convert';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/widgets.dart' show Brightness;

import '../l10n/l10n.dart';
import '../map/geo_point.dart';
import '../map/map_style.dart';
import '../map/map_view_mode.dart' show MapViewMode;
import '../map/road_map_data.dart';
import '../road/on_road_screen.dart' show planTime;
import '../road/road_controller.dart';
import '../road/road_trip.dart';
import 'along_line.dart';
import 'turns.dart';

/// Why the car's screen has no trip to show.
enum CarIdle {
  /// Crew is still reading the shift.
  loading,

  /// Not set up, not signed in, or no shift: all of that is done on the phone.
  noShift,

  /// A shift, but no trip runs or is due.
  noTrip,

  /// The phone stays in one bus and only sends its place: no shifts, no trips.
  sendsOnly,
}

/// What `CarTrip.kt` reads: the texts and the map of the car's screen
/// (vehicle-app#255). Calm: planned times, no countdown, no lateness. The car
/// cuts a title to one short line; the text under it wraps.
/// [bus] is where this phone is, when it is the one in the bus. Before a
/// shift, the demo drive is offered (vehicle-app#257).
Map<String, Object?> carIdleView(CarIdle why, AppLocalizations l, {GeoPoint? bus, double? heading}) => {
  ..._fixed(l),
  'title': switch (why) {
    CarIdle.loading => l.carLoading,
    CarIdle.noShift => l.carNoShift,
    CarIdle.noTrip => l.carNoTrip,
    CarIdle.sendsOnly => l.carSendsOnly,
  },
  'text': switch (why) {
    CarIdle.loading => '',
    CarIdle.noShift => l.carNoShiftHint,
    CarIdle.noTrip => l.carNoTripHint,
    CarIdle.sendsOnly => l.carSendsOnlyHint,
  },
  if (why == CarIdle.noShift) 'demo': 'start',
  if (bus != null) ...{'lat': bus.lat, 'lon': bus.lon, 'heading': ?heading},
};

/// How the car's map follows the bus: the views of large screens (vehicle-app#247).
Map<String, Object?> carMapView(MapViewMode m) => {'name': m.name, 'zoom': m.zoom, 'pitch': m.pitch, 'ahead': m.ahead, 'turns': m.turns};

String carViewName(MapViewMode m, AppLocalizations l) => switch (m) {
  MapViewMode.headingUp => l.roadMapHeadingUp,
  MapViewMode.northUp => l.roadMapNorthUp,
  MapViewMode.overview => l.roadMapOverview,
  MapViewMode.close => l.roadMapClose,
};

/// The line as the map takes it, written anew only when it changes: the bus
/// moves every second.
class CarLine {
  (List<GeoPoint>, bool)? _for;
  String _json = '';

  String of(RoadMapData d) {
    final old = _for;
    if (old == null || old.$2 != d.lineFromStops || !listEquals(old.$1, d.line)) {
      _for = (d.line, d.lineFromStops);
      _json = jsonEncode(roadLineGeoJson(d));
    }
    return _json;
  }
}

/// [own] is where this phone is, when it is the one in the bus; else the
/// trip's own place counts. [mark] says that no real trip runs; [demo] is the
/// demo drive.
Map<String, Object?> carTripView(RoadController road, AppLocalizations l, {GeoPoint? own, double? heading, bool headingIsOld = false, AlongLine? along, CarLine? line, String? mark, bool demo = false}) {
  final view = road.view!;
  final trip = view.trip;
  final lang = l.localeName;
  final stop = view.ringStop;
  final index = stop == null ? -1 : trip.stops.indexOf(stop);
  final label = stop?.label(lang) ?? '';
  final name = label.isNotEmpty || stop == null ? label : l.roadStopNumber(index + 1);
  final bus = trip.over ? null : own ?? trip.bus;

  final leaves = stop == null || !trip.asPlanned(index) ? null : stop.scheduledDeparture;
  final comes = stop == null || !trip.asPlanned(index) ? null : stop.scheduledArrival ?? stop.scheduledDeparture;
  // Nobody leaves the last stop on this trip.
  final time = leaves != null && index < trip.stops.length - 1
      ? l.roadDeparts(planTime(leaves))
      : comes == null
      ? ''
      : l.roadPlannedArrival(planTime(comes));

  final driving = view.ring == RingMode.driving;
  final lost = trip.offRoute && view.onTheWay && !trip.over;
  final ahead = !driving || lost || bus == null ? null : along?.ahead(bus, index, heading: heading, headingIsOld: headingIsOld);
  final metres = ahead?.metres;
  // As planned, like the texts; the expected time only where there is no plan.
  final arrives = comes ?? stop?.eta;

  // Back to the stop the bus goes to next, with a map app: Crew does not know
  // the roads.
  final back = lost ? stop?.location : null;

  final (title, text) = switch (view.ring) {
    _ when lost => (l.carOffRoute, name),
    RingMode.toFirstStop => (name, [l.roadToFirstStop, if (view.departsAt != null) l.roadDeparts(planTime(view.departsAt!))].join(' · ')),
    RingMode.driving => (name, time),
    RingMode.anyOrder => (l.roadNextStops, l.roadAnyOrder),
    RingMode.wait => (name, view.departsAt == null ? l.roadWait : l.roadDeparts(planTime(view.departsAt!))),
    RingMode.go => (name, l.roadGo),
    RingMode.lastStop => (name, l.roadLastStop),
  };

  final d = RoadMapData.of(view, road.tripLine, offline: road.offline);
  final framed = d.framed;
  final under = [name, if (time.isNotEmpty) time].join(' · ');
  // Whoever looks at the screen must see that no real trip runs.
  String marked(String s) => [?mark, if (s.isNotEmpty) s].join(' · ');
  return {
    ..._fixed(l),
    'trip': trip.id,
    'title': title,
    'text': marked(text),
    if (ahead != null && arrives != null) ...{
      'metres': metres,
      'arrives': arrives.millisecondsSinceEpoch,
      // The next turn, and the one after it where it follows at once.
      'turns': [
        for (final (i, t) in ahead.turns.take(2).indexed)
          if (i == 0 || t.at - ahead.turns.first.at < _atOnce) {'metres': t.at, 'kind': t.kind.name, 'text': _turnText(t.kind, l), 'soon': _soon(t, l)},
      ],
    },
    'stop': driving ? marked(under) : '',
    'stopName': name,
    'stopUnderTurn': [if (time.isNotEmpty) time, ?mark, name].join(' · '),
    'guiding': !trip.over && !lost && view.ring != RingMode.toFirstStop && view.ring != RingMode.lastStop,
    'offRoute': lost,
    if (back != null) 'wayBack': '${back.lat.toStringAsFixed(6)},${back.lon.toStringAsFixed(6)}',
    if (demo) 'demo': 'end',
    if (d.line.length >= 2) 'line': (line ?? CarLine()).of(d),
    if (d.stops.isNotEmpty) 'stops': jsonEncode(roadStopsGeoJson(d)),
    if (bus != null) ...{'lat': bus.lat, 'lon': bus.lon, 'heading': ?heading},
    if (framed.isNotEmpty) 'bounds': _bounds(framed),
  };
}

/// Closer than this, the driver should know of the second turn before the
/// first (m).
const _atOnce = 150.0;

/// "Turn right" alone would come too early. In steps of 100 m: the
/// notification must not change all the time.
String _soon(Turn t, AppLocalizations l) => [if (t.at >= 50) '${(t.at / 100).round() * 100} m', _turnText(t.kind, l)].join(' · ');

String _turnText(TurnKind k, AppLocalizations l) => switch (k) {
  TurnKind.left => l.carTurnLeft,
  TurnKind.right => l.carTurnRight,
  TurnKind.sharpLeft => l.carTurnSharpLeft,
  TurnKind.sharpRight => l.carTurnSharpRight,
  TurnKind.around => l.carTurnAround,
};

Map<String, Object?> _fixed(AppLocalizations l) => {
  'styleLight': mapStyleFor(l.localeName, Brightness.light),
  'styleDark': mapStyleFor(l.localeName, Brightness.dark),
  'labels': {
    'paused': l.carPaused,
    'goOn': l.carGoOn,
    'aboutMap': l.carAboutMap,
    'channel': l.carChannel,
    'wayBack': l.carWayBack,
    'back': l.carBack,
    'backHint': l.carBackHint,
    'demoStart': l.carDemo,
    'demoEnd': l.carDemoEnd,
  },
};

List<double> _bounds(List<GeoPoint> points) {
  var south = 90.0, west = 180.0, north = -90.0, east = -180.0;
  for (final p in points) {
    if (p.lat < south) south = p.lat;
    if (p.lat > north) north = p.lat;
    if (p.lon < west) west = p.lon;
    if (p.lon > east) east = p.lon;
  }
  return [south, west, north, east];
}
