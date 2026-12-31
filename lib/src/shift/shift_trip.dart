import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../car/car_route.dart';
import '../car/car_screen.dart';
import '../car/car_tracking.dart';
import '../check/system_check.dart' show EngineCheck;
import '../l10n/l10n.dart' show appL10n;
import '../road/followed_trip.dart' show PhoneFix;
import '../road/kept_trip.dart';
import '../road/road_api.dart';
import '../road/road_controller.dart';
import '../road/road_trip.dart' show RingMode;
import '../test_drive/test_drive.dart';
import 'shift_controller.dart';

/// The shift and the trip of its bus, for every screen that shows them: the
/// phone's, the driver's on a car screen, and the car's over Android Auto
/// (vehicle-app#254). Not a widget, so that the trip goes on without the
/// phone's screen.
///
/// The trip is followed while a screen shows it, and rests otherwise
/// (battery, mobile data). Notifies when [road] is another one and with each
/// of its changes.
class ShiftTrip extends ChangeNotifier with WidgetsBindingObserver {
  ShiftTrip({required this.controller, this.roadApi, this.keptTrips, this.countPositions, this.unsentFixes, this.carRoute, this.carShown});

  final ShiftController controller;

  /// Where the trip comes from; null: no trip (no engine address).
  final RoadApi? roadApi;

  /// Keeps the trip on the phone for a start without connection
  /// (vehicle-app#187); null: nothing kept (tests).
  final KeptTrips? keptTrips;

  /// See [RoadController.countPositions].
  final Future<int?> Function()? countPositions;

  /// See [RoadController.unsentFixes]; asked only while this phone sends the
  /// bus's positions.
  final Future<List<PhoneFix>?> Function(DateTime after)? unsentFixes;

  /// Makes the trip handover to the driver's screen on a car screen; tests
  /// give a fake one (vehicle-app#152).
  final CarRouteHandover Function(RoadController road)? carRoute;

  /// Whether Android Auto shows Crew; null: never.
  final ValueListenable<bool>? carShown;

  /// The trip every screen shows: of the shift's vehicle, or without a shift
  /// the test drive's; null: none.
  RoadController? get road => _testRoad ?? _road;
  RoadController? _road;

  /// The test drive that is on (vehicle-app#259). Its trip never comes from
  /// or goes to the engine, and a shift ends it: the real trip comes first.
  TestDrive? get test => _test;
  TestDrive? _test;
  RoadController? _testRoad;

  /// Shows [t] as the trip and owns it from now on. Not during a shift.
  void startTest(TestDrive t) {
    if (_disposed || controller.phase == ShiftPhase.inShift || controller.shift != null) return t.dispose();
    _dropTest();
    _test = t..addListener(_testMoved);
    final road = _testRoad = RoadController(
      api: t,
      vehicleId: t.tripId,
      language: _language,
      clock: () => controller.now,
      positionSent: t,
      connectionBack: const Stream.empty(),
    )..addListener(notifyListeners);
    if (!_behind || _inCar) road.start();
    notifyListeners();
  }

  /// A forgotten test ends by itself. Not while it is telling its listeners.
  void _testMoved() {
    final t = _test;
    if (t == null || !t.forgotten) return;
    scheduleMicrotask(() {
      if (identical(_test, t)) endTest();
    });
  }

  void endTest() {
    if (_test == null) return;
    _dropTest();
    notifyListeners();
  }

  void _dropTest() {
    _testRoad?.removeListener(notifyListeners);
    _testRoad?.dispose();
    _testRoad = null;
    _test?.dispose();
    _test = null;
  }

  /// Hands the trip to the driver's screen on a car screen (vehicle-app#152).
  CarRouteHandover? _carRoute;

  /// For the names in the engine's check: the phone's, until a screen says
  /// which one it shows.
  String get language => _language;
  String _language = appL10n().localeName;
  set language(String l) {
    _language = l;
    _road?.language = l;
    _testRoad?.language = l;
  }

  bool _started = false;
  bool _disposed = false;

  /// Restores the shift and follows its trip from now on.
  Future<void> start() async {
    if (_started || _disposed) return;
    _started = true;
    // "Detached" is an app the car started: there is no phone screen. When
    // the phone's opens, "resumed" follows.
    _behind = switch (WidgetsBinding.instance.lifecycleState) {
      null || AppLifecycleState.resumed || AppLifecycleState.inactive => false,
      _ => !carScreen,
    };
    if (_behind && !_inCar) controller.pause();
    WidgetsBinding.instance.addObserver(this);
    controller.addListener(_shiftChanged);
    carShown?.addListener(_carChanged);
    _sync();
    await controller.init();
  }

  /// The phone's screen is behind another app, off, or was never open.
  bool _behind = false;

  bool get _inCar => carShown?.value ?? false;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _behind = false;
      _follow();
    }
    if (state == AppLifecycleState.paused) {
      // A car screen keeps following the trip behind another app: the
      // driver's screen shows it (vehicle-app#152), and the car has power.
      if (carScreen) return controller.pause();
      _behind = true;
      if (!_inCar) _rest();
    }
  }

  /// The car's screen came or went. With the phone's in front, nothing
  /// changes.
  void _carChanged() {
    if (_behind) _inCar ? _follow() : _rest();
  }

  void _follow() {
    controller.resume();
    _road?.start();
    _testRoad?.start();
  }

  /// No screen shows the trip.
  void _rest() {
    controller.pause();
    _testRoad?.pause();
    _recordsBehind ? _followRecording() : _road?.pause();
  }

  /// A drive that records a route's line must be followed here too: when it
  /// starts the positions come more often, and when it ends no longer
  /// (vehicle-app#228).
  bool get _recordsBehind => controller.recording?.follows ?? false;

  void _followRecording() {
    final road = _road;
    if (road == null) return;
    if (!road.polling) road.start();
    road.followBehind();
  }

  void _shiftChanged() {
    if (controller.phase == ShiftPhase.inShift || controller.shift != null) endTest();
    _sync();
    // Its start was answered after the app went behind another one.
    if (_behind && !_inCar && _recordsBehind && !(_road?.polling ?? true)) _followRecording();
  }

  void _sync() {
    final c = controller;
    final vehicleId = c.phase == ShiftPhase.inShift ? c.shift?.vehicleId : null;
    final shiftId = vehicleId == null ? null : c.shift?.id;
    final old = _road;
    if (old?.vehicleId == vehicleId && old?.shiftId == shiftId) return;
    if (old == null && roadApi == null) return;
    unawaited(_carRoute?.dispose());
    _carRoute = null;
    old?.removeListener(_roadChanged);
    old?.dispose();
    _road = null;
    c.messages?.showTrip(null);
    _toldRefusals = 0;
    final api = roadApi;
    if (api != null && vehicleId != null) {
      // Another bus in the same shift: positions from before are not its own.
      final since = shiftId == old?.shiftId && vehicleId != old?.vehicleId ? c.now : c.shift?.startedAt;
      final tracking = c.tracking;
      final road = _road = RoadController(
        api: api,
        vehicleId: vehicleId,
        language: _language,
        clock: () => c.now,
        kept: keptTrips,
        shiftId: shiftId,
        countPositions: countPositions,
        unsentFixes: _unsentFixes(since),
        signInNeeded: () => c.signInNeeded,
        positionSent: tracking is CarScreenTracking ? tracking.sent : null,
      )..addListener(_roadChanged);
      if (carScreen) _carRoute = (carRoute ?? CarRouteHandover.new)(road);
      // Not in the background (a shift check may notify there).
      if (!_behind || _inCar) road.start();
    }
    notifyListeners();
  }

  /// This phone's own positions, as long as they are the bus's: from [since]
  /// on (the queue may still hold ones from another bus).
  Future<List<PhoneFix>?> Function(DateTime)? _unsentFixes(DateTime? since) {
    final read = unsentFixes;
    if (read == null) return null;
    return (after) async => controller.tracksShift ? await read(since != null && since.isAfter(after) ? since : after) : null;
  }

  /// The engine check last passed on to the shift (each answer once), and
  /// the refusals counted so far.
  EngineCheck? _toldCheck;
  int _toldRefusals = 0;

  void _roadChanged() {
    final c = controller;
    final road = _road;
    if (road == null) return;
    final recording = c.recording;
    if (recording != null) {
      unawaited(
        recording
            .tripSeen(
              road.trip,
              known: !road.offline && road.check != null && road.keptAt == null,
              atLastStop: road.view?.ring == RingMode.lastStop,
            )
            .then((_) {
              if (_behind && !_inCar && !_recordsBehind) _road?.pause();
            }),
      );
    }
    c.messages?.showTrip(road.trip?.id);
    final check = road.check;
    if (check != null && !identical(check, _toldCheck)) {
      _toldCheck = check;
      if (check.shiftKnown) c.engineSawShift(check.openShiftId);
    }
    if (road.checkRefusals != _toldRefusals) {
      _toldRefusals = road.checkRefusals;
      c.engineCannotVouch();
    }
    notifyListeners();
  }

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    if (_started) {
      WidgetsBinding.instance.removeObserver(this);
      controller.removeListener(_shiftChanged);
      carShown?.removeListener(_carChanged);
    }
    unawaited(_carRoute?.dispose());
    _road?.removeListener(_roadChanged);
    _road?.dispose();
    _dropTest();
    super.dispose();
  }
}
