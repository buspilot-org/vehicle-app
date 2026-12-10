import 'dart:async';

import 'package:flutter/foundation.dart';

import '../check/system_check.dart';
import 'road_api.dart';
import 'road_trip.dart';

/// Follows the trip of the shift's vehicle for the on-the-road screen: asks
/// the engine every [pollInterval] while the app is in front. The screen
/// redraws itself so that the ring moves with the time.
class RoadController extends ChangeNotifier {
  RoadController({
    required this.api,
    required this.vehicleId,
    this.language = 'ja',
    DateTime Function()? clock,
    this.pollInterval = const Duration(seconds: 15),
  }) : _clock = clock ?? DateTime.now;

  final RoadApi api;
  final String vehicleId;

  /// For the names in the engine's check (route, live trip title).
  String language;
  final DateTime Function() _clock;
  final Duration pollInterval;

  DateTime get now => _clock();

  /// The last check; null before the first answer.
  EngineCheck? check;

  /// The running (or due) trip; null when there is none.
  RoadTrip? trip;

  /// The last call failed (no connection, engine busy): the screen keeps the
  /// last trip and says once that it updates by itself.
  bool offline = false;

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

  bool get polling => _poll != null;

  /// The bus drives its running trip, as far as the screen can tell: no
  /// buttons that need reading or choosing (ながら運転). Unknown (no view,
  /// no connection, position missing, off route) counts as stopped.
  bool get moving {
    final v = view;
    if (v == null || offline || v.trip.stale || v.trip.offRoute) return false;
    return v.ring == RingMode.driving && v.trip.active;
  }

  /// Trips this phone ended (vehicle-app#125): not shown again, even when a
  /// poll that started before the end still brings them.
  final Set<String> _endedHere = {};

  /// The crew ended [tripInstanceId] from this phone: it goes away now.
  void tripEnded(String tripInstanceId) {
    _endedHere.add(tripInstanceId);
    if (trip?.id == tripInstanceId) trip = null;
    _notify();
  }

  /// Starts polling, with one call now; nothing when it already polls.
  void start() {
    if (_poll != null || _disposed) return;
    _poll = Timer.periodic(pollInterval, (_) => refresh());
    refresh();
  }

  /// Stops polling (the app went to the background).
  void pause() {
    _poll?.cancel();
    _poll = null;
  }

  Future<void> refresh() async {
    if (_refreshing || _disposed) return;
    _refreshing = true;
    try {
      final c = await api.check(vehicleId, language);
      final id = (c.tripStatus == 'running' || c.tripStatus == 'due') ? c.tripInstanceId : null;
      final t = id == null ? null : await api.trip(id);
      if (_disposed) return;
      check = c;
      trip = t == null || t.over || _endedHere.contains(t.id) ? null : t;
      offline = false;
    } on EngineCheckException catch (e) {
      // Signed out or not allowed: nothing to show. Anything else (no
      // connection, the engine busy, restarting or down): keep the last trip.
      if (e.status == 401 || e.status == 403 || e.status == 404) {
        trip = null;
        offline = false;
      } else {
        offline = true;
      }
    } on Object {
      // An answer the app cannot read: as if offline, keep the last trip.
      offline = true;
    } finally {
      _refreshing = false;
    }
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    pause();
    super.dispose();
  }
}
