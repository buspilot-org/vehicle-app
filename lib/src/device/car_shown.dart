import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Whether Crew is open on the car's screen (Android Auto, vehicle-app#253),
/// also behind another app there, from `CrewEngine.kt`. Always false on other platforms.
class CarShown extends ValueNotifier<bool> {
  CarShown({Stream<Object?>? events}) : this._('carShown', events);

  /// Whether the car's screen shows Crew itself, not another app
  /// (vehicle-app#264).
  CarShown.inFront({Stream<Object?>? events}) : this._('carInFront', events);

  CarShown._(String channel, Stream<Object?>? events) : super(false) {
    _sub = (events ?? _platformEvents(channel))?.listen((e) => value = e == true, onError: (Object e) => debugPrint('car screen: $e'));
  }

  StreamSubscription<Object?>? _sub;

  static Stream<Object?>? _platformEvents(String channel) =>
      Platform.isAndroid ? EventChannel('org.buspilot.vehicle/$channel').receiveBroadcastStream() : null;

  @override
  void dispose() {
    unawaited(_sub?.cancel());
    super.dispose();
  }
}
