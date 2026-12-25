import 'package:flutter/foundation.dart';

import '../road/road_trip.dart';
import '../shift/shift_api.dart';
import '../shift/shift_tracking.dart';
import 'recording_api.dart';

/// The bus of the shift, for [RecordingDrive].
typedef RecordingShift = ({String shiftId, String operatorId, String? vehicleId, bool tracks});

/// Follows drives that record a route's line (vehicle-app#228): started here
/// or planned in Office, they are trips of the bus like any other. While one
/// runs and this phone sends the bus's positions, it sends them more often
/// ([ShiftTracking.setRecording]).
///
/// What the engine says about the bus's trip decides ([tripSeen]); without an
/// answer (no signal) everything stays as it is.
class RecordingDrive extends ChangeNotifier {
  RecordingDrive({required this.api, required this.tracking, required this.shift, DateTime Function()? clock}) : _clock = clock ?? DateTime.now;

  final RecordingApi api;
  final ShiftTracking tracking;

  /// The shift now; null: none.
  final RecordingShift? Function() shift;
  final DateTime Function() _clock;

  /// How long a drive that was started counts while the engine does not show
  /// it: it learns of a new trip within seconds.
  static const unseenFor = Duration(minutes: 5);

  /// How often [toRecord] is read while the bus has no trip.
  static const readEvery = Duration(minutes: 5);

  /// The patterns without a line; null: not read yet.
  List<RouteToRecord>? toRecord;
  DateTime? _readAt;

  RouteRecording? _current;
  ({String shiftId, String? vehicleId})? _of;

  /// The recording that is the bus's trip now, planned or running.
  RouteRecording? get current => _current != null && _of == _key ? _current : null;

  /// The recording that [trip] is, or null.
  RouteRecording? ofTrip(RoadTrip? trip) => trip != null && current?.tripId == trip.id ? current : null;

  /// Whether the person started [trip] on this phone, or it runs: nothing
  /// left to tap.
  bool started(RoadTrip trip) => trip.active || _startedHere == trip.id || tracking.recording == trip.id;
  String? _startedHere;

  /// A recording that is over, for the thank-you until it is closed.
  RouteRecording? done;

  /// The bus stands at the last stop of the running recording, as the engine
  /// says: it has the whole way.
  bool _atLastStop = false;

  /// What was looked up: trip ID → its recording, null for other trips.
  final Map<String, RouteRecording?> _known = {};
  DateTime? _seenAt;

  ({String shiftId, String? vehicleId})? get _key {
    final s = shift();
    return s == null ? null : (shiftId: s.shiftId, vehicleId: s.vehicleId);
  }

  /// Reads the patterns without a line again.
  Future<List<RouteToRecord>> readToRecord() async {
    final s = shift();
    if (s == null) return const [];
    _readAt = _clock();
    final list = await api.routesToRecord(s.operatorId);
    toRecord = list;
    _notify();
    return list;
  }

  /// Starts the drive for [route] on the shift's bus. From now on the
  /// positions come more often: the way to the first stop does no harm, and
  /// no corner after it is missed.
  Future<void> start(RouteToRecord route) async {
    final s = shift();
    final vehicleId = s?.vehicleId;
    if (s == null || vehicleId == null) throw const ShiftApiException(ShiftApiError.refused);
    final key = _key;
    final tripId = await api.start(patternId: route.patternId, vehicleId: vehicleId);
    if (_key != key) return;
    done = null;
    _known[tripId] = _current = RouteRecording(tripId: tripId, status: RecordingStatus.recording, patternId: route.patternId, route: route.route);
    _of = key;
    _atLastStop = false;
    _startedHere = tripId;
    _seenAt = _clock();
    // Read again before the next one is chosen.
    _readAt = null;
    _notify();
    if (s.tracks) await tracking.setRecording(tripId);
  }

  void dismissDone() {
    done = null;
    _notify();
  }

  ({RoadTrip? trip, bool atLastStop})? _next;
  bool _working = false;

  /// The bus's trip as the engine says now, null when there is none.
  /// [known]: false while it gives no answer.
  Future<void> tripSeen(RoadTrip? trip, {required bool known, bool atLastStop = false}) async {
    if (!known) {
      // The app still looks after it.
      if (tracking.recording != null) await tracking.setRecording(tracking.recording);
      return;
    }
    _next = (trip: trip, atLastStop: atLastStop);
    if (_working) return;
    _working = true;
    try {
      while (_next != null && !_disposed) {
        final n = _next!;
        _next = null;
        try {
          await _follow(n.trip, n.atLastStop);
        } on ShiftApiException {
          // No answer: the next one asks again.
        }
      }
    } finally {
      _working = false;
    }
  }

  Future<void> _follow(RoadTrip? trip, bool atLastStop) async {
    final s = shift();
    final key = _key;
    if (s == null) return;
    if (_of != key) {
      // Another shift or bus. After an app start (nothing followed yet) the
      // drive kept on the phone is this shift's: a new one forgets it.
      if (_of != null) await _set(null);
      if (_of != null || _current == null) _forget();
      _of = key;
    }
    final before = _current?.tripId ?? tracking.recording;
    if (trip == null || trip.id != before) {
      if (before != null && !await _over(before, trip, key)) return;
      if (_key != key) return;
    }
    if (trip == null) {
      final at = _readAt;
      if (s.vehicleId != null && (at == null || _clock().difference(at).abs() >= readEvery)) await readToRecord();
      return;
    }
    // A recording has no planned times: no question for any other trip.
    if (trip.scheduledStart != null) return;
    if (!_known.containsKey(trip.id)) _known[trip.id] = await api.ofTrip(trip.id);
    if (_key != key) return;
    final r = _known[trip.id];
    if (r == null) return;
    if (_current?.tripId != r.tripId || _atLastStop != atLastStop) {
      _current = r;
      _atLastStop = trip.active && atLastStop;
      _notify();
    }
    _seenAt = _clock();
    if (started(trip)) {
      done = null;
      await _set(s.tracks ? trip.id : null);
    }
  }

  /// The engine no longer shows the recording [before] as the bus's trip.
  /// False: it only does not know it yet.
  Future<bool> _over(String before, RoadTrip? now, Object? key) async {
    final r = await api.ofTrip(before);
    if (_key != key) return false;
    // Started again meanwhile.
    if ((_current?.tripId ?? before) != before) return false;
    if (r?.status == RecordingStatus.recording) {
      final seen = _seenAt ??= _clock();
      if (now == null && _clock().difference(seen).abs() < unseenFor) return false;
    } else {
      _startedHere = null;
      _known.remove(before);
      if (r != null && r.status != RecordingStatus.discarded) done = r;
    }
    _current = null;
    _atLastStop = false;
    _notify();
    await _set(null);
    return true;
  }

  Future<void> _set(String? tripId) async {
    if (tripId != null || tracking.recording != null) await tracking.setRecording(tripId);
  }

  void _forget() {
    _current = null;
    _atLastStop = false;
    _startedHere = null;
    _seenAt = null;
    _known.clear();
    done = null;
    toRecord = null;
    _readAt = null;
  }

  /// The driver ends the shift: a recording whose last stop is reached is
  /// complete, so [end] ends it too (the engine would wait for the bus to
  /// leave that stop). Never in the way of the shift's end.
  Future<void> finishBeforeShiftEnd(Future<String> Function(String tripId) end) async {
    final r = current;
    if (r == null || !_atLastStop) return;
    try {
      await end(r.tripId).timeout(const Duration(seconds: 5));
    } on Exception {
      // The engine ends it later.
    }
  }

  bool _disposed = false;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
