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

  bool get running;

  /// Why the last start or stop failed, in the phone's language.
  String? get error;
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

  /// The shift phone ID and the setup's Traccar URL replace whatever the
  /// settings held; the other settings (interval, stop detection) stay.
  Future<void> _apply(String serverUrl, String deviceId) async {
    await init();
    final c = controller.config;
    if (c == null) return;
    if (c.serverUrl != serverUrl || c.deviceId != deviceId) {
      await controller.saveConfig(c.copyWith(serverUrl: serverUrl, deviceId: deviceId));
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
  Future<void> stop() async {
    await init();
    await controller.stop();
  }

  @override
  bool get running => controller.running;

  @override
  String? get error => controller.startError;
}
