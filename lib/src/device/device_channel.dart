import 'package:buspilot_battery/buspilot_battery.dart';
import 'package:flutter/services.dart';

import '../road/followed_trip.dart' show PhoneFix;
import 'battery_snapshot.dart';

enum LockTaskState { none, pinned, locked }

/// Dedicated-phone state reported by the platform.
class DeviceState {
  const DeviceState({
    this.deviceOwner = false,
    this.lockTaskState = LockTaskState.none,
    this.kioskEnabled = false,
    this.ignoringBatteryOptimizations = false,
    this.online,
    this.appVersion,
  });

  factory DeviceState.fromMap(Map<Object?, Object?> map) => DeviceState(
    deviceOwner: map['deviceOwner'] == true,
    lockTaskState: LockTaskState.values.firstWhere(
      (s) => s.name == map['lockTaskState'],
      orElse: () => LockTaskState.none,
    ),
    kioskEnabled: map['kioskEnabled'] == true,
    ignoringBatteryOptimizations: map['ignoringBatteryOptimizations'] == true,
    online: map['online'] as bool?,
    appVersion: map['appVersion'] as String?,
  );

  /// The app is provisioned as device owner (full kiosk, start on boot).
  final bool deviceOwner;
  final LockTaskState lockTaskState;

  /// Whether kiosk mode is switched on (re-entered on resume as device owner).
  final bool kioskEnabled;
  final bool ignoringBatteryOptimizations;

  /// Whether a network that reaches the internet is up; null if unknown.
  final bool? online;

  /// The app's version name, as in the store ("1.0.0").
  final String? appVersion;
}

/// Talks to `DeviceChannel.kt` (the app's engine only) and to the
/// `buspilot_battery` plugin (every engine, including the background service).
class DeviceChannel {
  DeviceChannel({
    MethodChannel? channel,
    BuspilotBattery? battery,
    DateTime Function()? clock,
  }) : _channel = channel ?? const MethodChannel('org.buspilot.vehicle/device'),
       _battery = battery ?? BuspilotBattery(),
       _clock = clock ?? DateTime.now;

  final MethodChannel _channel;
  final BuspilotBattery _battery;
  final DateTime Function() _clock;

  /// Current battery reading, or null if the platform has none. Works in the
  /// background service too.
  Future<BatterySnapshot?> readBattery() async {
    final map = await _battery.read();
    if (map == null || map['available'] != true) return null;
    return BatterySnapshot.fromMap(map, _clock());
  }

  /// The app's engine only (throws [MissingPluginException] elsewhere).
  Future<DeviceState> readDeviceState() async {
    final map = await _channel.invokeMapMethod<Object?, Object?>(
      'getDeviceState',
    );
    return map == null ? const DeviceState() : DeviceState.fromMap(map);
  }

  Future<void> enterKiosk() => _channel.invokeMethod<void>('enterKiosk');

  Future<void> exitKiosk() => _channel.invokeMethod<void>('exitKiosk');

  /// Keeps the screen on while [on] (the on-the-road screen); Android only
  /// keeps it on while this app's window is shown.
  Future<void> keepScreenOn(bool on) => _channel.invokeMethod<void>('keepScreenOn', {'on': on});

  /// Dims this app's screen, or gives it the phone's own brightness back.
  Future<void> dimScreen(bool dim) => _channel.invokeMethod<void>('dimScreen', {'dim': dim});

  /// How many positions the Traccar SDK keeps on the phone because they are
  /// not sent yet (vehicle-app#186); null where that is not known (no
  /// Android, the background service).
  Future<int?> waitingPositions() async {
    try {
      return await _channel.invokeMethod<int>('waitingPositions');
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  /// The positions behind [waitingPositions] taken after [after], oldest
  /// first: where the phone was while nothing could be sent. Null where that
  /// is not known.
  Future<List<PhoneFix>?> waitingFixes(DateTime after) async {
    try {
      final rows = await _channel.invokeListMethod<Object?>('waitingFixes', {'after': after.millisecondsSinceEpoch});
      return rows == null ? null : [for (final r in rows) ?PhoneFix.fromMap(r)];
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  /// Opens the system list of battery optimisation exceptions. Returns false
  /// if it could not be opened (for example while in kiosk mode).
  Future<bool> openBatteryOptimizationSettings() async =>
      await _channel.invokeMethod<bool>('openBatteryOptimizationSettings') ??
      false;

  /// Opens the system Location settings. Returns false if it could not be
  /// opened (for example while in kiosk mode).
  Future<bool> openLocationSettings() async =>
      await _channel.invokeMethod<bool>('openLocationSettings') ?? false;

  /// Makes (or renames) the quiet notification channel for notices from the
  /// office; the engine sends to it by its ID.
  Future<void> createNoticeChannel(String name) =>
      _channel.invokeMethod<void>('createNoticeChannel', {'id': 'office_notices', 'name': name});

  /// Deletes one of the app's notification channels (cleanup after an
  /// update). The app's engine only.
  Future<void> deleteNotificationChannel(String id) =>
      _channel.invokeMethod<void>('deleteNotificationChannel', {'id': id});
}
