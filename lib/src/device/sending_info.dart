import 'package:flutter/foundation.dart';

import '../tracking/tracking_controller.dart';
import 'device_channel.dart';

/// What the device status screen shows about sending the bus location.
@immutable
class SendingInfo {
  const SendingInfo({this.sharing = false, this.lastSent, this.lastFailed = false, this.waiting, this.phoneCode});

  /// Whether the location is being shared right now.
  final bool sharing;

  /// When a location last got through.
  final DateTime? lastSent;

  /// Whether the newest send attempt did not get through.
  final bool lastFailed;

  /// Positions and reports (tags, phone health) waiting to be sent; null if unknown.
  final int? waiting;

  /// The ID the office sees for this phone.
  final String? phoneCode;
}

/// A [SendingInfo] that changes over time.
abstract class SendingSource implements Listenable {
  SendingInfo get info;

  /// Reads the newest state (the SDK's log is not pushed to the app).
  Future<void> refresh();
}

/// [SendingSource] of the app: the Traccar Client SDK's log and the
/// background service's status, through [TrackingController].
class TrackingSendingSource implements SendingSource {
  TrackingSendingSource(this.controller, {DeviceChannel? device}) : _device = device ?? DeviceChannel();

  final TrackingController controller;
  final DeviceChannel _device;
  int? _positions;

  @override
  void addListener(VoidCallback listener) => controller.addListener(listener);

  @override
  void removeListener(VoidCallback listener) => controller.removeListener(listener);

  @override
  Future<void> refresh() async {
    _positions = await _device.waitingPositions();
    await controller.refreshLogs();
  }

  @override
  SendingInfo get info {
    final c = controller;
    final events = c.companionRunning ? c.companion.eventQueueLength : null;
    final positions = _positions;
    final (lastSent, lastFailed) = lastUpload([for (final e in c.logs) (DateTime.fromMillisecondsSinceEpoch(e.time), e.message)]);
    return SendingInfo(
      sharing: c.running,
      lastSent: lastSent,
      lastFailed: c.running && lastFailed,
      waiting: events == null && positions == null ? null : (events ?? 0) + (positions ?? 0),
      phoneCode: c.config?.deviceId,
    );
  }
}

final _uploadOk = RegExp(r'^Upload response 2\d\d');

/// The time of the newest upload that got through ("Upload response 2xx" in
/// the SDK's log), and whether the newest upload line is a failure.
@visibleForTesting
(DateTime?, bool) lastUpload(List<(DateTime, String)> entries) {
  DateTime? ok;
  bool? failed;
  for (final (time, message) in entries.reversed) {
    final isOk = _uploadOk.hasMatch(message);
    final isUpload = isOk || message.startsWith('Upload response') || message.startsWith('Upload error');
    if (!isUpload) continue;
    failed ??= !isOk;
    if (isOk) {
      ok = time;
      break;
    }
  }
  return (ok, failed ?? false);
}
