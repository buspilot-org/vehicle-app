import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../device/own_position.dart';
import '../l10n/l10n.dart';
import '../map/geo_point.dart';
import '../map/map_view_mode.dart' show BusHeading;
import '../road/road_controller.dart';
import '../shift/shift_controller.dart';
import '../shift/shift_trip.dart';
import 'along_line.dart';
import 'car_view.dart';

/// Shows the trip on the car's screen (Android Auto, vehicle-app#255): the
/// same shift and trip as the phone's screen, and what the phone knows of
/// its own place. Works without the phone's screen, and does nothing while no
/// car shows Crew.
class CarTripShow {
  CarTripShow({required this.shown, this.send = _toCar, Stream<Object?> Function()? positions, AppLocalizations Function()? texts}) : _texts = texts ?? appL10n {
    _own = OwnPosition.inCar(sending: () => _trip?.controller.trackingRunning ?? false, events: positions);
    shown.addListener(_shownChanged);
    _own.addListener(_show);
    _shownChanged();
  }

  /// Whether a car shows Crew.
  final ValueListenable<bool> shown;
  final Future<void> Function(Map<String, Object?> view) send;
  final AppLocalizations Function() _texts;
  late final OwnPosition _own;

  static Future<void> _toCar(Map<String, Object?> view) => const MethodChannel('org.buspilot.vehicle/carTrip').invokeMethod<void>('show', view);

  /// Times pass without anything else changing: the wait at a stop ends.
  static const _again = Duration(seconds: 5);

  ShiftTrip? _trip;
  Timer? _clock;
  bool _disposed = false;

  /// Reading how the phone is set up is over; [trip] is null when it is not
  /// set up for shifts.
  bool _loaded = false;
  bool _sendsOnly = false;

  AlongLine? _along;
  Object? _alongFor;
  Object? _lineOf;
  final _line = CarLine();
  BusHeading _heading = BusHeading();
  String? _headingFor;

  /// [sendsOnly]: the phone stays in one bus ("phone that stays in one bus").
  void follow(ShiftTrip? trip, {required bool loaded, bool sendsOnly = false}) {
    _loaded = loaded;
    _sendsOnly = sendsOnly;
    if (!identical(trip, _trip)) {
      _trip?.removeListener(_show);
      _trip?.controller.removeListener(_show);
      _trip = trip;
      trip?.addListener(_show);
      trip?.controller.addListener(_show);
    }
    _show();
  }

  void _shownChanged() {
    _clock?.cancel();
    _clock = shown.value ? Timer.periodic(_again, (_) => _show()) : null;
    if (!shown.value) _own.want(false);
    _show();
  }

  void _show() {
    if (_disposed || !shown.value) return;
    final l = _texts();
    final trip = _trip;
    final road = trip?.road;
    final view = road?.view;
    // This phone's place moves the bus every second; the engine's comes with
    // each answer only. Before a trip, the map shows where the bus is. A test
    // drive brings its own place.
    final real = trip != null && trip.test == null;
    _own.want(real);
    final own = real ? _own.value : null;
    final Map<String, Object?> show;
    if (road == null || view == null) {
      final c = trip?.controller;
      show = carIdleView(
        !_loaded || c?.phase == ShiftPhase.loading ? CarIdle.loading : _sendsOnly ? CarIdle.sendsOnly : c?.phase == ShiftPhase.inShift ? CarIdle.noTrip : CarIdle.noShift,
        l,
        bus: own?.at,
      );
    } else {
      // Once for a trip: the controller itself tries again without signal.
      if (_lineOf != (road, view.trip.id)) {
        _lineOf = (road, view.trip.id);
        road.wantLine();
      }
      show = carTripView(road, l, own: own?.at, heading: _headingOf(road, own), along: _alongOf(road), line: _line, test: trip?.test != null);
    }
    unawaited(send(show).catchError((Object e) => debugPrint('car screen: $e')));
  }

  /// Steadied as on the phone's map: a standing bus does not turn.
  double? _headingOf(RoadController road, OwnFix? own) {
    final trip = road.trip!;
    if (_headingFor != trip.id) {
      _headingFor = trip.id;
      _heading = BusHeading();
    }
    return _heading.update(own?.at ?? trip.bus, own == null ? trip.heading : own.heading, speedKmh: own?.speedKmh);
  }

  /// Worked out once for a line and its stops.
  AlongLine? _alongOf(RoadController road) {
    final List<GeoPoint>? line = road.tripLine;
    if (line == null || line.length < 2) return null;
    final stops = road.trip!.stops;
    final key = (line, [for (final s in stops) s.sequence].join(','));
    if (key != _alongFor) {
      _alongFor = key;
      _along = AlongLine(line, [for (final s in stops) s.anyOrder ? null : s.location]);
    }
    return _along;
  }

  void dispose() {
    _disposed = true;
    _clock?.cancel();
    shown.removeListener(_shownChanged);
    _trip?.removeListener(_show);
    _trip?.controller.removeListener(_show);
    _own.dispose();
  }
}
