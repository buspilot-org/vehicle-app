import 'dart:math' as math;

import '../map/geo_point.dart';
import 'road_trip.dart';

/// One position of this phone that is not sent yet (vehicle-app#186).
class PhoneFix {
  const PhoneFix({required this.point, required this.time, this.accuracy, this.bearing});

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
}

/// Standing this near to a stop, along the line, is an arrival (m).
const _arrivedWithin = 30.0;

/// This far beyond the stop the bus stood at: left (m).
const _leftBeyond = 30.0;

/// This far beyond a stop without a halt: driven past (m).
const _passedBeyond = 50.0;

/// Farther than this from the line, a position says nothing (m).
const _onLine = 50.0;

/// The bus may be this far behind where it was (GPS), and ahead by what it
/// can drive in the time (108 km/h) and this much more (m).
const _behind = 50.0;
const _fastest = 30.0;
const _ahead = 200.0;

/// Slower than this between two positions (m/s, 5 km/h) is standing.
const _slow = 5 / 3.6;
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
class TripFollower {
  TripFollower._(this.trip, this.line, this._xs, this._ys, this._m) {
    _stopM = _placeStops();
  }

  /// Null when [trip] does not run, or cannot be followed on [line].
  static TripFollower? of(RoadTrip trip, List<GeoPoint>? line) {
    if (!trip.active || followFrom(trip) == null || line == null || line.length < 2) return null;
    final o = line.first;
    final xs = <double>[], ys = <double>[], m = <double>[];
    for (final p in line) {
      final (x, y) = _flat(o, p);
      m.add(m.isEmpty ? 0 : m.last + _hypot(x - xs.last, y - ys.last));
      xs.add(x);
      ys.add(y);
    }
    return m.last > 0 ? TripFollower._(trip, line, xs, ys, m) : null;
  }

  final RoadTrip trip;
  final List<GeoPoint> line;

  /// The line in metres east and north of its start, and along it.
  final List<double> _xs, _ys, _m;

  /// Where each stop is along the line; null: not known.
  late final List<double?> _stopM;

  /// [trip] after [fixes] (oldest first), and whether they say where the bus
  /// is [now]. The same trip when they say nothing.
  ({RoadTrip trip, bool current}) after(List<PhoneFix> fixes, DateTime now) {
    final from = followFrom(trip)!;
    final stops = [...trip.stops];
    var base = lastReached(trip);
    var standing = base >= 0 && stops[base].state == StopState.arrived;

    // How far the bus is for sure: two positions in a row say so.
    var progress = 0.0;
    for (var i = base; i >= 0; i--) {
      final m = _stopM[i];
      if (m != null) {
        progress = m;
        break;
      }
    }
    var sureAt = from;
    double? before;
    PhoneFix? prev;
    var slow = false;

    void reach(int to, StopState state, DateTime at) {
      if (standing) stops[base] = stops[base].at(StopState.departed, at);
      for (var i = base + 1; i < to; i++) {
        stops[i] = stops[i].at(StopState.passed, at);
      }
      stops[to] = stops[to].at(state, at);
      base = to;
      standing = state == StopState.arrived;
    }

    for (final fix in fixes) {
      if (!fix.time.isAfter(prev?.time ?? from) || (fix.accuracy ?? 0) > _worstAccuracy) continue;
      final seconds = fix.time.difference(sureAt).inMilliseconds / 1000;
      final m = _along(fix.point, progress - _behind, progress + _ahead + _fastest * seconds);
      if (m == null) continue;
      final last = prev;
      slow = last != null &&
          fix.time.difference(last.time) <= _longestGap &&
          _metres(last.point, fix.point) / (fix.time.difference(last.time).inMilliseconds / 1000) < _slow;
      prev = fix;
      final sure = before == null ? null : math.min(before, m);
      before = m;
      if (sure == null) continue;
      if (sure >= progress - _behind) sureAt = fix.time;
      progress = math.max(progress, sure);

      if (standing && (_stopM[base] ?? double.infinity) + _leftBeyond < progress) {
        stops[base] = stops[base].at(StopState.departed, fix.time);
        standing = false;
      }
      // The last stop is only ever arrived at.
      for (var i = base + 1; i < stops.length - 1; i++) {
        final at = _stopM[i];
        if (at != null && at + _passedBeyond < progress) reach(i, StopState.passed, fix.time);
      }
      if (!slow) continue;
      int? here;
      for (var i = base + 1; i < stops.length; i++) {
        final at = _stopM[i];
        if (at == null || (at - m).abs() > _arrivedWithin || (at - sure).abs() > _arrivedWithin) continue;
        if (here == null || (at - m).abs() < (_stopM[here]! - m).abs()) here = i;
      }
      // At the stop it stands at, only once the next one is nearer.
      final now = standing ? _stopM[base] : null;
      if (here != null && (now == null || (_stopM[here]! - m).abs() < (now - m).abs())) reach(here, StopState.arrived, fix.time);
    }
    final last = prev;
    if (last == null) return (trip: trip, current: false);
    final current = now.difference(last.time) <= (slow ? _currentStanding : _currentFor);
    return (trip: trip.followed(stops: stops, bus: current ? last.point : null, heading: current ? last.bearing : null, stale: trip.stale && !current), current: current);
  }

  /// Where [p] is along the line between [min] and [max]; null when it is
  /// not near that part. Where the line comes by more than once: the first.
  double? _along(GeoPoint p, double min, double max) {
    double? bestM;
    var best = _onLine;
    for (final (m, d) in _near(p, _onLine, min, max)) {
      if (bestM != null && m - bestM > 2 * _onLine) break;
      if (d < best) {
        best = d;
        bestM = m;
      }
    }
    return bestM;
  }

  /// The nearest point of each part of the line within [within] metres of
  /// [p], as (metres along, metres away), in order.
  List<(double, double)> _near(GeoPoint p, double within, [double min = 0, double max = double.infinity]) {
    final (px, py) = _flat(line.first, p);
    final out = <(double, double)>[];
    (double, double)? best;
    void close() {
      if (best != null) out.add(best!);
      best = null;
    }

    for (var i = 1; i < _m.length; i++) {
      final a = _m[i - 1], b = _m[i];
      if (b <= a || b < min) continue;
      if (a > max) break;
      final dx = _xs[i] - _xs[i - 1], dy = _ys[i] - _ys[i - 1];
      final len = b - a;
      final t = (((px - _xs[i - 1]) * dx + (py - _ys[i - 1]) * dy) / (len * len)).clamp(math.max(0.0, (min - a) / len), math.min(1.0, (max - a) / len)).toDouble();
      final d = _hypot(px - _xs[i - 1] - t * dx, py - _ys[i - 1] - t * dy);
      if (d > within) {
        close();
        continue;
      }
      if (best == null || d < best!.$2) best = (a + t * len, d);
    }
    close();
    return out;
  }

  /// The stops along the line, in their order and as near to it as possible.
  /// Where the line comes by a stop more than once about as near (out and
  /// back on one road), the last time that fits the order.
  List<double?> _placeStops() {
    final n = trip.stops.length;
    final places = [
      for (final s in trip.stops) s.location == null ? const <(double, double)>[] : _near(s.location!, _onLine),
    ];
    final known = [for (var i = 0; i < n; i++) if (places[i].isNotEmpty) i];
    // costs[k][c]: the least sum of steps away up to stop known[k] at its
    // place c, and the place of the stop before it for that.
    final costs = <List<(int, int)?>>[];
    for (final (k, i) in known.indexed) {
      costs.add([
        for (final (m, d) in places[i])
          () {
            final step = d ~/ 15;
            if (k == 0) return (step, -1);
            (int, int)? best;
            for (final (c, (before, _)) in places[known[k - 1]].indexed) {
              final cost = costs[k - 1][c];
              if (cost == null || before > m + 1) continue;
              if (best == null || cost.$1 + step <= best.$1) best = (cost.$1 + step, c);
            }
            return best;
          }(),
      ]);
    }
    final out = List<double?>.filled(n, null);
    if (known.isEmpty) return out;
    var at = -1;
    int? least;
    for (final (c, cost) in costs.last.indexed) {
      if (cost != null && (least == null || cost.$1 <= least)) {
        least = cost.$1;
        at = c;
      }
    }
    // The stops do not fit the line in their order: none is placed.
    if (at < 0) return out;
    for (var k = known.length - 1; k >= 0; k--) {
      out[known[k]] = places[known[k]][at].$1;
      at = costs[k][at]!.$2;
    }
    return out;
  }
}

double _hypot(double x, double y) => math.sqrt(x * x + y * y);

/// [p] in metres east and north of [o]; flat, fine over some tens of
/// kilometres.
(double, double) _flat(GeoPoint o, GeoPoint p) {
  const m = 111320.0;
  return ((p.lon - o.lon) * m * math.cos(o.lat * math.pi / 180), (p.lat - o.lat) * m);
}

double _metres(GeoPoint a, GeoPoint b) {
  final (x, y) = _flat(a, b);
  return _hypot(x, y);
}
