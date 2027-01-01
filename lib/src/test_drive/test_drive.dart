import 'dart:async';

import 'package:flutter/foundation.dart';

import '../check/system_check.dart';
import '../map/geo_point.dart';
import '../road/followed_trip.dart';
import '../road/road_api.dart';
import '../road/road_trip.dart';
import 'drive_fix.dart';
import 'recorded_drive.dart';

/// A recorded drive as a trip, driven again or played (vehicle-app#259).
///
/// It stands in for the engine: the phone works out the stops from its own
/// positions ([TripFollower]), so every screen that shows a trip shows this
/// one. Nothing leaves the phone. Notifies with each position.
class TestDrive extends ChangeNotifier implements RoadApi {
  /// Drives [drive] again, with the phone's own [positions].
  TestDrive.driven(this.drive, Stream<DriveFix> positions, {DateTime Function()? clock}) : _clock = clock ?? DateTime.now, plays = false {
    _sub = positions.listen(_add, onError: (Object e) => debugPrint('test drive: $e'));
    _movedAt = _clock();
    _timer = Timer.periodic(const Duration(minutes: 1), (_) => _lookIfForgotten());
  }

  /// Plays [drive] by itself, at the pace it was driven, without long waits.
  /// With [underWay], the bus has just left the first stop.
  TestDrive.played(this.drive, {DateTime Function()? clock, bool underWay = false}) : _clock = clock ?? DateTime.now, plays = true {
    _add(_playedAt(Duration.zero, ago: underWay ? _before : Duration.zero));
    if (underWay) _playToTheStart();
    _timer = Timer.periodic(_step, (_) => _playOn());
  }

  final RecordedDrive drive;
  final bool plays;
  final DateTime Function() _clock;
  StreamSubscription<DriveFix>? _sub;
  Timer? _timer;

  String get tripId => 'test-${drive.id}';

  /// This near to the first stop, the bus is there; this far from it, it has
  /// left (m).
  static const _atStart = 40.0;
  static const _leftStart = 60.0;

  /// Farther than this from the line for [_offAfter] is off the route (m).
  static const _offLine = 60.0;
  static const _offAfter = Duration(seconds: 5);

  /// As the engine: no position for this long, and the trip is stale.
  static const _staleAfter = Duration(minutes: 2);

  /// Not moved for this long, a driven test is forgotten: the phone's position
  /// is not used on and on.
  static const forgottenAfter = Duration(minutes: 30);
  static const _movedBy = 50.0;
  late DateTime _movedAt;
  GeoPoint? _movedFrom;

  bool get forgotten => _forgotten;
  bool _forgotten = false;

  void _lookIfForgotten() {
    if (_forgotten || _clock().difference(_movedAt) < forgottenAfter) return;
    _forgotten = true;
    unawaited(_sub?.cancel());
    _timer?.cancel();
    notifyListeners();
  }

  DriveFix? _last;
  DateTime? _atStartSince;
  DateTime? _startedAt;
  TripFollower? _follower;
  final List<PhoneFix> _fixes = [];
  RoadTrip? _followed;

  /// Since when the bus has been away from the line.
  DateTime? _offSince;

  /// The bus drives now, as far as the phone can tell: nothing to tap then.
  bool get drives {
    final last = _last;
    return !plays && last != null && _clock().difference(last.time).abs() < fixFresh && (last.speedKmh ?? 0) >= standingKmh;
  }

  /// The bus is at the last stop.
  bool get finished => _followed?.stops.last.reached ?? false;

  void _add(DriveFix fix) {
    if ((fix.accuracy ?? 0) > 50) return;
    _last = fix;
    if (!plays && (_movedFrom == null || metresApart(_movedFrom!, fix.point) > _movedBy)) {
      _movedFrom = fix.point;
      _movedAt = _clock();
    }
    if (_startedAt == null) _waitForStart(fix);
    if (_startedAt != null) _follow(fix);
    notifyListeners();
  }

  /// Until the bus leaves the first stop.
  void _waitForStart(DriveFix fix) {
    final away = metresApart(fix.point, drive.points.first);
    final since = _atStartSince;
    if (since == null) {
      if (away <= _atStart) _atStartSince = fix.time;
      return;
    }
    if (away <= _leftStart) {
      // The way out of the stop is followed from here.
      _fixes.add(fix.asPhoneFix);
      if (_fixes.length > 60) _fixes.removeAt(0);
      return;
    }
    _startedAt = fix.time;
    _follower = TripFollower.of(_trip(), drive.points, stopPoints: [for (final s in drive.stops) s.index]);
  }

  void _follow(DriveFix fix) {
    _fixes.add(fix.asPhoneFix);
    _followed = _follower?.follow(_fixes, _clock()).trip;
    if (metresFromLine(fix.point, drive.points) > _offLine) {
      _offSince ??= fix.time;
    } else {
      _offSince = null;
    }
  }

  bool get _offRoute {
    final since = _offSince;
    return since != null && _last!.time.difference(since) >= _offAfter;
  }

  /// The trip now, as the engine would send it.
  RoadTrip _trip() {
    final last = _last;
    final running = _startedAt != null;
    final stale = running && !plays && (last == null || _clock().difference(last.time).abs() > _staleAfter);
    final seen = running && !stale && !_offRoute;
    return RoadTrip(
      id: tripId,
      status: running ? 'active' : 'planned',
      stops: _stops(),
      name: drive.name,
      stale: stale,
      offRoute: running && _offRoute,
      startedAt: _startedAt,
      atStartStop: !running && _atStartSince != null,
      atStartStopSince: _atStartSince,
      bus: seen ? last?.point : null,
      heading: seen ? last?.bearing : null,
    );
  }

  /// The stops as reached so far. The recorded times are the plan, from the
  /// moment the bus leaves; there are no departures to wait for.
  List<RoadStop> _stops() {
    final started = _startedAt;
    // The next point is the first one after the wait at the first stop.
    final first = _planned(1);
    final reached = _followed?.stops;
    var late = Duration.zero;
    final stops = <RoadStop>[];
    for (final (i, s) in drive.stops.indexed) {
      final plan = i == 0 ? started : started?.add(_planned(s.index) - first);
      final known = reached?[i];
      if (known != null && known.reached) {
        final at = known.arrivedAt ?? known.passedAt ?? known.departedAt;
        if (at != null && plan != null && i > 0) late = at.difference(plan);
      }
      stops.add(
        RoadStop(
          sequence: i + 1,
          name: s.name,
          location: drive.points[s.index],
          scheduledArrival: i == 0 ? null : plan,
          eta: known?.reached ?? true ? null : plan?.add(late),
          state: known?.state ?? (i == 0 && _atStartSince != null ? StopState.arrived : StopState.upcoming),
          arrivedAt: known?.arrivedAt ?? (i == 0 ? _atStartSince : null),
          departedAt: known?.departedAt,
          passedAt: known?.passedAt,
        ),
      );
    }
    return stops;
  }

  Duration _planned(int point) => plays ? _playTimes[point] : drive.times[point];

  @override
  Future<EngineCheck> check(String vehicleId, String language) async => EngineCheck(
    followed: true,
    positionStatus: _last == null ? 'none' : 'received',
    tripStatus: _startedAt == null ? 'due' : 'running',
    tripInstanceId: tripId,
  );

  @override
  Future<RoadTrip?> trip(String tripInstanceId) async => tripInstanceId == tripId ? _trip() : null;

  @override
  Future<List<GeoPoint>> line(String tripInstanceId) async => tripInstanceId == tripId ? drive.points : const [];

  // Playing.

  static const _step = Duration(seconds: 1);

  /// No wait takes longer than this when played, and the bus waits this long
  /// at the first stop.
  static const _longestWait = Duration(seconds: 10);
  static const _waitAtStart = Duration(seconds: 5);

  /// When the played bus is at each point, since it left.
  late final List<Duration> _playTimes = _withoutWaits();
  Duration _played = Duration.zero;
  int _at = 0;

  List<Duration> _withoutWaits() {
    final stops = {for (final s in drive.stops.skip(1)) s.index};
    final out = [Duration.zero];
    for (var i = 1; i < drive.points.length; i++) {
      var t = drive.times[i] - drive.times[i - 1];
      final metres = metresApart(drive.points[i - 1], drive.points[i]);
      final slow = t.inMilliseconds == 0 || metres / (t.inMilliseconds / 1000) * 3.6 < standingKmh;
      if (slow && t > _longestWait) t = _longestWait;
      // [_waitAtStart] is enough at the first stop.
      if (i == 1 && slow) t = _step;
      // Marked stops are stood at, also by a drive that hardly did.
      if (stops.contains(i - 1) && t < _longestWait) t = _longestWait;
      out.add(out.last + t);
    }
    return out;
  }

  /// Goes on by ticks, not by the clock: a phone that slept plays on where
  /// it was.
  void _playOn() {
    _played += _step;
    _add(_playedAt(_played - _waitAtStart));
    if (finished) _timer?.cancel();
  }

  /// The first metres at once, as if driven in the last [_before].
  static const _before = Duration(seconds: 50);

  void _playToTheStart() {
    _played = _waitAtStart;
    for (var t = _step; _followed?.stops.first.departedAt == null && t < _before; t += _step) {
      _played += _step;
      _add(_playedAt(_played - _waitAtStart, ago: _before - t));
    }
  }

  DriveFix _playedAt(Duration t, {Duration ago = Duration.zero}) {
    final points = drive.points;
    while (_at < points.length - 2 && _playTimes[_at + 1] <= t) {
      _at++;
    }
    final a = points[_at], b = points[_at + 1];
    final from = _playTimes[_at], took = _playTimes[_at + 1] - from;
    final metres = metresApart(a, b);
    // A piece with a wait in it: stands first, then drives on.
    final seconds = took.inMilliseconds / 1000;
    final waits = metres / 5 < seconds && metres < 50 ? seconds - metres / 5 : 0.0;
    final gone = (t - from).inMilliseconds / 1000 - waits;
    final drives = seconds - waits;
    final share = drives <= 0 ? (gone >= 0 ? 1.0 : 0.0) : (gone / drives).clamp(0.0, 1.0);
    return DriveFix(
      point: GeoPoint(a.lat + (b.lat - a.lat) * share, a.lon + (b.lon - a.lon) * share),
      time: _clock().subtract(ago),
      accuracy: 5,
      bearing: metres < 1 ? _last?.bearing : bearingTo(a, b),
    );
  }

  @override
  void dispose() {
    unawaited(_sub?.cancel());
    _timer?.cancel();
    super.dispose();
  }
}
