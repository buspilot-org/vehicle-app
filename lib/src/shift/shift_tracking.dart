import 'package:flutter/foundation.dart';

import '../tracking/tracking_controller.dart';

/// Starts and stops positions for a shift. [TrackingShiftTracking] drives the
/// Traccar Client SDK through [TrackingController]; tests use a fake.
abstract class ShiftTracking {
  Future<void> init();

  /// Sends positions to [serverUrl] as [deviceId]. Returns false (and sets
  /// [error]) when it did not start.
  Future<bool> start({required String serverUrl, required String deviceId});

  /// Starts again after an app restart if a shift was tracking.
  Future<void> resume({required String serverUrl, required String deviceId});

  Future<void> stop();

  /// Where positions go from now on, also the ones kept on the phone, without
  /// starting or stopping anything (vehicle-app#220).
  Future<void> sendTo({required String serverUrl, required String deviceId});

  /// The drive for which positions come more often, see [setRecording].
  String? get recording;

  /// Sends positions more often while the drive [tripId] records a route's
  /// line (vehicle-app#228); null: at the usual pace. [stop] ends it too.
  Future<void> setRecording(String? tripId);

  /// Positions are sent now: for what the screen says and for a start.
  bool get running;

  /// [running], or it goes on by itself once the phone gives its location
  /// again: for every decision to [stop].
  bool get active;

  /// Positions are sent, but only rough ones (an iPad without GPS,
  /// vehicle-app#303).
  bool get rough;

  /// Notifies when [running], [active] or [rough] may have changed.
  Listenable get changes;

  /// Why the last start or stop failed, in the phone's language.
  String? get error;

  /// The app is in front and checks the shift itself: the background
  /// service skips its own check for a while (vehicle-app#135).
  void appWatchesShift();
}

class TrackingShiftTracking implements ShiftTracking {
  TrackingShiftTracking(this.controller);

  final TrackingController controller;
  bool _initialized = false;

  @override
  Future<void> init() async {
    if (_initialized) return;
    _initialized = true;
    await controller.init();
  }

  /// The shift phone ID and the setup's position URL replace whatever the
  /// settings held; the other settings (interval, stop detection) stay.
  Future<void> _apply(String serverUrl, String deviceId) async {
    await init();
    final c = controller.config;
    if (c == null) return;
    // The token in the settings belongs to one vehicle (a phone set up
    // before shifts), and a shift may be on another one. A shift phone sends
    // its health with the driver's sign-in instead (ShiftEventSender).
    if (c.serverUrl != serverUrl || c.deviceId != deviceId || c.engineUrl.isNotEmpty || c.vehicleToken.isNotEmpty) {
      await controller.saveConfig(c.copyWith(serverUrl: serverUrl, deviceId: deviceId, engineUrl: '', vehicleToken: ''));
    }
  }

  @override
  Future<bool> start({required String serverUrl, required String deviceId}) async {
    await _apply(serverUrl, deviceId);
    await controller.start();
    return controller.running && controller.startError == null;
  }

  @override
  Future<void> resume({required String serverUrl, required String deviceId}) async {
    await _apply(serverUrl, deviceId);
    await controller.resumeIfEnabled();
  }

  @override
  Future<void> sendTo({required String serverUrl, required String deviceId}) => _apply(serverUrl, deviceId);

  /// TrackingController skips a stop while it is busy (a start or a
  /// settings change in progress), so wait for that, and try once more if
  /// the SDK still runs: positions must not continue after a shift.
  @override
  Future<void> stop() async {
    await init();
    for (var attempt = 0; attempt < 2; attempt++) {
      for (var i = 0; i < 100 && controller.busy; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      await controller.stop();
      if (!controller.active) return;
    }
  }

  @override
  String? get recording => controller.recording;

  @override
  Future<void> setRecording(String? tripId) => controller.setRecording(tripId);

  @override
  bool get running => controller.running;

  @override
  bool get active => controller.active;

  @override
  bool get rough => controller.roughLocation;

  @override
  Listenable get changes => controller;

  @override
  String? get error => controller.startError;

  @override
  void appWatchesShift() => controller.appWatchesShift();
}
