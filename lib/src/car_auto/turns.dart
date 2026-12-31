import 'dart:math' as math;

/// Which way the bus turns.
enum TurnKind { left, right, sharpLeft, sharpRight, around }

/// A turn on a trip's line: [at] metres from its start.
typedef Turn = ({double at, TurnKind kind});

/// The turns along a line, from its shape alone (vehicle-app#256): it does
/// not know the roads, so it cannot see a junction. A turn is where the
/// direction changes much within a few metres; a bend of the road does so
/// over a longer way. A bend as tight as a street corner counts as a turn.
///
/// [xy] in metres, east and north; [at] the way to each point. None for a
/// line with few points for its length: too rough to say anything.
List<Turn> turnsOf(List<(double, double)> xy, List<double> at) {
  if (xy.length < 3 || at.last / (xy.length - 1) > _roughOver) return const [];
  final path = _Path.calm(xy, at);
  final around = _around(path);
  final found = <Turn>[for (final a in around) (at: a, kind: TurnKind.around)];
  // Where the line turns back it lies beside itself: each side on its own.
  final ends = [0.0, ...around, at.last];
  for (var i = 1; i < ends.length; i++) {
    found.addAll(_corners(path.part(ends[i - 1], ends[i])).where((t) => !around.any((a) => (a - t.at).abs() < _aroundPart)));
  }
  found.sort((a, b) => a.at.compareTo(b.at));
  for (var i = 0; i + 1 < found.length;) {
    _sidestep(path, found[i], found[i + 1]) ? found.removeRange(i, i + 2) : i++;
  }
  return found;
}

List<Turn> _corners(_Path path) {
  final found = <Turn>[];
  // The change of direction at every step, from just before to just after.
  final changes = <(double, double)>[
    for (var s = path.from + _step; s < path.to; s += _step)
      (s, _apart(path.direction(s + _near, s + _far), path.direction(s - _far, s - _near))),
  ];
  for (var i = 0; i < changes.length; i++) {
    if (changes[i].$2.abs() < _least) continue;
    final right = changes[i].$2 > 0;
    var end = i;
    while (end + 1 < changes.length && changes[end + 1].$2.abs() >= _still && (changes[end + 1].$2 > 0) == right) {
      end++;
    }
    final piece = changes.sublist(i, end + 1);
    i = end;
    final first = piece.first.$1, last = piece.last.$1;
    Turn turn(double at, {bool sharp = false}) =>
        (at: at.clamp(path.from, path.to), kind: right ? (sharp ? TurnKind.sharpRight : TurnKind.right) : (sharp ? TurnKind.sharpLeft : TurnKind.left));

    // How much of it is done where, to tell one corner from two.
    final done = <(double, double)>[(first - _far, 0)];
    var before = path.direction(first - _far - 3, first - _far + 3);
    for (var s = first - _far + 1; s <= last + _far; s++) {
      final now = path.direction(s - 3, s + 3);
      done.add((s, done.last.$2 + _apart(now, before) * (right ? 1 : -1)));
      before = now;
    }
    final whole = done.last.$2;
    double where(double part) => done.firstWhere((d) => d.$2 >= whole * part).$1;

    final apart = where(0.75) - where(0.25);

    if (whole > _round) {
      // Round something, as at a station: it counts from where it begins.
      found.add(turn(where(0.1)));
    } else if (whole > _enoughForTwo && apart > _two && where(0.6) - where(0.4) > apart * 0.55) {
      // Straight in the middle: two corners, not one wide one.
      found
        ..add(turn(where(0.25)))
        ..add(turn(where(0.75)));
    } else {
      final most = piece.fold(0.0, (m, c) => math.max(m, c.$2.abs()));
      final top = [for (final c in piece) if (c.$2.abs() > most - 3) c.$1];
      found.add(turn((top.first + top.last) / 2, sharp: whole > _sharp && apart < _wide));
    }
  }
  return found;
}

/// Out to one side and back at once, a few metres: a bus bay, or a GPS that
/// wandered while the drive was recorded.
bool _sidestep(_Path path, Turn a, Turn b) {
  const left = {TurnKind.left, TurnKind.sharpLeft}, right = {TurnKind.right, TurnKind.sharpRight};
  if (!(left.contains(a.kind) && right.contains(b.kind)) && !(right.contains(a.kind) && left.contains(b.kind))) return false;
  if (b.at - a.at > 40) return false;
  final before = path.direction(a.at - 40, a.at - 12), after = path.direction(b.at + 12, b.at + 40);
  if (_apart(before, after).abs() > 30) return false;
  final (ax, ay) = path.place(a.at - 12);
  final (bx, by) = path.place(b.at + 12);
  final r = before * math.pi / 180;
  return ((bx - ax) * math.cos(r) - (by - ay) * math.sin(r)).abs() < _laneWide;
}

/// Where the line goes back the way it came: on the same road, or a few
/// metres beside it.
List<double> _around(_Path path) {
  final found = <double>[];
  // Near for a short way in and out, far for a wide turn.
  for (final (side, skip, wide) in const [(12.0, 2.0, 3.5), (40.0, 15.0, 15.0)]) {
    double? best;
    var nearest = double.infinity;
    void keep() {
      final b = best;
      if (b != null && !found.any((f) => (f - b).abs() < side)) found.add(b);
      best = null;
      nearest = double.infinity;
    }

    for (var s = side; s <= path.to - side; s += 1) {
      final apart = _distance(path.place(s - side), path.place(s + side));
      final back = _apart(path.direction(s + skip, s + side), path.direction(s - side, s - skip)).abs();
      // Not round a small island, where the line meets itself too.
      final half = _distance(path.place(s - side / 2), path.place(s + side / 2));
      if (apart < wide && half < wide + 2 && back > 150) {
        if (apart < nearest) {
          nearest = apart;
          best = s;
        }
      } else {
        keep();
      }
    }
    keep();
  }
  return found..sort();
}

/// A turn changes the direction by at least this (degrees).
const _least = 45.0;

/// It goes on until the change is less than this: a round one has no gaps.
const _still = 30.0;
const _sharp = 125.0;

/// Half of it over a longer way than this is a loop, not a sharp corner (m).
const _wide = 25.0;

/// More than this is going round something (degrees).
const _round = 225.0;

/// The direction before and after is taken from this near to this far (m).
const _near = 4.0, _far = 20.0;
const _step = 2.0;

/// A change this large (degrees), its halves this far apart (m), can be two
/// corners.
const _enoughForTwo = 100.0, _two = 10.0;

/// A step to the side of less than this stays on the road (m).
const _laneWide = 7.0;

/// Corners this near to where the line turns back belong to that (m).
const _aroundPart = 14.0;

/// Points on average farther apart than this do not follow a road (m).
const _roughOver = 300.0;

/// How far a point may lie beside the line to be left out: GPS wanders (m).
const _wander = 1.5;

double _distance((double, double) a, (double, double) b) => math.sqrt(math.pow(a.$1 - b.$1, 2) + math.pow(a.$2 - b.$2, 2));

/// From direction [b] to [a]: right is positive.
double _apart(double a, double b) => (a - b + 540) % 360 - 180;

/// A line, or the [part] of it between two places; beyond its ends it goes
/// straight on.
class _Path {
  _Path._(this.xy, this.at, this.from, this.to);

  /// Without the points that only wander about the way (Douglas-Peucker).
  factory _Path.calm(List<(double, double)> xy, List<double> at) {
    final keep = <int>{0, xy.length - 1};
    final open = [(0, xy.length - 1)];
    while (open.isNotEmpty) {
      final (a, b) = open.removeLast();
      var far = _wander, which = -1;
      for (var i = a + 1; i < b; i++) {
        final off = _beside(xy[i], xy[a], xy[b]);
        if (off > far) (far, which) = (off, i);
      }
      if (which < 0) continue;
      keep.add(which);
      open
        ..add((a, which))
        ..add((which, b));
    }
    final order = keep.toList()..sort();
    // The way as on the whole line, for places on it to stay the same.
    return _Path._([for (final i in order) xy[i]], [for (final i in order) at[i]], 0, at.last);
  }

  final List<(double, double)> xy;
  final List<double> at;
  final double from, to;

  _Path part(double from, double to) => _Path._(xy, at, from, to);

  (double, double) place(double s) {
    if (s < from || s > to) {
      final end = s < from ? from : to;
      final inside = s < from ? math.min(from + 10, to) : math.max(to - 10, from);
      final (ex, ey) = _on(end);
      final (ix, iy) = _on(inside);
      final t = inside == end ? 0 : (s - end) / (inside - end);
      return (ex + t * (ix - ex), ey + t * (iy - ey));
    }
    return _on(s);
  }

  (double, double) _on(double s) {
    var low = 1, high = at.length - 1;
    while (low < high) {
      final mid = (low + high) >> 1;
      at[mid] < s ? low = mid + 1 : high = mid;
    }
    final piece = at[low] - at[low - 1];
    if (piece == 0) return xy[low];
    final t = ((s - at[low - 1]) / piece).clamp(0.0, 1.0);
    final (ax, ay) = xy[low - 1];
    final (bx, by) = xy[low];
    return (ax + t * (bx - ax), ay + t * (by - ay));
  }

  double direction(double from, double to) {
    final (ax, ay) = place(from);
    final (bx, by) = place(to);
    return math.atan2(bx - ax, by - ay) * 180 / math.pi;
  }

  static double _beside((double, double) p, (double, double) a, (double, double) b) {
    final dx = b.$1 - a.$1, dy = b.$2 - a.$2, l = dx * dx + dy * dy;
    final t = l == 0 ? 0.0 : (((p.$1 - a.$1) * dx + (p.$2 - a.$2) * dy) / l).clamp(0.0, 1.0);
    return _distance(p, (a.$1 + t * dx, a.$2 + t * dy));
  }
}
