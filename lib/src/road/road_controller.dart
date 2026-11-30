import 'dart:async';

import 'package:flutter/foundation.dart';

import '../check/system_check.dart';
import 'road_api.dart';
import 'road_trip.dart';

/// Follows the trip of the shift's vehicle for the on-the-road screen: asks
/// the engine every [pollInterval] while the app is in front, and redraws
/// every [tickInterval] so that the ring moves with the time.
class RoadController extends ChangeNotifier {
  RoadController({
    required this.api,
    required this.vehicleId,
    this.language = 'ja',
    DateTime Function()? clock,
    this.pollInterval = const Duration(seconds: 15),
    this.tickInterval = const Duration(seconds: 5),
  }) : _clock = clock ?? DateTime.now;

  final RoadApi api;
  final String vehicleId;

  /// For the names in the engine's check (route, live trip title).
  String language;
  final DateTime Function() _clock;
  final Duration pollInterval;
  final Duration tickInterval;

  DateTime get now => _clock();

  /// The last check; null before the first answer.
  EngineCheck? check;

  /// The running (or due) trip; null when there is none.
  RoadTrip? trip;

  /// The last call failed (no connection, engine busy): the screen keeps the
  /// last trip and says once that it updates by itself.
  bool offline = false;

  Timer? _poll;
  Timer? _tick;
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

  /// Starts (or restarts) polling, with one call now.
  void start() {
    _poll?.cancel();
    _tick?.cancel();
    _poll = Timer.periodic(pollInterval, (_) => refresh());
    _tick = Timer.periodic(tickInterval, (_) {
      if (trip != null) _notify();
    });
    refresh();
  }

  /// Stops polling (the app went to the background).
  void pause() {
    _poll?.cancel();
    _tick?.cancel();
    _poll = null;
    _tick = null;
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
      trip = t == null || t.over ? null : t;
      offline = false;
    } on EngineCheckException catch (e) {
      // Signed out or not allowed (any answer of the engine but a busy one):
      // nothing to show. No connection: keep the last trip.
      if (e.service && e.status != 429 && e.status != 503) {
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
