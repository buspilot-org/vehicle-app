import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:permission_handler/permission_handler.dart' show PermissionStatus;

import '../shift/shift_tracking.dart';
import '../tracking/tracking_permissions.dart';

/// Whether Crew runs on a car's screen (Automotive Grade Linux, through the
/// ivi-homescreen Flutter embedder) instead of a phone or tablet
/// (vehicle-app#150).
///
/// A car screen has no Android services: no Traccar Client SDK, no
/// foreground service, no Bluetooth tags, no battery, no camera, no web view
/// and no permissions to ask for. Those parts are off there; the bus's
/// position comes from the car later (vehicle-app#151).
bool get carScreen => carScreenOverride ?? Platform.isLinux;

/// Tests set this to try the car screen on any host; null: the platform.
@visibleForTesting
bool? carScreenOverride;

/// No permissions to ask for on a car screen: everything counts as granted,
/// so the shift flows never open the Android permission screen.
class CarScreenPermissions extends TrackingPermissions {
  const CarScreenPermissions();

  static const _granted = PermissionState(
    notifications: PermissionStatus.granted,
    location: PermissionStatus.granted,
    locationAlways: PermissionStatus.granted,
    activityRecognition: PermissionStatus.granted,
    locationServiceOn: true,
    batteryOptimizationOff: true,
    bluetooth: PermissionStatus.granted,
  );

  @override
  Future<PermissionState> check() async => _granted;

  @override
  Future<void> requestNotifications() async {}

  @override
  Future<void> requestLocation() async {}

  @override
  Future<void> requestLocationAlways() async {}

  @override
  Future<void> requestActivityRecognition() async {}

  @override
  Future<void> requestBluetooth() async {}

  @override
  Future<void> requestBatteryExemption() async {}

  @override
  Future<void> openSettings() async {}

  @override
  Future<void> openLocationSettings() async {}
}

/// Positions on a car screen: none from the app itself yet. The shift
/// starts and runs; the shift screen says honestly that this device sends no
/// positions, until the car's own position is sent (vehicle-app#151).
class CarScreenTracking implements ShiftTracking {
  final _changes = ChangeNotifier();

  @override
  Future<void> init() async {}

  @override
  Future<bool> start({required String serverUrl, required String deviceId}) async => true;

  @override
  Future<void> resume({required String serverUrl, required String deviceId}) async {}

  @override
  Future<void> stop() async {}

  @override
  bool get running => false;

  @override
  Listenable get changes => _changes;

  @override
  String? get error => null;

  @override
  void appWatchesShift() {}
}
