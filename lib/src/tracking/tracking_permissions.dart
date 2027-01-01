import 'package:flutter/foundation.dart';
import 'package:permission_handler/permission_handler.dart';

import '../device/device_channel.dart';
import '../device/iphone.dart';

/// What tracking needs from Android, checked in one go.
///
/// The Traccar Client SDK checks fine + background location, notifications
/// and activity recognition itself when tracking starts, and shows its own
/// prompts for anything missing; it also opens the battery optimisation
/// list once. The permission screen asks for all of these first, so the SDK
/// finds them granted and shows nothing.
class PermissionState {
  const PermissionState({
    required this.notifications,
    required this.location,
    required this.locationAlways,
    required this.activityRecognition,
    required this.locationServiceOn,
    required this.batteryOptimizationOff,
    required this.bluetooth,
    this.alwaysNeeded = true,
  });

  /// On an iPhone a shift started with the app open also tracks with "while
  /// using the app"; "always" is only better (trial, vehicle-app#297).
  final bool alwaysNeeded;

  /// Notification permission (Android 13+). Without it the foreground
  /// service notification is hidden.
  final PermissionStatus notifications;

  /// Precise location while in use.
  final PermissionStatus location;

  /// "Allow all the time".
  final PermissionStatus locationAlways;

  /// "Physical activity": stop detection (pause GPS while parked).
  final PermissionStatus activityRecognition;

  /// Whether location is switched on in the phone's quick settings.
  final bool locationServiceOn;

  /// Whether the app is exempt from battery optimisation, so Android does
  /// not stop tracking to save power.
  final bool batteryOptimizationOff;

  /// "Nearby devices" (BLUETOOTH_SCAN) for tag scanning.
  final PermissionStatus bluetooth;

  bool get notificationsGranted => notifications.isGranted;
  bool get locationWhileInUse => location.isGranted;
  bool get locationDeniedForever => location.isPermanentlyDenied;
  bool get locationAlwaysGranted => locationAlways.isGranted;
  /// Enough to track a shift.
  bool get locationEnough => locationWhileInUse && (locationAlwaysGranted || !alwaysNeeded);
  bool get activityGranted => activityRecognition.isGranted;
  bool get bluetoothGranted => bluetooth.isGranted;

  /// Everything tracking cannot work without (or that the SDK would
  /// otherwise prompt for when tracking starts).
  bool get requiredGranted =>
      notificationsGranted &&
      locationEnough &&
      activityGranted &&
      locationServiceOn &&
      batteryOptimizationOff;

  bool get allGranted => requiredGranted && bluetoothGranted;
}

class TrackingPermissions {
  const TrackingPermissions();

  /// Refused for good, or never asked for on this phone: the button offers
  /// the settings, which always work. Only a request tells; a status check
  /// just says "denied" (vehicle-app#278). Lasts as long as the app runs: the
  /// next request tells again.
  static final _noQuestion = <Permission>{};

  /// Android's "no" without a question took 1.3 s on a slow emulator; a
  /// person who reads the question usually takes longer than this. Misses are
  /// small: a very quick answer opens the settings, too, and on a very slow
  /// phone only the button changes and the next tap opens them.
  static const _withoutQuestion = Duration(seconds: 2);

  /// Before Android 13 there is no question about notifications at all: "no"
  /// comes back at once.
  static const _atOnce = Duration(milliseconds: 300);

  @visibleForTesting
  static DateTime Function() clock = DateTime.now;

  @visibleForTesting
  static void forgetRefusals() => _noQuestion.clear();

  static Future<PermissionStatus> _status(Permission p) async {
    final s = await p.status;
    if (s.isGranted) _noQuestion.remove(p);
    return s.isDenied && _noQuestion.contains(p) ? PermissionStatus.permanentlyDenied : s;
  }

  /// An iPhone has no such questions for the others, or Crew does not need
  /// them there.
  static Future<PermissionState> _checkIphone() async {
    final always = await Permission.locationAlways.status;
    return PermissionState(
      notifications: PermissionStatus.granted,
      location: await _iphoneLocationStatus(),
      locationAlways: always.isDenied && ((await _iphoneLocation())?.alwaysAsked ?? false) ? PermissionStatus.permanentlyDenied : always,
      activityRecognition: PermissionStatus.granted,
      locationServiceOn: await Permission.location.serviceStatus.isEnabled,
      batteryOptimizationOff: true,
      bluetooth: PermissionStatus.granted,
      alwaysNeeded: false,
    );
  }

  /// Without "precise" it counts as refused, as when the phone's owner or
  /// company locked it: only the settings change it.
  static Future<PermissionStatus> _iphoneLocationStatus() async {
    final s = await Permission.locationWhenInUse.status;
    if (s.isRestricted) return PermissionStatus.permanentlyDenied;
    if (!s.isGranted) return s;
    return (await _iphoneLocation())?.precise ?? true ? s : PermissionStatus.permanentlyDenied;
  }

  static Future<IphoneLocation?> _iphoneLocation() async {
    try {
      return await IphoneLocation.read();
    } on Exception {
      return null;
    }
  }

  Future<PermissionState> check() async => onIphone ? _checkIphone() : PermissionState(
    notifications: await _status(Permission.notification),
    location: await _status(Permission.location),
    locationAlways: await _status(Permission.locationAlways),
    activityRecognition: await _status(Permission.activityRecognition),
    locationServiceOn: await Permission.location.serviceStatus.isEnabled,
    batteryOptimizationOff:
        await Permission.ignoreBatteryOptimizations.status.isGranted,
    bluetooth: await _status(Permission.bluetoothScan),
  );

  Future<void> requestNotifications() => _request(Permission.notification);

  /// For what works without notifications, too: asks until the first refusal
  /// and never opens the settings. Android stops asking after the second
  /// refusal, and a shift needs them: that question is left for the shift.
  Future<void> offerNotifications() async {
    const p = Permission.notification;
    if (await p.isGranted || await p.shouldShowRequestRationale) return;
    await p.request();
  }

  /// "While using the app" (precise).
  Future<void> requestLocation() => onIphone ? _requestIphoneLocation() : _request(Permission.location);

  /// iOS asks once; its first "no" is final, and the button then offers the
  /// settings. Nobody is sent there on top of an answer.
  static Future<void> _requestIphoneLocation() async {
    if ((await _iphoneLocationStatus()).isPermanentlyDenied) {
      await openAppSettings();
    } else {
      await Permission.locationWhenInUse.request();
    }
  }

  /// "Allow all the time" (Android shows its settings page for that on
  /// Android 11+). Needs [requestLocation] first.
  Future<void> requestLocationAlways() => onIphone ? IphoneLocation.askAlways() : _request(Permission.locationAlways);

  Future<void> requestActivityRecognition() =>
      _request(Permission.activityRecognition);

  Future<void> requestBluetooth() => _request(Permission.bluetoothScan);

  /// Android can always ask for this one again.
  Future<void> requestBatteryExemption() =>
      Permission.ignoreBatteryOptimizations.request();

  Future<void> openSettings() => openAppSettings();

  Future<void> openLocationSettings() async {
    try {
      await DeviceChannel().openLocationSettings();
    } on Exception {
      // Kiosk mode or no such settings page; the step stays open.
    }
  }

  /// Requests [p], or opens the app settings if Android will not ask again.
  static Future<void> _request(Permission p) async {
    if ((await _status(p)).isPermanentlyDenied) {
      await openAppSettings();
      return;
    }
    // True after one refusal: Android then asks a second and last time.
    final lastQuestion = await p.shouldShowRequestRationale;
    final asked = clock();
    final answer = await p.request();
    final took = clock().difference(asked);
    // Android showed nothing, so the tap must still lead somewhere. The time
    // is there because Android also says "refused for good" after some real
    // questions, such as the one for the precise location: nobody is sent to
    // the settings on top of an answer, the button offers them from then on.
    final nothingShown = answer.isPermanentlyDenied ? !lastQuestion && took < _withoutQuestion : answer.isDenied && took < _atOnce;
    if (nothingShown || answer.isPermanentlyDenied) _noQuestion.add(p);
    if (nothingShown) await openAppSettings();
  }
}
