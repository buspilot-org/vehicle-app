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
/// A car standing still writes the same position again and again; the
/// broker passes on only changes, so the last position is sent again with
/// the current time as long as the car still writes it. When the car
/// writes nothing (or the broker is gone), nothing is sent and [silent]
/// says so: the bus then shows as "position missing" in Office, as a phone
/// without GPS would.
class CarScreenTracking implements ShiftTracking {
  CarScreenTracking({
    CarPositions Function()? positions,
    http.Client? client,
    DateTime Function()? clock,
    this.every = const Duration(seconds: TrackingConfig.defaultIntervalSeconds),
    this.freshFor = const Duration(seconds: 15),
    this.checkEvery = const Duration(seconds: 30),
  }) : _positions = positions ?? KuksaCarPositions.new,
       _client = client ?? http.Client(),
       _now = clock ?? DateTime.now;

  final CarPositions Function() _positions;
  final http.Client _client;
  final DateTime Function() _now;

  /// How often a position goes to the engine.
  final Duration every;

  /// A position from the car counts as current this long.
  final Duration freshFor;

  /// How often to ask whether the car still writes its position, once no
  /// new position came for [freshFor].
  final Duration checkEvery;

  final _changes = _Changes();
  CarPositions? _source;
  StreamSubscription<CarFix>? _sub;
  Timer? _timer;
  Uri? _server;
  String? _deviceId;

  CarFix? _last;
  DateTime? _lastAt;

  /// When the car was last seen writing (a check said so).
  DateTime? _writtenAt;
  DateTime? _checkedAt;
  bool _checking = false;
  bool _silent = false;

  /// The car sends no position right now (after the first check): said
  /// calmly on the shift screen. False while not tracking.
  bool get silent => _silent;

  @override
  Future<void> init() async {}

  @override
  Future<bool> start({required String serverUrl, required String deviceId}) async {
    final uri = Uri.tryParse(serverUrl);
    if (uri == null || !uri.hasScheme) return false;
    if (_timer != null && _server == uri && _deviceId == deviceId) return true;
    await stop();
    _server = uri;
    _deviceId = deviceId;
    final source = _positions();
    _source = source;
    _sub = source.fixes.listen((fix) {
      _last = fix;
      _lastAt = _now();
      _setSilent(false);
    }, onError: (_) {});
    _timer = Timer.periodic(every, (_) => _tick());
    _changes.notify();
    return true;
  }

  @override
  Future<void> resume({required String serverUrl, required String deviceId}) => start(serverUrl: serverUrl, deviceId: deviceId);

  @override
  Future<void> stop() async {
    _timer?.cancel();
    _timer = null;
    // Not awaited: nothing comes after it that needs the stream gone.
    unawaited(_sub?.cancel());
    _sub = null;
    await _source?.close();
    _source = null;
    _last = null;
    _lastAt = null;
    _writtenAt = null;
    _checkedAt = null;
    _silent = false;
    _changes.notify();
  }

  @override
  bool get running => _timer != null;

  @override
  Listenable get changes => _changes;

  @override
  String? get error => null;

  @override
  void appWatchesShift() {}

  void _setSilent(bool silent) {
    if (silent == _silent) return;
    _silent = silent;
    _changes.notify();
  }

  bool _within(DateTime? at, DateTime now, Duration window) => at != null && now.difference(at) < window;

  Future<void> _tick() async {
    final now = _now();
    // A new position came lately: the car drives (or just stopped).
    final moving = _within(_lastAt, now, freshFor + every);
    // Standing still, or nothing came: ask the broker now and then.
    if (!moving) await _check(now);
    // The last check said the car still writes; good until the next one.
    final written = _within(_writtenAt, now, checkEvery + every * 2);
    final fix = _last;
    if (fix == null || !(moving || written)) return;
    await _send(fix, now);
  }

  /// Asks the broker whether the car still writes its position, at most
  /// every [checkEvery].
  Future<void> _check(DateTime now) async {
    final checked = _checkedAt;
    if (_checking || (checked != null && now.difference(checked) < checkEvery)) return;
    final source = _source;
    if (source == null) return;
    _checking = true;
    _checkedAt = now;
    bool? written;
    try {
      written = await source.isWritten();
    } catch (_) {
      written = null;
    } finally {
      _checking = false;
    }
    if (_source != source) return;
    if (written == true) _writtenAt = _now();
    _setSilent(written != true);
  }

  Future<void> _send(CarFix fix, DateTime at) async {
    final server = _server;
    final id = _deviceId;
    if (server == null || id == null) return;
    final body = osmAndBody(id, fix, at);
    try {
      await _client.post(server, headers: {'content-type': 'application/x-www-form-urlencoded'}, body: body).timeout(every);
    } catch (_) {
      // Offline or the engine is busy: the next tick sends a newer one.
    }
  }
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

class _Changes extends ChangeNotifier {
  void notify() => notifyListeners();
}
