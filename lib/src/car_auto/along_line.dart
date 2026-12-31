import 'dart:math' as math;

import '../map/geo_point.dart';

/// How far it is along a trip's line, for "340 m to the next stop" on the
/// car's screen (vehicle-app#255). A flat projection: fine for a bus route.
class AlongLine {
  /// [stops] in the order the bus takes them; null: no place known.
  AlongLine(this.line, List<GeoPoint?> stops) {
    final kx = _m * math.cos(line.first.lat * math.pi / 180);
    _xy = [for (final p in line) ((p.lon - line.first.lon) * kx, (p.lat - line.first.lat) * _m)];
    _kx = kx;
    _at = [0];
    for (var i = 1; i < _xy.length; i++) {
      _at.add(_at.last + _apart(_xy[i - 1], _xy[i]));
    }
    // Each stop after the one before it: a road driven both ways passes a
    // stop's place twice.
    var from = 0.0;
    for (final s in stops) {
      final at = s == null ? null : _first(_flat(s), from);
      _stops.add(at);
      if (at != null) from = at;
    }
  }

  final List<GeoPoint> line;
  late final List<(double, double)> _xy;
  late final List<double> _at;
  late final double _kx;
  final List<double?> _stops = [];

  static const _m = 111320.0;

  /// Farther from the line than this is not on it (m).
  static const _near = 60.0;

  (double, double) _flat(GeoPoint p) => ((p.lon - line.first.lon) * _kx, (p.lat - line.first.lat) * _m);
  static double _apart((double, double) a, (double, double) b) => math.sqrt(math.pow(a.$1 - b.$1, 2) + math.pow(a.$2 - b.$2, 2));

  /// Every piece of the line between [min] and [max]: the nearest place on it
  /// and how far off that is.
  Iterable<(double, double)> _places((double, double) p, double min, double max) sync* {
    for (var i = 1; i < _xy.length; i++) {
      if (_at[i] < min || _at[i - 1] > max) continue;
      final (ax, ay) = _xy[i - 1];
      final (bx, by) = _xy[i];
      final length = _at[i] - _at[i - 1];
      if (length == 0) continue;
      final t = (((p.$1 - ax) * (bx - ax) + (p.$2 - ay) * (by - ay)) / (length * length)).clamp(
        math.max(0.0, (min - _at[i - 1]) / length),
        math.min(1.0, (max - _at[i - 1]) / length),
      );
      yield (_at[i - 1] + t * length, _apart(p, (ax + t * (bx - ax), ay + t * (by - ay))));
    }
  }

  /// The first time after [from] that the line comes by [p].
  double? _first((double, double) p, double from) {
    (double, double)? best;
    for (final c in _places(p, from, _at.last)) {
      if (c.$2 > _near) {
        if (best != null) break;
        continue;
      }
      if (best == null || c.$2 < best.$2) best = c;
    }
    return best?.$1;
  }

  /// Metres from the bus at [bus] to the stop at [index], which comes next;
  /// null when it cannot be told (off the line, no place for the stop).
  double? toStop(GeoPoint bus, int index) {
    final to = _stops[index];
    if (to == null) return null;
    final before = _stops.take(index).nonNulls.lastOrNull ?? 0;
    (double, double)? best;
    for (final c in _places(_flat(bus), math.max(0, before - _near), to)) {
      if (c.$2 <= _near && (best == null || c.$2 < best.$2)) best = c;
    }
    return best == null ? null : to - best.$1;
  }
}
