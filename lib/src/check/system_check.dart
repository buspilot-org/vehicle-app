import 'dart:async';

import 'package:flutter/foundation.dart';

import '../setup/service_config.dart';

/// The rows of the system check (vehicle-app#18), in the order the crew sees
/// them. The names are the codes saved with the shift (server#31,
/// `shift_check.result.items`).
enum CheckItem { location, connection, battery, received, trip, riders }

enum CheckState { waiting, running, ok, warn, skipped }

/// What to do about a row that is not OK. Each maps to one plain sentence.
enum CheckProblem {
  /// Location is off, not allowed all the time, or not precise.
  location,

  /// The phone is offline or Buspilot does not answer.
  connection,

  /// Buspilot answered but cannot check right now (signed out, not allowed, busy).
  service,

  /// Battery low and not charging.
  batteryLow,

  /// Android may stop the app to save power.
  batteryBackground,

  /// This phone's test position did not arrive.
  notReceived,

  /// Another phone (or the bus's own device) sends for this bus, and nothing arrived from it lately.
  busPhoneNotSending,

  /// No trip for this bus today.
  noTripToday,

  /// This bus's trips today are over.
  noTripLeft,

  /// Today's trips are set for other buses.
  otherVehicles,

  /// Riders cannot see this trip.
  ridersCantSee,
}

class CheckRow {
  const CheckRow(this.item, this.state, {this.problem, this.tripName, this.tripTime});

  final CheckItem item;
  final CheckState state;
  final CheckProblem? problem;

  /// For the trip row: the route or trip name and its start.
  final String? tripName;
  final DateTime? tripTime;

  CheckRow copyWith({CheckState? state, CheckProblem? problem, String? tripName, DateTime? tripTime}) =>
      CheckRow(item, state ?? this.state, problem: problem ?? this.problem, tripName: tripName ?? this.tripName, tripTime: tripTime ?? this.tripTime);
}

/// The engine's answer to `GET /v1/staff/vehicles/:id/check` (engine/README.md,
/// "System check"), only the parts the crew app uses. Status codes only.
class EngineCheck {
  const EngineCheck({
    required this.followed,
    this.positionStatus = 'none',
    this.positionFrom,
    this.receivedAt,
    this.ageS,
    this.tripStatus = 'none',
    this.tripInstanceId,
    this.tripReason,
    this.tripName,
    this.tripStartsAt,
    this.ridersStatus = 'unknown',
    this.shiftKnown = false,
    this.openShiftId,
  });

  /// Parses the JSON body. Names (route, live trip title) are operator data in
  /// several languages: [language] first, then Japanese, then any.
  factory EngineCheck.fromJson(Map<String, Object?> json, String language) {
    final vehicle = _map(json['vehicle']);
    final position = _map(vehicle['position']);
    final trip = _map(vehicle['trip']);
    final riders = _map(vehicle['riders']);
    String? name;
    final short = trip['routeShortName'];
    if (trip['kind'] == 'live') name = _text(trip['title'], language);
    name ??= short is String && short.isNotEmpty ? short : _text(trip['routeName'], language);
    return EngineCheck(
      followed: vehicle['followed'] == true,
      positionStatus: position['status'] as String? ?? 'none',
      positionFrom: position['from'] as String?,
      receivedAt: DateTime.tryParse(position['receivedAt'] as String? ?? ''),
      ageS: (position['ageS'] as num?)?.round(),
      tripStatus: trip['status'] as String? ?? 'none',
      tripInstanceId: trip['tripInstanceId'] as String?,
      tripReason: trip['reason'] as String?,
      tripName: name,
      tripStartsAt: DateTime.tryParse(trip['startsAt'] as String? ?? '')?.toLocal(),
      ridersStatus: riders['status'] as String? ?? 'unknown',
      shiftKnown: json.containsKey('shift'),
      openShiftId: _map(json['shift'])['id'] as String?,
    );
  }

  final bool followed;
  final String positionStatus;
  final String? positionFrom;
  final DateTime? receivedAt;

  /// Seconds since the engine received the last position (its own clock, so
  /// the phone's clock does not matter).
  final int? ageS;
  final String tripStatus;

  /// The running or due trip (the on-the-road screen reads it from the
  /// live API); null with no trip or a later one.
  final String? tripInstanceId;
  final String? tripReason;
  final String? tripName;
  final DateTime? tripStartsAt;
  final String ridersStatus;

  /// Whether the answer says which shift is open on the bus (the engine's
  /// `shift`; vehicle-app#132).
  final bool shiftKnown;

  /// The bus's open shift; null: none (when [shiftKnown]).
  final String? openShiftId;

  static Map<String, Object?> _map(Object? v) => v is Map ? v.cast<String, Object?>() : const {};

  static String? _text(Object? v, String language) {
    if (v is String) return v.isEmpty ? null : v;
    if (v is! Map) return null;
    for (final k in [language, 'ja', 'en', ...v.keys]) {
      final s = v[k];
      if (s is String && s.isNotEmpty) return s;
    }
    return null;
  }
}

/// Why the engine could not be asked.
class EngineCheckException implements Exception {
  const EngineCheckException(this.status);

  /// HTTP status, or null for no connection.
  final int? status;

  /// Buspilot answered, but not with a check (signed out, not allowed, busy).
  bool get service => status != null;

  @override
  String toString() => 'EngineCheckException($status)';
}

/// The server calls of the check.
abstract class SystemCheckApi {
  /// The engine's check for the vehicle. Throws [EngineCheckException].
  Future<EngineCheck> engineCheck(String vehicleId, String language);

  /// Saves the result with the shift (`record_shift_check`). Throws on failure.
  Future<void> recordResult(String shiftId, Map<String, Object?> result);
}

/// What the phone itself can tell.
class PhoneStatus {
  const PhoneStatus({required this.locationOk, required this.backgroundOk, this.batteryLevel, this.charging = false});

  /// Location on, allowed all the time, precise.
  final bool locationOk;

  /// Not stopped by battery optimisation.
  final bool backgroundOk;

  /// 0–100, or null when unknown.
  final int? batteryLevel;
  final bool charging;
}

abstract class PhoneChecks {
  Future<PhoneStatus> status();

  /// Sends one position now (the Traccar Client SDK's one-off upload).
  /// Returns whether the upload worked; false on any failure.
  Future<bool> sendTestPosition();
}

/// How a check run ended.
enum CheckRunState {
  idle,
  running,
  done,

  /// The bus is on a trip: no check while driving.
  onTrip,
}

/// Below this, not charging, the battery row warns.
const lowBatteryPercent = 20;

/// Crew mode: a position that arrived this recently counts. A bus standing
/// still sends no new fixes (stop detection), but the tracker's heartbeat
/// still arrives every 15 minutes.
const crewPositionMaxAgeS = 20 * 60;

/// Runs the check once: phone rows first, then the engine (connection, test
/// position, trip, riders). Rows change one by one; nothing to type. Done in
/// under about 30 seconds.
class SystemCheckRunner extends ChangeNotifier {
  SystemCheckRunner({
    required this.api,
    required this.phone,
    required this.vehicleId,
    required this.tracksShift,
    required this.language,
    this.shiftId,
    this.atStop = false,
    this.practice = false,
    this.recording,
    DateTime Function()? clock,
    this.pollInterval = const Duration(seconds: 3),
    this.receiveTimeout = const Duration(seconds: 20),
    this.overallTimeout = const Duration(seconds: 25),
  }) : _clock = clock ?? DateTime.now {
    rows = _initialRows();
  }

  final SystemCheckApi api;
  final PhoneChecks phone;
  final String vehicleId;
  final String? shiftId;

  /// This phone sends the bus's positions. Otherwise (crew mode, or the bus
  /// has its own device) only the checks about the bus apply.
  final bool tracksShift;

  /// Opened from the on-the-road screen while the bus stands at a stop of
  /// its running trip: the check runs although the trip runs.
  final bool atStop;

  /// The intro's "Try it once" (vehicle-app#40): only what the phone can
  /// tell before a drive (location, connection, battery). No test position,
  /// nothing about a trip or riders, nothing saved.
  final bool practice;

  /// Whether a trip is a drive that records a route's line
  /// (vehicle-app#228): riders never see it, and nothing is to be fixed.
  final Future<bool> Function(String tripId)? recording;
  final String language;
  final DateTime Function() _clock;
  final Duration pollInterval;
  final Duration receiveTimeout;

  /// The whole run ends by then (the crew should not wait long).
  final Duration overallTimeout;
  DateTime _deadline = DateTime(0);
  EngineCheckException? _lastError;

  late List<CheckRow> rows;
  CheckRunState state = CheckRunState.idle;

  /// Whether the result was saved with the shift (false: offline; not shown).
  bool saved = false;

  bool _disposed = false;

  static const _practiceItems = {CheckItem.location, CheckItem.connection, CheckItem.battery};

  List<CheckRow> _initialRows() => [
    for (final i in practice ? CheckItem.values.where(_practiceItems.contains) : CheckItem.values)
      if (tracksShift || (i != CheckItem.location && i != CheckItem.battery)) CheckRow(i, CheckState.waiting),
  ];

  CheckRow row(CheckItem item) => rows.firstWhere((r) => r.item == item);

  /// The rows that need something, most important first.
  List<CheckRow> get problems {
    const order = [CheckItem.location, CheckItem.connection, CheckItem.received, CheckItem.battery, CheckItem.riders, CheckItem.trip];
    return [for (final i in order) ...rows.where((r) => r.item == i && r.state == CheckState.warn)];
  }

  bool get allOk => state == CheckRunState.done && problems.isEmpty;

  void _set(CheckItem item, CheckState s, {CheckProblem? problem, String? tripName, DateTime? tripTime}) {
    rows = [for (final r in rows) r.item == item ? CheckRow(item, s, problem: problem, tripName: tripName, tripTime: tripTime) : r];
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> run() async {
    if (state == CheckRunState.running || _disposed) return;
    rows = _initialRows();
    saved = false;
    state = CheckRunState.running;
    _deadline = _clock().add(overallTimeout);
    _lastError = null;
    _notify();
    try {
      await _run();
    } on Object {
      // Never leave rows spinning: whatever did not finish cannot be told.
      rows = [for (final r in rows) r.state == CheckState.running || r.state == CheckState.waiting ? CheckRow(r.item, CheckState.skipped) : r];
      if (state == CheckRunState.running) state = CheckRunState.done;
      _notify();
    }
  }

  Future<void> _run() async {

    PhoneStatus? ps;
    if (tracksShift) {
      _set(CheckItem.location, CheckState.running);
      ps = await _phoneStatus();
      _set(CheckItem.location, ps.locationOk ? CheckState.ok : CheckState.warn, problem: ps.locationOk ? null : CheckProblem.location);
    }

    _set(CheckItem.connection, CheckState.running);
    EngineCheck? engine = await _ask();
    if (engine == null) {
      _set(CheckItem.connection, CheckState.warn, problem: _lastError?.service == true ? CheckProblem.service : CheckProblem.connection);
    } else {
      // Never while driving: the crew should not look at the phone then.
      if (!atStop && !practice && engine.tripStatus == 'running' && engine.positionStatus == 'received') {
        rows = _initialRows();
        state = CheckRunState.onTrip;
        _notify();
        return;
      }
      _set(CheckItem.connection, CheckState.ok);
    }

    if (tracksShift) {
      _set(CheckItem.battery, CheckState.running);
      final p = ps!;
      final low = p.batteryLevel != null && p.batteryLevel! < lowBatteryPercent && !p.charging;
      if (low) {
        _set(CheckItem.battery, CheckState.warn, problem: CheckProblem.batteryLow);
      } else if (!p.backgroundOk) {
        _set(CheckItem.battery, CheckState.warn, problem: CheckProblem.batteryBackground);
      } else {
        _set(CheckItem.battery, CheckState.ok);
      }
    }

    if (practice) {
      if (_disposed) return;
      state = CheckRunState.done;
      _notify();
      return;
    }

    _set(CheckItem.received, CheckState.running);
    if (engine == null) {
      _set(CheckItem.received, CheckState.warn, problem: tracksShift ? CheckProblem.notReceived : CheckProblem.busPhoneNotSending);
    } else if (tracksShift) {
      final arrived = await _testPosition();
      if (arrived != null) engine = arrived;
      _set(CheckItem.received, arrived != null ? CheckState.ok : CheckState.warn, problem: arrived != null ? null : CheckProblem.notReceived);
    } else {
      final ok = engine.positionFrom != null && engine.positionFrom != 'other_shift'
          && (engine.positionStatus == 'received' || (engine.ageS != null && engine.ageS! <= crewPositionMaxAgeS));
      _set(CheckItem.received, ok ? CheckState.ok : CheckState.warn, problem: ok ? null : CheckProblem.busPhoneNotSending);
    }

    if (engine == null) {
      _set(CheckItem.trip, CheckState.skipped);
      _set(CheckItem.riders, CheckState.skipped);
    } else {
      final hasTrip = engine.tripStatus != 'none';
      if (hasTrip) {
        _set(CheckItem.trip, CheckState.ok, tripName: engine.tripName, tripTime: engine.tripStartsAt);
      } else {
        _set(CheckItem.trip, CheckState.warn, problem: switch (engine.tripReason) {
          'no_trip_left_today' => CheckProblem.noTripLeft,
          'other_vehicles' => CheckProblem.otherVehicles,
          _ => CheckProblem.noTripToday,
        });
      }
      switch (engine.ridersStatus) {
        case 'visible':
          _set(CheckItem.riders, CheckState.ok);
        case 'not_visible':
          final id = engine.tripInstanceId;
          final hidden = id != null && (await recording?.call(id) ?? false);
          if (_disposed) return;
          _set(CheckItem.riders, hidden ? CheckState.skipped : CheckState.warn, problem: hidden ? null : CheckProblem.ridersCantSee);
        default:
          // No trip, or the engine cannot tell right now.
          _set(CheckItem.riders, CheckState.skipped);
      }
    }

    if (_disposed) return;
    state = CheckRunState.done;
    _notify();
    await _save();
  }

  Future<PhoneStatus> _phoneStatus() async {
    try {
      return await phone.status();
    } on Exception {
      return const PhoneStatus(locationOk: false, backgroundOk: true);
    }
  }

  /// Remaining time of the run (at least a moment, so the first ask can answer).
  Duration get _left {
    final left = _deadline.difference(_clock());
    return left < const Duration(seconds: 1) ? const Duration(seconds: 1) : left;
  }

  Future<EngineCheck?> _ask() async {
    if (_disposed) return null;
    try {
      return await api.engineCheck(vehicleId, language).timeout(_left);
    } on EngineCheckException catch (e) {
      _lastError = e;
      return null;
    } on TimeoutException {
      _lastError = const EngineCheckException(null);
      return null;
    }
  }

  /// Sends a test position and waits until the engine has it from this
  /// shift's phone. Returns the engine's answer then, or null. "Recent" is
  /// measured with the engine's clock (ageS), not the phone's.
  Future<EngineCheck?> _testPosition() async {
    final sentAt = _clock();
    bool sent;
    try {
      sent = await phone.sendTestPosition().timeout(_left);
    } on Object {
      sent = false;
    }
    final receiveBy = _clock().add(receiveTimeout);
    final deadline = receiveBy.isBefore(_deadline) ? receiveBy : _deadline;
    while (!_disposed) {
      final e = await _ask();
      // Arrived since the test position was sent (a position the tracker sent
      // on its own counts too), with a little slack.
      final maxAge = _clock().difference(sentAt).inSeconds + 5;
      if (e != null && e.positionStatus == 'received' && e.positionFrom == 'this_shift' && (e.ageS == null || e.ageS! <= maxAge)) {
        return e;
      }
      if (!sent && e != null && e.positionStatus != 'received') {
        // The upload failed on the phone and nothing arrived: no need to wait.
        return null;
      }
      if (!_clock().isBefore(deadline)) return null;
      await Future<void>.delayed(pollInterval);
    }
    return null;
  }

  /// The result as saved with the shift: status codes only.
  Map<String, Object?> result() {
    final items = <String, String>{
      for (final r in rows)
        if (r.state == CheckState.ok || r.state == CheckState.warn || r.state == CheckState.skipped)
          r.item.name: switch (r.state) {
            CheckState.ok => 'ok',
            CheckState.warn => 'warn',
            _ => 'skipped',
          },
    };
    final p = problems;
    return {'v': 1, 'status': p.isEmpty ? 'ok' : 'warn', 'items': items, 'first': p.isEmpty ? null : p.first.item.name};
  }

  Future<void> _save() async {
    final id = shiftId;
    // Closed mid-run: what it showed was not finished, so nothing is saved.
    if (id == null || _disposed) return;
    try {
      await api.recordResult(id, result());
      saved = true;
    } on Exception {
      // Offline or the shift ended: the check still showed its result.
    }
    _notify();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// The engine's base URL from the setup's position URL (…/v1/positions);
/// empty when it is not an engine address.
String engineBaseFromPositionsUrl(String positionsUrl) {
  final m = RegExp(r'^(https?://[^?#]+?)/v1/positions/?$').firstMatch(positionsUrl.trim());
  return m?.group(1) ?? '';
}

/// The engine that may get the signed-in person's access token
/// (vehicle-app#161): the base of the setup's [positionsUrl], and in a
/// build with a [service] only when it is that service's engine (the same
/// origin); otherwise empty, and no engine call is made. Without a service
/// (a self-hosted build) the setup the person confirmed is the trusted
/// configuration.
String trustedEngineBase(String positionsUrl, ServiceConfig? service) {
  final base = engineBaseFromPositionsUrl(positionsUrl);
  if (base.isEmpty || service == null) return base;
  return sameOrigin(base, service.positionsUrl) ? base : '';
}
