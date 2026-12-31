import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Whether the car's screen shows Crew now (Android Auto, vehicle-app#253),
/// from `CrewEngine.kt`. Always false on other platforms.
class CarShown extends ValueNotifier<bool> {
  CarShown({Stream<Object?>? events}) : super(false) {
    _sub = (events ?? _platformEvents())?.listen((e) => value = e == true, onError: (Object e) => debugPrint('car screen: $e'));
  }

  StreamSubscription<Object?>? _sub;

  static Stream<Object?>? _platformEvents() =>
      Platform.isAndroid ? const EventChannel('org.buspilot.vehicle/carShown').receiveBroadcastStream() : null;

  @override
  void dispose() {
    unawaited(_sub?.cancel());
    super.dispose();
  }
}
