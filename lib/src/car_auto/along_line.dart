import 'dart:math' as math;

import '../map/geo_point.dart';
import 'turns.dart';

/// How far it is along a trip's line, for "340 m to the next stop" and "right
/// in 120 m" on the car's screen (vehicle-app#255, #256). A flat projection: fine for a bus route.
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
    _placeStops(stops);
    // Drawn from stop to stop, with nothing between: no road to turn on.
    final places = [for (final s in stops) if (s != null) _flat(s)];
    final others = _xy.where((p) => !places.any((s) => _apart(p, s) < 5)).length;
    _onlyStops = others <= stops.length - places.length;
  }

  final List<GeoPoint> line;
  late final List<(double, double)> _xy;
  late final List<double> _at;
  late final double _kx;

  /// Where each stop is on the line: the first and the last place that fit
  /// between the stops before and after it. Null: not on it.
  late final List<(double, double)?> _stops;

  late final bool _onlyStops;
  late final List<Turn> _turns = _onlyStops ? const [] : turnsOf(_xy, _at);

  static const _m = 111320.0;

  /// Farther from the line than this is not on it (m).
  static const _near = 60.0;

  /// Two places on the line farther apart than this are not the same (m).
  static const _apartBy = 100.0;

  /// Of two such places, the nearer one counts only if it is nearer by this:
  /// GPS wanders (m).
  static const _clearly = 25.0;

  /// A turn stays until the bus is this far past its middle (m). So turning
  /// round right at a stop is told after it, not before.
  static const _behind = 5.0;

  /// The bus goes along the line if their directions differ by less (degrees).
  static const _alike = 60.0;

  (double, double) _flat(GeoPoint p) => ((p.lon - line.first.lon) * _kx, (p.lat - line.first.lat) * _m);
  static double _apart((double, double) a, (double, double) b) => math.sqrt(math.pow(a.$1 - b.$1, 2) + math.pow(a.$2 - b.$2, 2));

  /// For every piece of the line between [min] and [max] near [p]: the nearest
  /// place on it, how far off that is, and the piece's direction.
  List<(double, double, double)> _places((double, double) p, double min, double max) {
    final found = <(double, double, double)>[];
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
      final off = _apart(p, (ax + t * (bx - ax), ay + t * (by - ay)));
      if (off <= _near) found.add((_at[i - 1] + t * length, off, math.atan2(bx - ax, by - ay) * 180 / math.pi));
    }
    return found;
  }

  /// A road driven both ways passes a stop's place twice; which time counts
  /// follows from the stops around it, or stays open.
  void _placeStops(List<GeoPoint?> stops) {
    final passes = [
      for (final s in stops) s == null ? const <double>[] : _passes(_places(_flat(s), 0, _at.last)),
    ];
    final first = List<double?>.filled(stops.length, null), last = List<double?>.filled(stops.length, null);
    var at = 0.0;
    for (final (i, p) in passes.indexed) {
      first[i] = p.where((x) => x >= at - 1).firstOrNull;
      at = first[i] ?? at;
    }
    at = double.infinity;
    for (var i = stops.length - 1; i >= 0; i--) {
      last[i] = passes[i].where((x) => x <= at + 1).lastOrNull;
      at = last[i] ?? at;
    }
    _stops = [for (var i = 0; i < stops.length; i++) first[i] == null || last[i] == null ? null : (first[i]!, last[i]!)];
  }

  /// One place for each time the line comes by.
  static List<double> _passes(List<(double, double, double)> places) {
    final best = <(double, double)>[];
    double? before;
    for (final (at, off, _) in places) {
      if (before == null || at - before > _apartBy) {
        best.add((at, off));
      } else if (off < best.last.$2) {
        best.last = (at, off);
      }
      before = at;
    }
    return [for (final b in best) b.$1];
  }

  /// Metres from the bus at [bus], going [heading] degrees, to the stop at
  /// [index], which comes next. Null when it cannot be told for sure: off the
  /// line, or two places on it fit.
  double? toStop(GeoPoint bus, int index, {double? heading}) => ahead(bus, index, heading: heading)?.metres;

  /// The same, with the turns on the way there: how far each is, nearest first.
  ({double metres, List<Turn> turns})? ahead(GeoPoint bus, int index, {double? heading}) {
    final stop = index < 0 || index >= _stops.length ? null : _stops[index];
    if (stop == null || (stop.$2 - stop.$1).abs() > _apartBy) return null;
    final to = stop.$1;
    final before = _stops.take(index).nonNulls.lastOrNull?.$1 ?? 0;
    final all = _places(_flat(bus), math.max(0, before - _near), to);
    final along = heading == null ? all : [for (final c in all) if (_turn(c.$3, heading) < _alike) c];
    final places = along.isEmpty ? all : along;
    if (places.isEmpty) return null;
    final best = places.reduce((a, b) => b.$2 < a.$2 ? b : a);
    if (places.any((c) => (c.$1 - best.$1).abs() > _apartBy && c.$2 < best.$2 + _clearly)) return null;
    return (
      metres: to - best.$1,
      turns: [for (final t in _turns) if (t.at > best.$1 - _behind && t.at < (t.kind == TurnKind.around ? to - _behind : to)) (at: math.max(0, t.at - best.$1), kind: t.kind)],
    );
  }

  static double _turn(double a, double b) => ((a - b + 540) % 360 - 180).abs();
}
