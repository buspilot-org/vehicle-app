import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../check/system_check.dart';
import '../device/connection_back.dart';
import '../map/geo_point.dart';
import 'followed_trip.dart';
import 'kept_trip.dart';
import 'road_api.dart';
import 'road_trip.dart';

/// Follows the trip of the shift's vehicle for the on-the-road screen while
/// the app is in front. The screen redraws itself so that the ring moves
/// with the time.
///
/// Light on the engine and on mobile data (vehicle-app#131): while a trip is
/// known, only the trip every [pollInterval] (the engine answers 304 while
/// it is unchanged), and the engine's check every [checkEvery]; without a
/// trip, the check every [idleInterval]. The check also runs at once when
/// the trip ends or goes away, and on [start] unless it ran just now. Failed
/// calls wait longer, until the connection is back (vehicle-app#207).
class RoadController extends ChangeNotifier {
  RoadController({
    required this.api,
    required this.vehicleId,
    this.language = 'ja',
    DateTime Function()? clock,
    this.pollInterval = const Duration(seconds: 15),
    this.idleInterval = const Duration(seconds: 60),
    this.checkEvery = const Duration(minutes: 3),
    this.checkOnStartAfter = const Duration(seconds: 30),
    this.kept,
    this.shiftId,
    this.countPositions,
    this.unsentFixes,
    this.followEvery = const Duration(seconds: 10),
    this.signInNeeded,
    this.positionSent,
    Stream<void>? connectionBack,
    double Function()? random,
  }) : _clock = clock ?? DateTime.now,
       _connectionBack = connectionBack ?? connectionBackEvents(),
       _random = random ?? math.Random().nextDouble {
    positionSent?.addListener(_askSoon);
  }

  final RoadApi api;
  final String vehicleId;

  /// Keeps the last trip on the phone for a start without connection
  /// (vehicle-app#187), for the shift [shiftId]; null: nothing kept.
  final KeptTrips? kept;
  final String? shiftId;

  /// How many positions the phone keeps because they could not be sent yet
  /// (vehicle-app#186); null: not known (a car screen, tests).
  final Future<int?> Function()? countPositions;

  /// That number, counted after each failed call; null while calls go
  /// through.
  int? keptPositions;

  /// This phone's positions after a time that are not sent yet, oldest
  /// first; null: not known, or not this bus's (a car screen, an assistant's
  /// phone, iOS). While the engine cannot be reached they move the trip
  /// shown on ([TripFollower], vehicle-app#186).
  final Future<List<PhoneFix>?> Function(DateTime after)? unsentFixes;

  /// How often they are read then (on the phone only: no mobile data).
  final Duration followEvery;

  /// After the last of them was sent, the engine gets this long to work
  /// them in before its answer counts alone: the next stop shown does not
  /// jump back for a moment when the signal returns.
  static const catchUpFor = Duration(minutes: 1);

  /// An event when a working connection comes up; null: not known here (iOS,
  /// a car screen). Listened to only while polling.
  final Stream<void>? _connectionBack;
  StreamSubscription<void>? _backEvents;

  /// 0 to 1: where in [spreadOver] the call falls.
  final double Function() _random;

  /// When the connection is back, the next call comes within this time, at
  /// random: many phones coming back together do not all call at once.
  static const spreadOver = Duration(seconds: 3);

  /// Notifies when the engine has taken a position of this bus from this
  /// screen (a car screen, vehicle-app#245); null: not known (a phone).
  final Listenable? positionSent;

  /// A trip is shown and the engine has just worked the bus's position in:
  /// asks now instead of at the next poll, so that the stops keep up with
  /// the bus.
  /// After calls that failed for want of a connection, it says once that
  /// there is one again. Not more calls while the engine is in trouble, or with the
  /// app in the background.
  void _askSoon() {
    if (trip == null || _behind || _soon || !(_poll?.isActive ?? false)) return;
    if (_failures > 0) {
      if (_engineTrouble || _refused || _saidBack) return;
      _saidBack = true;
      _connectionIsBack(hint: true);
      return;
    }
    _poll!.cancel();
    unawaited(_cycle(_run));
  }

  /// [_askSoon] brought a call forward since the last one that went through.
  bool _saidBack = false;

  /// Whether the shift has lost its session (`ShiftController.signInNeeded`).
  final bool Function()? signInNeeded;

  /// The last call was refused, and the session is lost: the connection
  /// works, but the trip is not updated. A refusal alone does not say so (a
  /// token that could not be renewed just now).
  bool get signedOut => _refused && (signInNeeded?.call() ?? false);
  bool _refused = false;

  Future<void> _countPositions() async {
    int? n;
    try {
      n = await countPositions?.call();
    } on Object {
      n = null;
    }
    if (!offline || _disposed || n == keptPositions) return;
    keptPositions = n;
    _notify();
  }

  /// A kept trip is shown only this long after the engine sent it (an app
  /// kill or a phone restart on the road), and only until an hour after its
  /// planned end.
  static const keptFor = Duration(hours: 3);
  static const keptAfterEnd = Duration(hours: 1);

  /// The kept copy of a trip that keeps changing (times, position) is
  /// written at most this often; another trip or its line at once.
  static const keepEvery = Duration(minutes: 1);

  /// [trip] is the kept copy from this time (no answer since the app
  /// started); null once the engine answered.
  DateTime? keptAt;

  /// For the names in the engine's check (route, live trip title).
  String language;
  final DateTime Function() _clock;
  final Duration pollInterval;

  /// How often to look for a trip while there is none.
  final Duration idleInterval;

  /// How often the engine's check runs while a trip is followed (the status
  /// dash: location, riders).
  final Duration checkEvery;

  /// [start] runs the check again only when the last one is older
  /// (vehicle-app#132: a quick look at another app costs nothing).
  final Duration checkOnStartAfter;

  /// When the last check answered; null: check on the next call.
  DateTime? _checkedAt;

  DateTime get now => _clock();

  /// The last check; null before the first answer.
  EngineCheck? check;

  /// How often the engine refused the check (401, 403, 404): it cannot
  /// vouch for the shift then, for example after the shift moved to
  /// another bus (vehicle-app#132).
  int checkRefusals = 0;

  /// The running (or due) trip; null when there is none. While the engine
  /// cannot be reached, moved on with the phone's own positions.
  RoadTrip? trip;

  /// [trip] as the engine sent it: what is kept on the phone, and what the
  /// phone's own positions are applied to.
  RoadTrip? _sent;

  /// The phone's own positions since [_sent]'s last stop, read while the
  /// engine cannot be reached; empty: [trip] is [_sent].
  final List<PhoneFix> _fixes = [];
  Timer? _follow;
  bool _reading = false;

  /// Since when the last of [_fixes] was still waiting to be sent each time
  /// it was read again; null: they go out.
  DateTime? _stuckSince;

  /// Since when none of [_fixes] waits to be sent any more.
  DateTime? _allSentAt;

  /// The next stop comes from the phone's own positions, and they say where
  /// the bus is now.
  bool followsPhone = false;
  TripFollower? _follower;

  /// [t] without the open stop the bus was on its way to (vehicle-app#201)
  /// once the engine is away for more than one call: the bus may have turned
  /// to another one.
  RoadTrip? _asKnown(RoadTrip? t) => offline && (_headingLost || keptAt != null) ? t?.withoutHeading : t;

  /// More than one call failed since the last answer. Not [_failures]: that
  /// starts again when the app comes back to the front.
  bool _headingLost = false;

  /// The engine's [t] is the trip now (null: none).
  void _show(RoadTrip? t) {
    if (t == null || !t.active || t.id != _sent?.id) {
      _fixes.clear();
      _stuckSince = null;
    }
    _sent = t;
    trip = _asKnown(t);
    followsPhone = false;
    if (t == null || !t.active || unsentFixes == null) {
      _follower = null;
      return;
    }
    // The line is needed once the signal is gone: loaded while it is there
    // (once per trip).
    _lineWantedFor = t.id;
    if (_fixes.isEmpty) {
      _follower = null;
      return;
    }
    final l = lineFor == t.id ? line : null;
    if (!identical(_follower?.trip, t) || !identical(_follower?.line, l)) _follower = TripFollower.of(t, l);
    final f = _follower?.follow(_fixes, now);
    if (f == null) return;
    trip = _asKnown(f.trip);
    followsPhone = f.current;
  }

  /// Reads the phone's own positions while the engine cannot be reached, and
  /// after that until it has them.
  void _followPhone() {
    if (_disposed || unsentFixes == null || !(_sent?.active ?? false) || !(offline || _fixes.isNotEmpty)) {
      _follow?.cancel();
      _follow = null;
      return;
    }
    if (_polling) _follow ??= Timer.periodic(followEvery, (_) => _readFixes());
    unawaited(_readFixes());
  }

  Future<void> _readFixes() async {
    final t = _sent;
    final from = t == null ? null : followFrom(t);
    if (t == null || from == null || _reading || _disposed) return;
    _reading = true;
    try {
      // The last one again: still there, it is not sent yet.
      final after = _fixes.isEmpty ? from : _fixes.last.time.subtract(const Duration(milliseconds: 1));
      List<PhoneFix>? read;
      try {
        read = await unsentFixes!(after);
      } on Object {
        read = null;
      }
      final now = _sent;
      // Another trip, or none, meanwhile.
      if (_disposed || now == null || now.id != t.id || !now.active) return;
      if (read != null && _fixes.isNotEmpty) _noteSending(read);
      final last = _fixes.lastOrNull?.time ?? from;
      // One dated ahead (a wrong clock) would hide all that follow.
      final latest = this.now.add(const Duration(minutes: 1));
      final fresh = [...?read?.where((f) => f.time.isAfter(last) && !f.time.isAfter(latest))];
      if (offline) {
        _allSentAt = null;
      } else if (_fixes.isEmpty) {
        // The engine is there and nothing was followed: its answer counts.
        return;
      } else if (read == null || read.isEmpty) {
        final since = _allSentAt ??= this.now;
        if ((read != null && _caughtUp(now)) || this.now.difference(since).abs() >= catchUpFor) {
          _fixes.clear();
          _show(now);
          _followPhone();
          _notify();
        }
        return;
      } else {
        _allSentAt = null;
      }
      if (_fixes.isEmpty && fresh.isEmpty) return;
      // Also without new ones: they may no longer say where the bus is now.
      _fixes.addAll(fresh);
      _show(now);
      _notify();
    } finally {
      _reading = false;
    }
  }

  /// [read] starts with the last of [_fixes] while that is not sent yet. Gone
  /// after they were stuck for a while: they go out, so the connection works,
  /// also where Android did not say so (a weak signal it never gave up on).
  /// Not after one that only took a moment, as with a slow engine.
  void _noteSending(List<PhoneFix> read) {
    final waits = read.any((f) => f.time.isAtSameMomentAs(_fixes.last.time));
    final since = _stuckSince;
    if (waits) {
      _stuckSince ??= now;
      return;
    }
    _stuckSince = null;
    if (since != null && now.difference(since).abs() >= followEvery * 2) _connectionIsBack(hint: true);
  }

  /// The engine's [t] says as much about the stops as the trip shown.
  bool _caughtUp(RoadTrip t) {
    final shown = trip;
    if (shown == null) return true;
    final a = lastReached(t);
    final b = lastReached(shown);
    return a > b || (a == b && (a < 0 || t.stops[a].state == shown.stops[a].state || t.stops[a].state != StopState.arrived));
  }

  /// The route line of [lineFor] (vehicle-app#127); empty when the engine
  /// has none. Loaded only for a trip whose map has been shown, once.
  List<GeoPoint>? line;
  String? lineFor;

  /// The trip whose line could not be loaded the last time (the engine
  /// answered, but not with a line): the car screen joins the stops
  /// meanwhile (vehicle-app#152).
  String? lineFailedFor;

  /// The trip whose map has been shown.
  String? _lineWantedFor;
  bool _lineLoading = false;

  /// The map of the trip shown is on screen: load its line if it is not
  /// there yet (again after a failure, at the next poll).
  void wantLine() {
    _lineWantedFor = trip?.id;
    _loadLine();
  }

  /// The line of the trip shown, if loaded.
  List<GeoPoint>? get tripLine => trip != null && lineFor == trip!.id ? line : null;

  Future<void> _loadLine() async {
    final id = trip?.id;
    if (id == null || _lineWantedFor != id || _lineLoading || lineFor == id || _disposed) return;
    _lineLoading = true;
    try {
      final l = await api.line(id);
      if (_disposed) return;
      line = l;
      lineFor = id;
      _notify();
      unawaited(_keep());
    } on Object {
      // No connection: the stops stand in; the next poll tries again.
      if (!_disposed && lineFailedFor != id) {
        lineFailedFor = id;
        _notify();
      }
    } finally {
      _lineLoading = false;
    }
  }

  /// The last call failed (no connection, engine busy): the screen keeps the
  /// last trip and says once that it updates by itself.
  bool offline = false;

  /// The last call failed because the engine answered with an error (busy,
  /// restarting): a connection that comes back changes nothing about that. A
  /// 401 is not one: the token may not have been renewed without signal.
  bool _engineTrouble = false;

  /// The next call is due within [spreadOver].
  bool _soon = false;

  /// The connection came back while a call was running: that call may still
  /// fail, as it began without one.
  bool _backMeanwhile = false;

  /// The same, but only the positions said so.
  bool _hintMeanwhile = false;

  /// Makes the next call within [spreadOver] instead of after the long wait,
  /// once. [hint]: only the positions say so. An engine that hangs (no answer
  /// at all looks like no connection) may still take those now and then, so
  /// the waits after this call stay long.
  void _connectionIsBack({bool hint = false}) {
    if (!_polling || _disposed) return;
    if (_refreshing) {
      if (hint) {
        _hintMeanwhile = true;
      } else {
        _backMeanwhile = true;
      }
      return;
    }
    if (!offline || _engineTrouble) return;
    // Also when a hint has already brought the next call forward.
    if (!hint) _failures = 0;
    if (_soon) return;
    _soon = true;
    // Not between two calls (the running cycle schedules the next one).
    if (_poll?.isActive ?? false) _schedule(_run);
  }

  Timer? _poll;
  bool _refreshing = false;
  bool _disposed = false;

  String? get tripId => trip?.id;

  /// The screen switches to the on-the-road view by itself: the trip runs,
  /// or the bus waits at its first stop.
  bool get autoShow {
    final t = trip;
    return t != null && (t.active || (t.status == 'planned' && t.atStartStop));
  }

  RoadView? get view {
    final t = trip;
    return t == null ? null : RoadView.of(t, now);
  }

  bool get polling => _polling;

  bool _polling = false;

  /// Counts the starts and pauses, so that a call still running from before
  /// a pause schedules nothing.
  int _run = 0;

  /// The bus drives its running trip, as far as the screen can tell: no
  /// buttons that need reading or choosing (ながら運転). Unknown (no view,
  /// no connection, position missing, off route) counts as stopped.
  bool get moving {
    final v = view;
    if (v == null || offline || v.trip.stale || v.trip.offRoute) return false;
    return v.onTheWay && v.trip.active;
  }

  /// During a running trip, the screen cannot tell whether the bus drives:
  /// [moving] says no then, which is right for a screen with big buttons but
  /// not for pages to read or type on (vehicle-app#21).
  bool get movingUnknown {
    final t = trip;
    return t != null && t.active && (offline || t.stale || t.offRoute);
  }

  /// The phone's own positions, read while the engine cannot be reached, say
  /// that the bus drives.
  bool get movesByPhone => movingUnknown && drivesByFixes(_fixes, now);

  /// Trips this phone ended (vehicle-app#125): not shown again, even when a
  /// poll that started before the end still brings them.
  final Set<String> _endedHere = {};

  /// The crew ended [tripInstanceId] from this phone: it goes away now.
  void tripEnded(String tripInstanceId) {
    _endedHere.add(tripInstanceId);
    if (trip?.id == tripInstanceId) {
      _show(null);
      unawaited(_keep());
    }
    _notify();
  }

  /// Starts polling, with a call now (the check too, unless it ran within
  /// [checkOnStartAfter]); nothing when it already polls.
  /// A call still running from before a quick pause makes the first call
  /// of the new run a no-op (see [refresh]); the check then comes with the
  /// next one.
  void start() {
    if (_disposed) return;
    if (_polling) {
      if (!_behind) return;
      // In front again: at the usual pace, from now on.
      pause();
    }
    _polling = true;
    _failures = 0;
    // A call from before the pause: what came back meanwhile went unheard.
    _backMeanwhile = _refreshing;
    final checkedAt = _checkedAt;
    if (checkedAt == null || now.difference(checkedAt) >= checkOnStartAfter) _checkedAt = null;
    if (!_restored) {
      _restored = true;
      unawaited(_restore());
    }
    _backEvents = _connectionBack?.listen((_) => _connectionIsBack(), onError: (Object _) {});
    _cycle(++_run);
  }

  bool _restored = false;

  /// The engine answered since the app started.
  bool _answered = false;

  /// Shows the kept trip until the engine answers: the app started without
  /// connection on the road (an app kill, a phone restart).
  Future<void> _restore() async {
    final store = kept;
    final sid = shiftId;
    if (store == null || sid == null) return;
    final k = await store.load();
    if (k == null || _disposed || _answered || trip != null) return;
    final age = now.difference(k.keptAt);
    if (k.shiftId != sid || k.vehicleId != vehicleId || k.trip.over || age.isNegative || age > keptFor) return;
    final end = k.trip.plannedEnd;
    if (end != null && now.isAfter(end.add(keptAfterEnd))) return;
    _keptTrip = k.trip;
    _keptTripAt = k.keptAt;
    _keptLine = k.line;
    if (k.line != null) {
      line = k.line;
      lineFor = k.trip.id;
    }
    keptAt = k.keptAt;
    offline = true;
    _show(k.trip);
    _notify();
    unawaited(_countPositions());
    _followPhone();
  }

  /// What is kept on the phone now (by identity: a 304 gives the same trip).
  RoadTrip? _keptTrip;
  List<GeoPoint>? _keptLine;
  DateTime? _keptWrittenAt;

  /// When the engine sent [_keptTrip] (kept with it, also when only its line
  /// is added later).
  DateTime? _keptTripAt;
  bool _forgot = false;

  /// Keeps the trip shown (and its line) for a start without connection;
  /// forgets the kept one when there is no trip.
  Future<void> _keep() async {
    final store = kept;
    final sid = shiftId;
    if (store == null || sid == null || _disposed) return;
    final t = _sent;
    if (t == null) {
      if (_keptTrip == null && _forgot) return;
      _keptTrip = null;
      _keptLine = null;
      _keptTripAt = null;
      _forgot = true;
      await store.forget();
      return;
    }
    final l = lineFor == t.id ? line : null;
    if (identical(t, _keptTrip) && identical(l, _keptLine)) return;
    final at = now;
    final written = _keptWrittenAt;
    // A stop reached is kept at once: the phone's own positions carry on
    // from it after a restart without signal, and the ones before it are
    // sent and gone by then.
    final known = _keptTrip;
    final sameTrip = known != null && known.id == t.id && identical(l, _keptLine) && followFrom(known) == followFrom(t);
    if (sameTrip && written != null && at.difference(written).abs() < keepEvery) return;
    // Only the line is new: the trip is still as of when it came.
    final tripAt = identical(t, _keptTrip) ? (_keptTripAt ?? at) : at;
    _keptTrip = t;
    _keptLine = l;
    _keptWrittenAt = at;
    _keptTripAt = tripAt;
    _forgot = false;
    await store.save(sid, vehicleId, tripAt, t, l);
  }

  /// One call, then the next one at the interval that fits; [run] ends it
  /// when the polling was paused (and maybe started again) meanwhile.
  Future<void> _cycle(int run) async {
    await refresh();
    if (run != _run || !_polling || _disposed) return;
    _schedule(run);
  }

  void _schedule(int run) {
    _poll?.cancel();
    _poll = Timer(_soon ? spreadOver * _random() : nextInterval, () => _cycle(run));
  }

  /// Calls that failed in a row (no connection, the engine busy or down;
  /// not a refusal): the poll waits twice, then four times as long
  /// (vehicle-app#135), until a call goes through or the connection is back.
  int _failures = 0;

  /// The wait before the next call.
  Duration get nextInterval => ((trip == null && !_expecting) || _behind ? idleInterval : pollInterval) * (1 << _failures.clamp(0, 2));

  /// The crew just made a trip for this bus (vehicle-app#228): looks now,
  /// and for a minute at the pace of a trip, as the engine learns of it a
  /// moment later.
  Future<void> expectTrip() async {
    _expectedAt = now;
    await refresh();
    if (_polling && !_disposed && (_poll?.isActive ?? false)) _schedule(_run);
  }

  DateTime? _expectedAt;
  bool get _expecting => _expectedAt != null && now.difference(_expectedAt!).abs() < idleInterval;

  /// Behind another app, but the end of the trip must still be seen
  /// (a drive that records a route's line, vehicle-app#228): every
  /// [idleInterval] instead of [pause].
  void followBehind() => _behind = _polling;
  bool _behind = false;

  /// Stops polling (the app went to the background).
  void pause() {
    _polling = false;
    _behind = false;
    _run++;
    _poll?.cancel();
    _poll = null;
    _follow?.cancel();
    _follow = null;
    _backEvents?.cancel();
    _backEvents = null;
    _soon = false;
    _backMeanwhile = false;
    _hintMeanwhile = false;
  }

  Future<void> refresh() async {
    if (_refreshing || _disposed) return;
    _refreshing = true;
    final wasOffline = offline;
    final justBack = _soon;
    _soon = false;
    _backMeanwhile = false;
    _hintMeanwhile = false;
    try {
      final known = trip;
      final checkedAt = _checkedAt;
      // Only a running trip is followed on its own: a planned one may move
      // to another bus or give way to another trip, which only the check
      // tells (and the planned phase is short).
      final checkDue = known == null || !known.active || check == null || checkedAt == null || now.difference(checkedAt).abs() >= checkEvery;
      if (!checkDue) {
        // Only the trip; the check again when it ends or goes away.
        final t = await api.trip(known.id);
        if (_disposed) return;
        // Still running: keep it. Otherwise (over, gone, or back to another
        // status) the check below says what runs now.
        if (t != null && t.active && !_endedHere.contains(t.id)) {
          offline = false;
          _failures = 0;
          _show(t);
          return;
        }
      }
      final c = await api.check(vehicleId, language);
      final id = (c.tripStatus == 'running' || c.tripStatus == 'due') ? c.tripInstanceId : null;
      final t = id == null ? null : await api.trip(id);
      if (_disposed) return;
      check = c;
      _checkedAt = now;
      offline = false;
      _failures = 0;
      _show(t == null || t.over || _endedHere.contains(t.id) ? null : t);
    } on EngineCheckException catch (e) {
      // Not allowed or gone: nothing to show. Anything else (no connection,
      // the engine busy, restarting or down) keeps the last trip, and so
      // does a session the engine refuses: the driver is still on the road
      // (vehicle-app#186).
      _refused = e.status == 401;
      if (_refused) checkRefusals++;
      if (e.status == 403 || e.status == 404) {
        _show(null);
        _checkedAt = null;
        offline = false;
        checkRefusals++;
        // No longer wait: the vehicle may become this phone's again any
        // moment (a shift start, a bus change); the idle pace is slow enough.
        _failures = 0;
      } else {
        offline = true;
        _engineTrouble = e.status != null && e.status != 401;
        // The token ran out without signal: it is renewed any moment now, so
        // the next call comes at the usual pace.
        _failures = justBack && e.status == 401 ? 0 : _failures + 1;
      }
    } on Object {
      // Anything unexpected: as if offline, keep the last trip.
      _failures++;
      offline = true;
      _engineTrouble = true;
      _refused = false;
    } finally {
      _refreshing = false;
      if (offline) {
        if (wasOffline) _headingLost = true;
        trip = _asKnown(trip);
        unawaited(_countPositions());
      } else {
        _headingLost = false;
        _refused = false;
        _saidBack = false;
        keptPositions = null;
      }
      // An answer (a trip, none, or a refusal): no longer the kept copy.
      if (!offline && !_disposed) {
        _answered = true;
        keptAt = null;
        unawaited(_keep());
      }
      if (_backMeanwhile || _hintMeanwhile) _connectionIsBack(hint: !_backMeanwhile);
      _backMeanwhile = false;
      _hintMeanwhile = false;
      _notify();
      _followPhone();
      unawaited(_loadLine());
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    positionSent?.removeListener(_askSoon);
    _disposed = true;
    pause();
    super.dispose();
  }
}
