import 'dart:math' as math;

import '../map/geo_point.dart';
import 'road_trip.dart';

/// One position of this phone that is not sent yet (vehicle-app#186).
class PhoneFix {
  const PhoneFix({required this.point, required this.time, this.accuracy, this.bearing, this.speed});

  /// From `DeviceChannel.kt`; null when it cannot be read.
  static PhoneFix? fromMap(Object? m) {
    if (m is! Map) return null;
    final lat = m['lat'];
    final lon = m['lon'];
    final time = m['time'];
    if (lat is! num || lon is! num || time is! int) return null;
    final accuracy = m['accuracy'];
    final bearing = m['bearing'];
    return PhoneFix(
      point: GeoPoint(lat.toDouble(), lon.toDouble()),
      time: DateTime.fromMillisecondsSinceEpoch(time),
      accuracy: accuracy is num ? accuracy.toDouble() : null,
      bearing: bearing is num ? bearing.toDouble() : null,
    );
  }

  final GeoPoint point;
  final DateTime time;

  /// Metres; null when unknown.
  final double? accuracy;

  /// Degrees from north, clockwise; null when unknown.
  final double? bearing;

  /// m/s, as the phone measured it; null when unknown. With positions a second
  /// apart, the way between two says little: GPS alone moves as far.
  final double? speed;
}

/// Standing this near to a stop, along the line, is an arrival (m).
const _arrivedWithin = 30.0;

/// This far beyond the stop the bus stood at: left (m).
const _leftBeyond = 30.0;

/// This far beyond a stop without a halt: driven past (m).
const _passedBeyond = 50.0;

/// Farther than this from the line, a position says nothing (m).
const _onLine = 50.0;

/// The bus is looked for from this far behind where it was for sure (GPS) to
/// this far ahead, and [_search] times the way it is away from there (m).
const _behind = 50.0;
const _ahead = 200.0;
const _search = 3.0;

/// Farther along than this, and [_detour] times the way it is away, is a jump
/// to another part of the line (m). GPS alone can look like one while the bus
/// waits, so it needs [_jumpFixes] positions that go on along the line there,
/// [_jumpAdvance] metres in all.
const _near = 100.0;
const _detour = 1.5;
const _jumpFixes = 4;
const _jumpAdvance = 150.0;

/// More than [_near] ahead without a jump: the bus must have gone on this far
/// along the line there, not only stand near it (m).
const _goneOn = 50.0;

/// Away from the line for longer than this, every way back to it farther on
/// is a jump.
const _awayAfter = Duration(seconds: 25);

/// Two places on the line that differ by less than this in how near they are
/// fit about as well (m): GPS cannot tell them apart.
const _asWell = 20.0;

/// Moved less than this between two positions: may be GPS alone (m).
const _jitter = 20.0;

/// Long straight pieces of the line are cut to this (m), so that a way out
/// and back on the same road is told apart.
const _piece = 25.0;

/// Slower than this between two positions (m/s, 5 km/h) is standing.
const _standingSpeed = 5 / 3.6;

/// Positions older than this say nothing about now.
const _drivesFor = Duration(minutes: 1);

/// Whether the phone moved like a driving bus in the last minute before
/// [now]: farther than GPS alone would show, and faster than walking.
bool drivesByFixes(List<PhoneFix> fixes, DateTime now) {
  final last = fixes.lastOrNull;
  if (last == null || now.difference(last.time).abs() > _drivesFor) return false;
  for (final f in fixes.reversed.skip(1)) {
    final time = last.time.difference(f.time);
    if (time > _drivesFor) break;
    final (x, y) = _flat(f.point, last.point);
    final way = _hypot(x, y);
    if (way > math.max(_jitter, (last.accuracy ?? 0) + (f.accuracy ?? 0)) && way / math.max(1, time.inSeconds) >= _standingSpeed) return true;
  }
  return false;
}
const _longestGap = Duration(minutes: 1);

/// Positions less accurate than this (m) are left out.
const _worstAccuracy = 100.0;

/// The last position counts as where the bus is now for this long; while it
/// stands, longer: the tracking pauses then and sends one every 15 min.
const _currentFor = Duration(minutes: 2);
const _currentStanding = Duration(minutes: 17);

/// The index of the last stop the bus has been at; -1: none yet.
int lastReached(RoadTrip t) => t.stops.lastIndexWhere((s) => s.reached);

/// From when on the phone's own positions say something new about [t]: the
/// last thing known about its stops, else its start. Null: not known.
DateTime? followFrom(RoadTrip t) {
  final i = lastReached(t);
  if (i < 0) return t.startedAt;
  final s = t.stops[i];
  return s.departedAt ?? s.passedAt ?? s.arrivedAt ?? t.startedAt;
}

/// Moves a running trip, as the engine last sent it, on with the phone's own
/// positions while the engine cannot be reached (vehicle-app#186).
///
/// By how far the bus is along the route line, as the engine does
/// (buspilot-org/server, `stops.ts`), never by being near a stop: the bus may
/// drive past the other side of the road first. Without a line nothing is
/// guessed. When in doubt the screen stays at the stop before: a stop shown
/// too long is harmless, one left out is not.
///
/// Stops in any order (vehicle-app#201) have no place along the line: the
/// bus takes them as the day brings, so only the engine says which one it
/// has been at. The trip moves on as far as the last stop before them.
///
/// Keeps its state: [follow] works through each position once.
class TripFollower {
  TripFollower._(this.trip, this.line, this._xs, this._ys, this._m, this._stopM, this._unsure, {this._exact = false})
    : _from = followFrom(trip)!,
      _stops = [...trip.stops],
      _base = lastReached(trip) {
    _standing = _slow = _base >= 0 && _stops[_base].state == StopState.arrived;
    for (var i = _base; i >= 0 && _progress == 0; i--) {
      _progress = _stopM[i] ?? 0;
    }
    _at = _sureAt = _pointAt(_progress);
    _time = _onLineAt = _from;
  }

  /// Null when [trip] does not run, or cannot be followed on [line].
  /// [stopPoints]: which point of [line] each stop is at, where that is known
  /// (a recorded drive, vehicle-app#259); else it is worked out.
  static TripFollower? of(RoadTrip trip, List<GeoPoint>? line, {List<int>? stopPoints}) {
    if (!trip.active || followFrom(trip) == null || line == null || line.length < 2) return null;
    final xs = <double>[0], ys = <double>[0], m = <double>[0];
    // How far along each point of the line is.
    final along = <double>[0];
    for (final p in line.skip(1)) {
      final (x, y) = _flat(line.first, p);
      final x0 = xs.last, y0 = ys.last, m0 = m.last;
      final len = _hypot(x - x0, y - y0);
      along.add(m0 + len);
      if (len == 0) continue;
      final pieces = (len / _piece).ceil();
      for (var i = 1; i <= pieces; i++) {
        final t = i / pieces;
        xs.add(x0 + t * (x - x0));
        ys.add(y0 + t * (y - y0));
        m.add(m0 + t * len);
      }
    }
    if (m.length < 2) return null;
    if (stopPoints != null) return TripFollower._(trip, line, xs, ys, m, [for (final i in stopPoints) along[i]], const {}, exact: true);
    final placed = _placeStops(trip.stops, line.first, xs, ys, m);
    return placed == null ? null : TripFollower._(trip, line, xs, ys, m, placed.$1, placed.$2);
  }

  final RoadTrip trip;
  final List<GeoPoint> line;

  /// The line in metres east and north of its start, and along it.
  final List<double> _xs, _ys, _m;

  /// Where each stop is along the line; null: not known.
  final List<double?> _stopM;

  /// The stops the line comes by more than once in their order: [_stopM] is
  /// the last time.
  final Set<int> _unsure;

  /// [_stopM] is where the stops are for sure, not worked out.
  final bool _exact;

  final DateTime _from;
  final List<RoadStop> _stops;
  int _base;
  bool _standing = false;

  /// How far the bus is for sure: two positions in a row say so.
  double _progress = 0;

  /// Where the bus was then, and the farthest it has been from there since.
  late (double, double) _sureAt;
  double _farthest = 0;

  /// The position before, on the line or not (at first: the last stop).
  late (double, double) _at;
  late DateTime _time;

  /// The last time on the line, and whether the bus was away from it since
  /// [_progress].
  late DateTime _onLineAt;
  bool _away = false;

  /// How the bus last went along the line without a break: from where to
  /// where, in how many positions more than [_jitter] apart; `back`: its last
  /// move did not go the line's way.
  ({double from, double m, (double, double) at, int count, bool back})? _run;

  /// Where that one was along the line; null when it was not on it.
  double? _before;
  bool _slow = false;

  /// The last position on the line, and when one last fitted [_progress].
  PhoneFix? _last, _agreed;
  int _done = 0;

  /// The trip after [fixes] (oldest first; the ones given before and new
  /// ones after them), and whether they say where the bus is [now]. The same
  /// trip when they say nothing.
  ({RoadTrip trip, bool current}) follow(List<PhoneFix> fixes, DateTime now) {
    for (; _done < fixes.length; _done++) {
      _add(fixes[_done]);
    }
    final last = _last;
    if (last == null) return (trip: trip, current: false);
    final next = _base + 1;
    final nextKnown = next >= _stops.length || (_stopM[next] != null && !_unsure.contains(next));
    // Longer only while it still stands there.
    bool recent(PhoneFix? f) =>
        f != null &&
        now.difference(f.time) <= (_slow && _apart(_at, _flat(line.first, f.point)) <= _onLine ? _currentStanding : _currentFor);
    final here = recent(last);
    return (
      trip: trip.followed(stops: [..._stops], bus: here ? last.point : null, heading: here ? last.bearing : null, stale: trip.stale && !here),
      current: nextKnown && recent(_agreed),
    );
  }

  void _reachStop(int to, StopState state, DateTime at) {
    if (_standing) _stops[_base] = _stops[_base].at(StopState.departed, at);
    for (var i = _base + 1; i < to; i++) {
      _stops[i] = _stops[i].at(StopState.passed, at);
    }
    _stops[to] = _stops[to].at(state, at);
    _base = to;
    _standing = state == StopState.arrived;
  }

  void _add(PhoneFix fix) {
    if (!fix.time.isAfter(_time) || (fix.accuracy ?? 0) > _worstAccuracy) return;
    final here = _flat(line.first, fix.point);
    final was = _at;
    final moved = _apart(here, was);
    final gap = fix.time.difference(_time);
    // Over a gap: still where it stood (one position every 15 min then).
    final speed = fix.speed;
    _slow = speed != null
        ? speed < _standingSpeed
        : gap <= _longestGap ? moved / (gap.inMilliseconds / 1000) < _standingSpeed : moved <= _onLine;
    _at = here;
    _time = fix.time;

    final gone = _apart(here, _sureAt);
    _farthest = math.max(_farthest, gone);
    final m = _place(here, _progress - _behind, _progress + _ahead + _search * _farthest);
    final before = _before;
    _before = m;
    if (m == null) {
      _run = null;
      if (fix.time.difference(_onLineAt) > _awayAfter) _away = true;
      return;
    }
    // A miss before this one, and long ago on the line.
    if (before == null && _last != null && fix.time.difference(_onLineAt) > _awayAfter) _away = true;
    _onLineAt = fix.time;
    _last = fix;
    final near = _progress + _near + (_away ? 0 : _detour * gone);
    final run = _run = _goOn(m, here);
    if (before == null) return;
    final sure = math.min(before, m);
    // Standing at the next stop, with the bus known to be just before it.
    // Where the road ends there and the bus turns back, GPS alone can look
    // like driving back already.
    final next = _base + 1 < _stopM.length ? _stopM[_base + 1] : null;
    final atNext = _slow && next != null && next <= _progress + _near && (next - m).abs() <= _arrivedWithin && (next - sure).abs() <= _arrivedWithin;
    if (sure > _progress && !atNext) {
      // Along the line's way (not against it, on the road back), and not
      // farther than it moved.
      if (run.back || m - before > _detour * moved + _onLine) return;
      final far = sure > _progress + _near;
      if (far && run.m - run.from < _goneOn) return;
      if (sure > near && (run.count < _jumpFixes || run.m - run.from < _jumpAdvance || run.from <= _progress + _near)) return;
    }
    _agreed = fix;
    _away = false;
    if (sure > _progress) {
      _progress = sure;
      _sureAt = before <= m ? was : here;
      _farthest = _apart(here, _sureAt);
    }

    if (_standing && (_stopM[_base] ?? double.infinity) + _leftBeyond < _progress && !_stillAtStop(here)) {
      _stops[_base] = _stops[_base].at(StopState.departed, fix.time);
      _standing = false;
    }
    // The last stop is only ever arrived at.
    for (var i = _base + 1; i < _stops.length - 1; i++) {
      final at = _stopM[i];
      if (at != null && at + _passedBeyond < _progress) _reachStop(i, StopState.passed, fix.time);
    }
    if (!_slow) return;
    double off(int i) => ((_stopM[i] ?? double.infinity) - m).abs();
    int? stop;
    for (var i = _base + 1; i < _stops.length; i++) {
      final at = _stopM[i];
      if (at == null || off(i) > _arrivedWithin || (at - sure).abs() > _arrivedWithin) continue;
      if (stop == null || off(i) < off(stop)) stop = i;
    }
    // At the stop it stands at, only once the next one is nearer.
    if (stop != null && (!_standing || off(stop) < off(_base))) _reachStop(stop, StopState.arrived, fix.time);
  }

  /// [_along], but before the next stop as long as that fits about as well:
  /// near a dead end, the way out and the way back are the same place.
  double? _place((double, double) p, double min, double max) {
    final m = _along(p, min, max);
    final next = _exact && _base + 1 < _stopM.length ? _stopM[_base + 1] : null;
    if (m == null || next == null || m <= next || next <= min) return m;
    (double, double)? before;
    for (final place in _places(p, _xs, _ys, _m, min, next)) {
      if (before == null || place.$2 < before.$2) before = place;
    }
    if (before == null) return m;
    final here = _places(p, _xs, _ys, _m, m, m).firstOrNull;
    return here == null || before.$2 <= here.$2 + _asWell ? before.$1 : m;
  }

  /// Along the line it may look gone, but it is still at the stop: the line
  /// turns back there.
  bool _stillAtStop((double, double) here) {
    final at = _exact ? _stops[_base].location : null;
    return at != null && _apart(here, _flat(line.first, at)) <= _asWell;
  }

  /// [_run] with one more position on the line.
  ({double from, double m, (double, double) at, int count, bool back}) _goOn(double m, (double, double) here) {
    final r = _run;
    if (r == null) return (from: m, m: m, at: here, count: 1, back: false);
    final moved = _apart(here, r.at);
    if (moved <= _jitter) return r;
    final on = m - r.m;
    final back = on < 0.3 * moved;
    return back || on > _detour * moved + _onLine
        ? (from: m, m: m, at: here, count: 1, back: back)
        : (from: r.from, m: m, at: here, count: r.count + 1, back: false);
  }

  (double, double) _pointAt(double m) {
    for (var i = 1; i < _m.length; i++) {
      if (_m[i] >= m) return (_xs[i], _ys[i]);
    }
    return (_xs.last, _ys.last);
  }

  /// Where [p] is along the line between [min] and [max]; null when it is
  /// not near that part. Where the line comes by more than once: the first.
  double? _along((double, double) p, double min, double max) {
    double? bestM;
    var best = _onLine;
    for (final (m, d) in _places(p, _xs, _ys, _m, min, max)) {
      if (bestM != null && m - bestM > 2 * _onLine) break;
      if (d < best) {
        best = d;
        bestM = m;
      }
    }
    return bestM;
  }

  /// The nearest point of each part of the line that is near [p], as
  /// (metres along, metres away), in order.
  static List<(double, double)> _places((double, double) p, List<double> xs, List<double> ys, List<double> m, [double min = 0, double max = double.infinity]) {
    final (px, py) = p;
    final out = <(double, double)>[];
    (double, double)? best;
    void close() {
      if (best != null) out.add(best!);
      best = null;
    }

    for (var i = 1; i < m.length; i++) {
      final a = m[i - 1], b = m[i];
      if (b <= a || b < min) continue;
      if (a > max) break;
      final dx = xs[i] - xs[i - 1], dy = ys[i] - ys[i - 1];
      final len = b - a;
      final t = (((px - xs[i - 1]) * dx + (py - ys[i - 1]) * dy) / (len * len)).clamp(math.max(0.0, (min - a) / len), math.min(1.0, (max - a) / len)).toDouble();
      final d = _hypot(px - xs[i - 1] - t * dx, py - ys[i - 1] - t * dy);
      if (d > _onLine) {
        close();
        continue;
      }
      if (best == null || d < best!.$2) best = (a + t * len, d);
    }
    close();
    return out;
  }

  /// The stops along the line in their order, and which of them could be at
  /// more than one place: at the last one then (the road back), so that none
  /// counts as passed too early. Null when they do not fit the line.
  static (List<double?>, Set<int>)? _placeStops(List<RoadStop> stops, GeoPoint start, List<double> xs, List<double> ys, List<double> m) {
    final places = [
      for (final s in stops)
        if (s.location == null || s.anyOrder) const <double>[] else [for (final (x, _) in _places(_flat(start, s.location!), xs, ys, m)) x],
    ];
    if (places.every((p) => p.isEmpty)) return null;
    final first = List<double?>.filled(stops.length, null);
    final last = List<double?>.filled(stops.length, null);
    var at = 0.0;
    for (final (i, p) in places.indexed) {
      if (p.isEmpty) continue;
      final fits = p.where((x) => x >= at - 1).firstOrNull;
      if (fits == null) return null;
      first[i] = at = fits;
    }
    at = double.infinity;
    for (var i = stops.length - 1; i >= 0; i--) {
      if (places[i].isEmpty) continue;
      final fits = places[i].where((x) => x <= at + 1).lastOrNull;
      if (fits == null) return null;
      last[i] = at = fits;
    }
    return (last, {for (var i = 0; i < stops.length; i++) if (first[i] != null && last[i]! - first[i]! > _onLine) i});
  }
}

double _hypot(double x, double y) => math.sqrt(x * x + y * y);

double _apart((double, double) a, (double, double) b) => _hypot(a.$1 - b.$1, a.$2 - b.$2);

/// [p] in metres east and north of [o]; flat, fine over some tens of
/// kilometres.
(double, double) _flat(GeoPoint o, GeoPoint p) {
  const m = 111320.0;
  return ((p.lon - o.lon) * m * math.cos(o.lat * math.pi / 180), (p.lat - o.lat) * m);
}
