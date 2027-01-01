import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../config/tracking_config.dart';
import '../shift/shift_tracking.dart';
import 'car_positions.dart';

/// Positions for a shift on a car screen (vehicle-app#151): the car's own
/// position over KUKSA, sent to the engine as a phone sends it (OsmAnd,
/// the shift's device ID), every [TrackingConfig.defaultIntervalSeconds].
///
/// The broker keeps the last value of a signal after its writer has gone,
/// and its subscription also passes on other signals (speed, doors) with the
/// old position. So a position counts only while the car writes it right
/// now: before each send the broker is asked ([CarPositions.isWritten]).
/// A car standing still keeps writing the same values, so it stays live
/// and its position goes out again with the current time.
///
/// When the car writes nothing, there is no broker, or no position has come
/// yet, nothing is sent and [silent] says so: the bus then shows as
/// "position missing" in Office, as a phone without GPS would.
///
/// On this screen the car's position does not take the way through the
/// engine (vehicle-app#245): the map draws [position], and the trip is asked
/// for right after each position that was [sent].
class CarScreenTracking implements ShiftTracking {
  CarScreenTracking({
    CarPositions Function()? positions,
    http.Client? client,
    DateTime Function()? clock,
    this.every = const Duration(seconds: TrackingConfig.defaultIntervalSeconds),
  }) : _positions = positions ?? KuksaCarPositions.new,
       _client = client ?? http.Client(),
       _now = clock ?? DateTime.now;

  final CarPositions Function() _positions;
  final http.Client _client;
  final DateTime Function() _now;

  /// How often the broker is asked and a position goes to the engine.
  final Duration every;

  final _changes = _Changes();
  final _sent = _Changes();
  final _position = ValueNotifier<CarFix?>(null);

  /// Where the car is, for this screen's map: about once a second,
  /// null while the car is [silent] or nothing is tracked.
  ValueListenable<CarFix?> get position => _position;
  static const shownEvery = Duration(milliseconds: 900); // a car may send once a second
  DateTime? _shownAt;

  /// Notifies when the engine has taken a position.
  Listenable get sent => _sent;

  CarPositions? _source;
  StreamSubscription<CarFix>? _sub;
  Timer? _timer;
  Uri? _server;
  String? _deviceId;

  /// Counts starts and stops: work begun for an earlier start is dropped.
  int _run = 0;

  /// Starts and stops one after the other.
  Future<void> _queue = Future.value();

  /// The latest values from the car (may be old: see the class comment).
  CarFix? _last;
  bool _ticking = false;
  bool _silent = false;

  /// The car sends no position right now: said calmly on the shift screen.
  /// Also true right after start until the car is seen writing.
  bool get silent => _silent;

  Future<T> _serial<T>(Future<T> Function() f) {
    final next = _queue.then((_) => f());
    _queue = next.then((_) {}, onError: (_) {});
    return next;
  }

  @override
  Future<void> init() async {}

  @override
  Future<bool> start({required String serverUrl, required String deviceId}) => _serial(() async {
    final uri = Uri.tryParse(serverUrl);
    if (uri == null || !uri.hasScheme) return false;
    if (_timer != null && _server == uri && _deviceId == deviceId) return true;
    await _stop();
    final run = ++_run;
    _server = uri;
    _deviceId = deviceId;
    _silent = true;
    try {
      final source = _positions();
      _source = source;
      _sub = source.fixes.listen((fix) {
        if (run != _run) return;
        _last = fix;
        final at = _shownAt;
        if (!_silent && (at == null || _now().difference(at).abs() >= shownEvery)) _showPosition();
      }, onError: (_) {});
    } catch (e) {
      // A wrong KUKSA_ADDRESS: the shift runs, the car stays silent.
      debugPrint('car positions: $e');
    }
    _timer = Timer.periodic(every, (_) => _tick(run));
    _changes.notify();
    return true;
  });

  @override
  Future<void> resume({required String serverUrl, required String deviceId}) => start(serverUrl: serverUrl, deviceId: deviceId);

  /// Nothing is kept here: only a running sender changes its address.
  @override
  Future<void> sendTo({required String serverUrl, required String deviceId}) async {
    if (running) await start(serverUrl: serverUrl, deviceId: deviceId);
  }

  @override
  Future<void> stop() => _serial(_stop);

  Future<void> _stop() async {
    _run++;
    _timer?.cancel();
    _timer = null;
    // Not awaited: nothing comes after it that needs the stream gone.
    unawaited(_sub?.cancel());
    _sub = null;
    final source = _source;
    _source = null;
    _last = null;
    _silent = false;
    _showPosition();
    _changes.notify();
    await source?.close().catchError((_) {});
  }

  /// The car's own position goes out at its one pace.
  @override
  String? get recording => null;

  @override
  Future<void> setRecording(String? tripId) async {}

  @override
  bool get running => _timer != null;

  @override
  bool get active => running;

  @override
  bool get rough => false;

  @override
  Listenable get changes => _changes;

  @override
  String? get error => null;

  @override
  void appWatchesShift() {}

  void _setSilent(bool silent) {
    if (silent == _silent) return;
    _silent = silent;
    _showPosition();
    _changes.notify();
  }

  void _showPosition() {
    _shownAt = _now();
    _position.value = _silent ? null : _last;
  }

  Future<void> _tick(int run) async {
    // A slow broker or engine: the next tick waits for this one.
    if (_ticking) return;
    _ticking = true;
    try {
      final source = _source;
      bool? written;
      try {
        written = source == null ? null : await source.isWritten();
      } catch (_) {
        written = null;
      }
      if (run != _run) return;
      final fix = _last;
      final live = written == true && fix != null;
      _setSilent(!live);
      // Also the last one before the car stopped, if it came too soon after
      // the one shown.
      _showPosition();
      if (live) await _send(fix, _now(), run);
    } finally {
      _ticking = false;
    }
  }

  Future<void> _send(CarFix fix, DateTime at, int run) async {
    final server = _server;
    final id = _deviceId;
    if (server == null || id == null || run != _run) return;
    try {
      final res = await _client
          .post(server, headers: {'content-type': 'application/x-www-form-urlencoded'}, body: osmAndBody(id, fix, at))
          .timeout(every);
      if (run == _run && res.statusCode < 300) _sent.notify();
    } catch (_) {
      // Offline or the engine is busy: the next tick sends a newer one.
    }
  }
}

class _Changes extends ChangeNotifier {
  void notify() => notifyListeners();
}

/// The OsmAnd form the engine takes (`/v1/positions`): as the Traccar Client
/// SDK sends it, with the speed in knots.
@visibleForTesting
String osmAndBody(String deviceId, CarFix fix, DateTime at) => Uri(
  queryParameters: {
    'id': deviceId,
    'lat': fix.lat.toStringAsFixed(7),
    'lon': fix.lon.toStringAsFixed(7),
    'timestamp': (at.millisecondsSinceEpoch ~/ 1000).toString(),
    'speed': (fix.speedKmh / 1.852).toStringAsFixed(2),
    'bearing': fix.headingDeg.toStringAsFixed(1),
  },
).query;
