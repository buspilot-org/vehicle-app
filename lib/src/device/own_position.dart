import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../map/geo_point.dart';
import '../map/map_view_mode.dart' show BusHeading, metresBetween;

/// Where this device is, how it moves (null: unknown).
@immutable
class OwnFix {
  const OwnFix({required this.at, this.heading, this.speedKmh});

  final GeoPoint at;

  /// Degrees from north, clockwise.
  final double? heading;
  final double? speedKmh;

  /// From `OwnPosition.kt`; null for a place too vague for a street map.
  static OwnFix? fromEvent(Object? e) {
    if (e is! Map) return null;
    final lat = e['lat'], lon = e['lon'], accuracy = e['accuracy'];
    if (lat is! double || lon is! double) return null;
    if (accuracy is double && accuracy > maxAccuracyMetres) return null;
    return OwnFix(at: GeoPoint(lat, lon), heading: e['bearing'] as double?, speedKmh: e['speedKmh'] as double?);
  }

  static const maxAccuracyMetres = 50.0;
}

/// This device's own place, about once a second, for the map on a tablet
/// (vehicle-app#249). The engine's place comes only with every trip update.
///
/// Android is asked only while the map wants it ([want]), the app is in
/// front (or the car's screen shows it, [OwnPosition.inCar]), and this device is the one that sends the bus's positions
/// ([sending]): another one may lie in the office. Null while unknown.
class OwnPosition extends ValueNotifier<OwnFix?> with WidgetsBindingObserver {
  OwnPosition({required this.sending, Stream<Object?> Function()? events}) : _events = events ?? _platformEvents, _needsFront = true, super(null) {
    WidgetsBinding.instance.addObserver(this);
  }

  /// For the car's screen (vehicle-app#255), also with the phone locked.
  OwnPosition.inCar({required this.sending, Stream<Object?> Function()? events})
    : _events = events ?? _carEvents, _needsFront = false, super(null) {
    WidgetsBinding.instance.addObserver(this);
  }

  final bool _needsFront;

  final bool Function() sending;
  final Stream<Object?> Function() _events;

  /// Without a new place for this long, the last one no longer counts.
  static const fresh = Duration(seconds: 10);

  static Stream<Object?> _platformEvents() => Platform.isAndroid
      ? const EventChannel('org.buspilot.vehicle/ownPosition').receiveBroadcastStream()
      : const Stream.empty();

  static Stream<Object?> _carEvents() => Platform.isAndroid
      ? const EventChannel('org.buspilot.vehicle/carPosition').receiveBroadcastStream()
      : const Stream.empty();

  /// Android gave no positions (no permission, no such provider): asked again
  /// only after this.
  static const retryAfter = Duration(seconds: 30);

  /// A standing bus keeps its place unless it is this far from it: GPS
  /// wanders, and the map would never rest at the terminal.
  static const wanderMetres = 10.0;

  bool _wanted = false;
  bool _front = true;
  bool _disposed = false;
  StreamSubscription<Object?>? _sub;
  Timer? _old;
  Timer? _pause;

  /// The map says whether it follows the bus now; again with every change,
  /// so that [sending] is looked at again too.
  void want(bool wanted) {
    _wanted = wanted;
    _sync();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final front = state == AppLifecycleState.resumed || state == AppLifecycleState.inactive;
    // Back from the settings, perhaps with the permission.
    if (front && !_front) _endPause();
    _front = front;
    _sync();
  }

  void _sync() {
    if (_disposed) return;
    final on = _wanted && (_front || !_needsFront) && sending();
    if (on == (_sub != null)) return;
    if (on) {
      if (_pause != null) return;
      _sub = _events().listen(_onEvent, onError: (Object e) => debugPrint('own position: $e'), onDone: _onDone);
    } else {
      _stop();
      value = null;
    }
  }

  void _onDone() {
    if (_disposed) return;
    _stop();
    value = null;
    _pause = Timer(retryAfter, () => _pause = null); // then with the map's next want
  }

  void _endPause() {
    _pause?.cancel();
    _pause = null;
  }

  void _onEvent(Object? event) {
    if (!sending()) return _sync();
    final fix = OwnFix.fromEvent(event);
    if (fix == null) return;
    _old?.cancel();
    _old = Timer(fresh, () => value = null);
    final last = value, speed = fix.speedKmh;
    final stands = speed != null && speed < BusHeading.slowKmh;
    if (last != null && stands && metresBetween(last.at, fix.at) < wanderMetres) return;
    value = fix;
  }

  void _stop() {
    unawaited(_sub?.cancel());
    _sub = null;
    _old?.cancel();
    _old = null;
  }

  @override
  void dispose() {
    _disposed = true;
    WidgetsBinding.instance.removeObserver(this);
    _endPause();
    _stop();
    super.dispose();
  }
}
