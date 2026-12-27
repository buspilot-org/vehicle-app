import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../map/geo_point.dart';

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
/// front, and this device is the one that sends the bus's positions
/// ([sending]): another one may lie in the office. Null while unknown.
class OwnPosition extends ValueNotifier<OwnFix?> with WidgetsBindingObserver {
  OwnPosition({required this.sending, Stream<Object?> Function()? events}) : _events = events ?? _platformEvents, super(null) {
    WidgetsBinding.instance.addObserver(this);
  }

  final bool Function() sending;
  final Stream<Object?> Function() _events;

  /// Without a new place for this long, the last one no longer counts.
  static const fresh = Duration(seconds: 10);

  static Stream<Object?> _platformEvents() => Platform.isAndroid
      ? const EventChannel('org.buspilot.vehicle/ownPosition').receiveBroadcastStream()
      : const Stream.empty();

  bool _wanted = false;
  bool _front = true;
  bool _disposed = false;
  StreamSubscription<Object?>? _sub;
  Timer? _old;

  /// The map says whether it follows the bus now; again with every change,
  /// so that [sending] is looked at again too.
  void want(bool wanted) {
    _wanted = wanted;
    _sync();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _front = state == AppLifecycleState.resumed || state == AppLifecycleState.inactive;
    _sync();
  }

  void _sync() {
    if (_disposed) return;
    final on = _wanted && _front && sending();
    if (on == (_sub != null)) return;
    if (on) {
      _sub = _events().listen(_onEvent, onError: (Object e) => debugPrint('own position: $e'));
    } else {
      _stop();
      value = null;
    }
  }

  void _onEvent(Object? event) {
    if (!sending()) return _sync();
    final fix = OwnFix.fromEvent(event);
    if (fix == null) return;
    _old?.cancel();
    _old = Timer(fresh, () => value = null);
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
    _stop();
    super.dispose();
  }
}
