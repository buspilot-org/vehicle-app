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
/// line that only joins the stops: too rough to say anything.
List<Turn> turnsOf(List<(double, double)> xy, List<double> at) {
  if (xy.length < 3 || at.last / (xy.length - 1) > _roughOver) return const [];
  final path = _Path(xy, at);
  final around = _around(path);
  final found = <Turn>[for (final a in around) (at: a, kind: TurnKind.around)];

  // The change of direction at every step, from just before to just after.
  final changes = <(double, double)>[
    for (var s = _far; s <= at.last - _far; s += _step)
      (s, _apart(path.direction(s + _near, s + _far), path.direction(s - _far, s - _near))),
  ];
  for (var i = 0; i < changes.length; i++) {
    if (changes[i].$2.abs() < _least) continue;
    final right = changes[i].$2 > 0;
    var end = i;
    while (end + 1 < changes.length && changes[end + 1].$2.abs() >= _least && (changes[end + 1].$2 > 0) == right) {
      end++;
    }
    final piece = changes.sublist(i, end + 1);
    i = end;
    final most = piece.fold(0.0, (m, c) => math.max(m, c.$2.abs()));
    final top = [for (final c in piece) if (c.$2.abs() > most - 3) c.$1];
    // All the way round, as at a station: it counts from where it begins.
    final long = piece.last.$1 - piece.first.$1 > _round;
    final where = long ? piece.first.$1 : (top.first + top.last) / 2;
    if (around.any((a) => (a - where).abs() < _aroundNear)) continue;
    // Over the whole corner: a wide one is sharper than its middle shows.
    final whole = long ? most : _apart(path.direction(where + 20, where + 40), path.direction(where - 40, where - 20)).abs();
    final sharp = most > _sharp && whole > _sharp;
    found.add((at: where, kind: right ? (sharp ? TurnKind.sharpRight : TurnKind.right) : (sharp ? TurnKind.sharpLeft : TurnKind.left)));
  }
  found.sort((a, b) => a.at.compareTo(b.at));
  for (var i = 0; i + 1 < found.length;) {
    _sidestep(path, found[i], found[i + 1]) ? found.removeRange(i, i + 2) : i++;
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

/// Where the line goes back the way it came.
List<double> _around(_Path path) {
  final found = <double>[];
  double? best;
  var nearest = double.infinity;
  void keep() {
    if (best != null) found.add(best!);
    best = null;
    nearest = double.infinity;
  }

  for (var s = _aroundNear; s <= path.length - _aroundNear; s += _step) {
    final apart = _distance(path.place(s - _aroundNear), path.place(s + _aroundNear));
    final back = _apart(path.direction(s + 15, s + _aroundNear), path.direction(s - _aroundNear, s - 15)).abs();
    if (apart < _sameRoad && back > 150) {
      if (apart < nearest) {
        nearest = apart;
        best = s;
      }
    } else {
      keep();
    }
  }
  keep();
  return found;
}

/// A turn changes the direction by at least this (degrees).
const _least = 45.0;
const _sharp = 125.0;

/// The direction before and after is taken from this near to this far (m).
const _near = 4.0, _far = 20.0;
const _step = 2.0;

/// Turning for longer than this is going round something (m).
const _round = 50.0;

/// A step to the side of less than this stays on the road (m).
const _laneWide = 7.0;

/// So far from the place where it turns round, the line is beside itself (m).
const _aroundNear = 40.0;
const _sameRoad = 15.0;

/// Points on average farther apart than this do not follow a road (m).
const _roughOver = 300.0;

double _distance((double, double) a, (double, double) b) => math.sqrt(math.pow(a.$1 - b.$1, 2) + math.pow(a.$2 - b.$2, 2));

/// From direction [b] to [a]: right is positive.
double _apart(double a, double b) => (a - b + 540) % 360 - 180;

class _Path {
  _Path(this.xy, this.at);

  final List<(double, double)> xy;
  final List<double> at;

  double get length => at.last;

  (double, double) place(double s) {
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
}
