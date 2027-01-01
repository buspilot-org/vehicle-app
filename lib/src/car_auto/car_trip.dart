import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../device/own_position.dart';
import '../l10n/l10n.dart';
import '../map/geo_point.dart';
import '../map/map_style.dart';
import '../map/map_theme.dart';
import '../map/map_view_mode.dart' show BusHeading, MapViewChoice;
import '../road/road_controller.dart';
import '../road/road_trip.dart';
import '../shift/shift_controller.dart';
import '../shift/shift_trip.dart';
import '../test_drive/test_drive.dart';
import 'along_line.dart';
import 'car_view.dart';
import 'demo_drive.dart';

/// Shows the trip on the car's screen (Android Auto, vehicle-app#255): the
/// same shift and trip as the phone's screen, and what the phone knows of
/// its own place. Works without the phone's screen, and does nothing while no
/// car shows Crew.
class CarTripShow {
  CarTripShow({required this.shown, this.theme, this.send = _toCar, Stream<Object?> Function()? positions, AppLocalizations Function()? texts, DateTime Function()? clock})
    : _texts = texts ?? appL10n,
      _now = clock {
    _own = OwnPosition.inCar(sending: () => _trip?.controller.trackingRunning ?? false, events: positions);
    shown.addListener(_shownChanged);
    _view.addListener(_show);
    theme?.addListener(_show);
    _own.addListener(_show);
    _shownChanged();
  }

  /// Whether a car shows Crew.
  final ValueListenable<bool> shown;

  /// The look of the map, chosen on the phone.
  final ValueListenable<MapTheme>? theme;
  final Future<void> Function(Map<String, Object?> view) send;
  final AppLocalizations Function() _texts;
  final DateTime Function()? _now;
  late final OwnPosition _own;

  /// How the car's map follows the bus (vehicle-app#266).
  final _view = MapViewChoice.inCar();

  static const _channel = MethodChannel('org.buspilot.vehicle/carTrip');
  static Future<void> _toCar(Map<String, Object?> view) => _channel.invokeMethod<void>('show', view);

  /// Takes the car's buttons, and the view chosen last.
  void listen() {
    _channel.setMethodCallHandler(_asked);
    unawaited(_view.load());
  }

  Future<Object?> _asked(MethodCall call) async {
    switch (call.method) {
      case 'nextView':
        return nextView();
      case 'startDemo':
        return startDemo();
      case 'endDemo':
        endDemo();
    }
    return null;
  }

  /// The car's map goes to the next view; the answer is its name.
  String? nextView() {
    if (_disposed) return null;
    unawaited(_view.showNext());
    return carViewName(_view.value, _texts());
  }

  /// The demo drive (vehicle-app#257) with its trip. Only on the car's screen,
  /// and only while nothing real is on.
  (TestDrive, RoadController)? _demo;
  Timer? _demoEnds;

  /// Asked for while Crew was still reading the shift.
  bool _demoWanted = false;

  /// The last stop stays in view for this long.
  static const _demoStays = Duration(seconds: 20);

  /// Plays the sample trip. The answer says why not, in the driver's words;
  /// null: it plays.
  String? startDemo() {
    if (_disposed || !shown.value || _demo != null) return null;
    final l = _texts();
    final c = _trip?.controller;
    _demoWanted = !_loaded || c?.phase == ShiftPhase.loading;
    if (_demoWanted) return l.carDemoNotYet;
    if (_trip?.road != null || c?.phase == ShiftPhase.inShift) return l.carDemoNotNow;
    final drive = TestDrive.played(demoDrive(l.localeName), clock: _now, underWay: true);
    final road = RoadController(
      api: drive,
      vehicleId: drive.tripId,
      language: l.localeName,
      clock: _now,
      positionSent: drive,
      connectionBack: const Stream.empty(),
    )..addListener(_show);
    drive.addListener(() {
      if (drive.finished) _demoEnds ??= Timer(_demoStays, endDemo);
    });
    _demo = (drive, road);
    road.start();
    _show();
    return null;
  }

  void endDemo() {
    _dropDemo();
    _show();
  }

  void _dropDemo() {
    _demoEnds?.cancel();
    _demoEnds = null;
    final demo = _demo;
    if (demo == null) return;
    _demo = null;
    demo.$2
      ..removeListener(_show)
      ..dispose();
    demo.$1.dispose();
  }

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
    if (!shown.value) {
      _own.want(false);
      _dropDemo();
      _demoWanted = false;
    }
    _show();
  }

  void _show() {
    if (_disposed || !shown.value) return;
    final l = _texts();
    final trip = _trip;
    if (_demoWanted && _loaded && trip?.controller.phase != ShiftPhase.loading) {
      startDemo();
      if (_demo != null) return;
    }
    // What is real comes first.
    if (trip?.road != null || trip?.controller.phase == ShiftPhase.inShift) _dropDemo();
    final demo = _demo;
    final road = demo?.$2 ?? trip?.road;
    final view = road?.view;
    // This phone's place moves the bus every second; the engine's comes with
    // each answer only. Before a trip, the map shows where the bus is. A test
    // drive brings its own place.
    final real = demo == null && trip != null && trip.test == null;
    _own.want(real);
    final own = real ? _own.value : null;
    final Map<String, Object?> show;
    if (road == null || view == null) {
      final c = trip?.controller;
      show = carIdleView(
        !_loaded || c?.phase == ShiftPhase.loading ? CarIdle.loading : _sendsOnly ? CarIdle.sendsOnly : c?.phase == ShiftPhase.inShift ? CarIdle.noTrip : CarIdle.noShift,
        l,
        bus: own?.at,
        heading: own == null ? null : _headingOf(null, own),
      );
    } else {
      // Once for a trip: the controller itself tries again without signal.
      if (_lineOf != (road, view.trip.id)) {
        _lineOf = (road, view.trip.id);
        road.wantLine();
      }
      show = carTripView(road, l, own: own?.at, heading: _headingOf(road.trip, own), headingIsOld: _heading.isOld(own?.at ?? road.trip?.bus), along: _alongOf(road), line: _line, mark: demo != null ? l.carDemo : trip?.test != null ? l.testDriveOn : null, demo: demo != null);
    }
    final look = theme?.value ?? MapTheme.standard;
    final map = {
      'view': carMapView(_view.value),
      'styleLight': mapStyleFor(l.localeName, Brightness.light, look),
      'styleDark': mapStyleFor(l.localeName, Brightness.dark, look),
    };
    unawaited(send({...show, ...map}).catchError((Object e) => debugPrint('car screen: $e')));
  }

  /// Steadied as on the phone's map: a standing bus does not turn.
  double? _headingOf(RoadTrip? trip, OwnFix? own) {
    if (_headingFor != trip?.id) {
      _headingFor = trip?.id;
      _heading = BusHeading();
    }
    return _heading.update(own?.at ?? trip?.bus, own == null ? trip?.heading : own.heading, speedKmh: own?.speedKmh);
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
    _dropDemo();
    shown.removeListener(_shownChanged);
    theme?.removeListener(_show);
    _trip?.removeListener(_show);
    _trip?.controller.removeListener(_show);
    _own.dispose();
    _view.dispose();
  }
}
