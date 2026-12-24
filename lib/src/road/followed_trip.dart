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

/// Standing this near to the next stop is an arrival (m).
const _arrivedWithin = 50.0;

/// Coming this near to the next stop counts as having been there (m).
const _touchedWithin = 75.0;

/// Farther than this (m), for [_leaveFixes] positions in a row: left.
const _leftBeyond = 100.0;
const _leaveFixes = 2;

/// Slower than this between two positions (m/s, 5 km/h) is standing.
const _slow = 5 / 3.6;

/// Positions less accurate than this (m) say nothing about a stop.
const _worstAccuracy = 100.0;

/// Two positions farther apart than this say nothing about the way between.
const _longestLeg = 1000.0;
const _longestGap = Duration(minutes: 1);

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

/// The running [trip] as the engine last sent it, moved on with the phone's
/// own [fixes] (oldest first) while the engine cannot be reached
/// (vehicle-app#186): stop states and the bus. The same object when they say
/// nothing new.
///
/// In the order of the stops, never by circles alone, as the engine does for
/// trips without a route line (buspilot-org/server, `itinerary.ts`): only
/// the next stop can be reached. Being near any later one means nothing (a
/// loop, the other side of the road). When in doubt the screen stays at the
/// stop before: a stop shown too long is harmless, one left out is not.
RoadTrip followTrip(RoadTrip trip, List<PhoneFix> fixes) {
  final from = followFrom(trip);
  if (!trip.active || from == null) return trip;
  final stops = [...trip.stops];
  final n = stops.length;
  var base = lastReached(trip);
  var standing = base >= 0 && stops[base].state == StopState.arrived;

  /// When the bus last came near the next stop.
  DateTime? touchedAt;
  var away = 0;
  PhoneFix? prev;
  PhoneFix? latest;

  for (final fix in fixes) {
    if (!fix.time.isAfter(from) || (fix.accuracy ?? 0) > _worstAccuracy) continue;
    final before = prev;
    if (before != null && !fix.time.isAfter(before.time)) continue;
    prev = fix;
    latest = fix;
    final leg = before != null && fix.time.difference(before.time) <= _longestGap && _metres(before.point, fix.point) <= _longestLeg ? before : null;
    final slow = before != null && _metres(before.point, fix.point) / (fix.time.difference(before.time).inMilliseconds / 1000) < _slow;

    double to(int i) {
      final p = i >= 0 && i < n ? stops[i].location : null;
      return p == null ? double.infinity : _metres(fix.point, p);
    }

    bool touches(int i) {
      if (to(i) <= _touchedWithin) return true;
      final p = i < n ? stops[i].location : null;
      return p != null && leg != null && _metresToLeg(p, leg.point, fix.point) <= _touchedWithin;
    }

    void depart(DateTime at) {
      stops[base] = stops[base].at(StopState.departed, at);
      standing = false;
      away = 0;
    }

    void pass(DateTime at) {
      base++;
      stops[base] = stops[base].at(StopState.passed, at);
      touchedAt = null;
      away = 0;
    }

    // Leaving the stop the bus is at, or the next one after coming near it.
    // The last stop is only ever arrived at.
    final anchor = standing ? base : (touchedAt != null && base + 1 < n - 1 ? base + 1 : null);
    away = anchor != null && to(anchor) > _leftBeyond ? away + 1 : 0;
    if (away >= _leaveFixes) {
      if (standing) {
        depart(fix.time);
      } else {
        pass(touchedAt!);
      }
    }

    if (!standing && base + 2 < n) {
      final next = base + 1;
      // Driving past the next stop: nearer to the one after it.
      if (touchedAt != null && to(next + 1) <= _touchedWithin && to(next + 1) < to(next)) {
        pass(touchedAt!);
      } else if (touchedAt == null && !slow && touches(next + 1) && !touches(next) && _beyond(base < 0 ? null : stops[base].location, stops[next].location, fix.point)) {
        // No position was near it (a tunnel): the bus is beyond it on the
        // way from the stop before, and at the one after.
        pass(fix.time);
      }
    }

    final next = base + 1;
    if (next >= n) continue;
    if (touches(next)) touchedAt = fix.time;
    if (slow && to(next) <= _arrivedWithin && (!standing || _moreAt(stops[next], stops[base], fix))) {
      if (standing) depart(fix.time);
      base = next;
      stops[base] = stops[base].at(StopState.arrived, fix.time);
      standing = true;
      touchedAt = null;
      away = 0;
    }
  }
  final last = latest;
  if (last == null) return trip;
  return trip.followed(stops: stops, bus: last.point, heading: last.bearing);
}

/// The bus that stands at [here] is now rather at [next]: nearer to it, or,
/// at the same place (a loop's start and end), once its time has come.
bool _moreAt(RoadStop next, RoadStop here, PhoneFix fix) {
  final a = next.location;
  final b = here.location;
  if (a == null) return false;
  if (b == null) return true;
  if (_metres(a, b) > _touchedWithin) return _metres(fix.point, a) < _metres(fix.point, b);
  final due = next.scheduledArrival ?? next.scheduledDeparture ?? here.scheduledDeparture;
  return due != null && !fix.time.isBefore(due);
}

/// [p] in metres east and north of [o]; flat, fine over a few kilometres.
(double, double) _from(GeoPoint o, GeoPoint p) {
  const m = 111320.0;
  return ((p.lon - o.lon) * m * math.cos(o.lat * math.pi / 180), (p.lat - o.lat) * m);
}

double _metres(GeoPoint a, GeoPoint b) {
  final (x, y) = _from(a, b);
  return math.sqrt(x * x + y * y);
}

/// Metres from [p] to the straight way [a]–[b].
double _metresToLeg(GeoPoint p, GeoPoint a, GeoPoint b) {
  final (ax, ay) = _from(p, a);
  final (bx, by) = _from(p, b);
  final dx = bx - ax, dy = by - ay;
  final len2 = dx * dx + dy * dy;
  final t = len2 == 0 ? 0.0 : ((-ax * dx - ay * dy) / len2).clamp(0.0, 1.0);
  final x = ax + t * dx, y = ay + t * dy;
  return math.sqrt(x * x + y * y);
}

/// [p] is beyond [to] on the way from [from].
bool _beyond(GeoPoint? from, GeoPoint? to, GeoPoint p) {
  if (from == null || to == null) return false;
  final (dx, dy) = _from(from, to);
  final (px, py) = _from(from, p);
  final len2 = dx * dx + dy * dy;
  return len2 > 0 && (px * dx + py * dy) / len2 > 1;
}
