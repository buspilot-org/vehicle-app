import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:traccar_client_sdk/traccar_client_sdk.dart' as sdk;

import '../ble/presence_tracker.dart';
import '../ble/tag_filter.dart';
import '../ble/tag_scan_service.dart';
import '../config/config_store.dart';
import '../device/device_health_monitor.dart';
import '../events/events.dart';
import '../l10n/l10n.dart';
import '../setup/setup_store.dart';
import '../shift/shift_outbox.dart';
import 'companion_status.dart';
import 'shift_watch.dart';
import 'traccar_config.dart';

/// Entry point of the background service isolate. Also runs after a reboot
/// or app update (autoRunOnBoot), without the UI.
@pragma('vm:entry-point')
void companionTaskCallback() {
  FlutterForegroundTask.setTaskHandler(CompanionTaskHandler());
}

/// Process-wide name that the isolate owning the event queue file registers.
/// After a restart, the old service isolate can still be shutting down while
/// the new one starts (both run in the same process, so a file lock would
/// not tell them apart).
const _queueOwnerName = 'org.buspilot.events.queueOwner';

/// Message the UI sends to ask the service for a fresh [CompanionStatus].
const statusRequestMessage = 'companionStatusRequest';

/// Message the UI sends before it stops tracking: the service records
/// `tags_on_board`, stops scanning, tries to send the queue and answers with
/// [tripEndedMessage].
const endTripMessage = 'companionEndTrip';
const tripEndedMessage = 'companionTripEnded';

/// Message the UI sends while it is in front, each time it has learned that
/// the shift is still open: [ShiftWatch] then waits (vehicle-app#135).
const appWatchesShiftMessage = 'companionAppWatchesShift';

/// Runs inside our foreground service, next to the Traccar Client SDK's own
/// service (which sends the positions): scans for the operator's tags, reads
/// the battery, turns both into vehicle events and sends them to the engine.
class CompanionTaskHandler extends TaskHandler {
  JsonlQueue<VehicleEvent>? _queue;
  EventUploader? _uploader;
  http.Client? _client;
  TagFilter _filter = TagFilter();
  TagScanService? _scan;
  StreamSubscription<PresenceEvent>? _presence;
  DeviceHealthMonitor? _health;
  final _healthEvents = HealthEventScheduler();
  String? _error;
  bool _stopping = false;
  bool _tripEnded = false;
  ReceivePort? _ownerPort;

  /// Whether this phone's shift is still open (server#33); stops sending
  /// when the server has ended it while the UI was not running.
  ShiftWatch? _shiftWatch;
  bool _stoppingForEndedShift = false;

  /// On a shift phone: asks the app for the driver's token when there is
  /// something to send (server#35).
  EventAccessRequests? _access;

  bool _shiftPhone = false;

  static String _queueFile({required bool shiftPhone}) => shiftPhone ? 'shift_events.jsonl' : 'vehicle_events.jsonl';

  /// How long a shift phone keeps events it could not send. The engine takes
  /// those of a shift that ended within a day.
  static const shiftEventsFor = Duration(hours: 24);

  /// Texts for the UI (sent as strings in [CompanionStatus]): this isolate
  /// has no BuildContext, so they are looked up for the phone's language,
  /// which the UI follows too (see appL10n). Read once per service start; a
  /// language change applies when tracking is restarted.
  final AppLocalizations _l10n = appL10n();

  @override
  Future<void> onStart(DateTime timestamp, TaskStarter starter) async {
    _shiftWatch = ShiftWatch();
    final config = await ConfigStore().load();
    if (!config.isValid(allowHttp: kDebugMode)) {
      _error = _l10n.errServiceSettingsIncomplete;
      _publish();
      return;
    }
    // A shift phone reports its health with the driver's sign-in, and
    // nothing else: tags are about passengers (server#35). A bus screen
    // reports nothing.
    final setup = SetupStore();
    final shiftPhone = _shiftPhone = await setup.mode() == AppMode.shifts;
    if (!await _acquireQueueOwnership()) return; // Stopped while waiting.
    try {
      final dir = await getApplicationSupportDirectory();
      // Each use of the phone has its own file, and starting one forgets the
      // other's: a driver's readings never go out as those of a fixed bus.
      final other = File('${dir.path}/events/${_queueFile(shiftPhone: !shiftPhone)}');
      if (await other.exists()) await other.delete();
      _queue = await JsonlQueue.open<VehicleEvent>(
        File('${dir.path}/events/${_queueFile(shiftPhone: shiftPhone)}'),
        toJson: (e) => e.toJson(),
        fromJson: VehicleEvent.fromJson,
        maxLength: 20000,
      );
    } on Exception catch (e) {
      _error = _l10n.errQueueOpen('$e');
      _publish();
      return;
    }
    if (_stopping) return;
    EventSender? sender;
    if (shiftPhone) {
      final client = _client = http.Client();
      final access = _access = EventAccessRequests(FlutterForegroundTask.sendDataToMain);
      final outbox = ShiftOutbox();
      sender = ShiftEventSender(
        client: client,
        access: access.ask,
        maySend: () async => !await outbox.startOrEndWaits(await setup.currentShiftUser(), currentShiftId: await setup.currentShiftId()),
        l10n: _l10n,
      );
    } else if (config.engineConfigured) {
      final client = http.Client();
      _client = client;
      sender = HttpEventSender(
        l10n: _l10n,
        client: client,
        engineUrl: config.engineUrl,
        vehicleToken: config.vehicleToken,
      );
    }
    _uploader = EventUploader(
      l10n: _l10n,
      queue: _queue!,
      deviceId: config.deviceId,
      sender: sender,
      only: shiftPhone ? VehicleEventType.deviceHealth : null,
      maxAge: shiftPhone ? shiftEventsFor : null,
    );

    _filter = config.tagFilter;
    if (!_filter.isEmpty) {
      final scan = TagScanService(filter: _filter);
      _scan = scan;
      _presence = scan.tracker.events.listen(
        (e) => _record(tagEventFor(e, _filter)),
      );
      scan.state.addListener(_publish);
      unawaited(scan.start());
    }

    final health = DeviceHealthMonitor(readDeviceState: false);
    _health = health;
    health.addListener(_onHealth);
    health.start();

    unawaited(_flush());
  }

  void _onHealth() {
    final health = _health;
    if (health == null) return;
    // Without a sender (a bus screen), nothing is kept (EventUploader.record);
    // the UI still shows the battery and warnings.
    if (_uploader?.configured ?? false) _record(_healthEvents.onReading(health.snapshot, health.warnings));
    _publish();
  }

  void _record(VehicleEvent? event) {
    final uploader = _uploader;
    if (event == null || uploader == null || _stopping) return;
    unawaited(
      uploader
          .record(event)
          .then(
            (_) => _publish(),
            onError: (Object e) {
              // For example a full disk. The event is lost; say so.
              _error = _l10n.errEventStore('$e');
              _publish();
            },
          ),
    );
  }

  /// Waits until no other isolate owns the queue file. After 20 seconds the
  /// old owner is taken to be gone (for example killed during shutdown).
  /// Returns false if this service is stopped while waiting.
  Future<bool> _acquireQueueOwnership() async {
    final port = ReceivePort();
    _ownerPort = port;
    final deadline = DateTime.now().add(const Duration(seconds: 20));
    while (!IsolateNameServer.registerPortWithName(
      port.sendPort,
      _queueOwnerName,
    )) {
      if (_stopping || _ownerPort != port) {
        port.close();
        return false;
      }
      if (DateTime.now().isAfter(deadline)) {
        IsolateNameServer.removePortNameMapping(_queueOwnerName);
      } else {
        await Future<void>.delayed(const Duration(milliseconds: 200));
      }
    }
    if (_stopping) {
      _releaseQueueOwnership();
      return false;
    }
    return true;
  }

  void _releaseQueueOwnership() {
    final port = _ownerPort;
    if (port == null) return;
    final owner = IsolateNameServer.lookupPortByName(_queueOwnerName);
    if (owner == port.sendPort) {
      IsolateNameServer.removePortNameMapping(_queueOwnerName);
    }
    port.close();
    _ownerPort = null;
  }

  @override
  void onRepeatEvent(DateTime timestamp) {
    unawaited(_flush());
    unawaited(_watchShift());
    unawaited(_watchRecording(timestamp));
  }

  DateTime? _recordingLookedAt;

  /// The app was closed during a drive that records a route's line
  /// (vehicle-app#228) and did not come back: the positions go out at the
  /// usual pace again.
  Future<void> _watchRecording(DateTime now) async {
    final looked = _recordingLookedAt;
    if (_stopping || (looked != null && now.difference(looked).abs() < KeptRecording.seenEvery)) return;
    _recordingLookedAt = now;
    final store = ConfigStore();
    final kept = await store.recording();
    if (kept == null || !kept.forgotten(DateTime.now()) || _stopping) return;
    try {
      await sdk.TraccarClientSdk().setConfig(toTraccarConfig(await store.load()));
      // Only now: else tried again next time.
      await store.setRecording(null);
    } on Exception catch (e) {
      _error = _l10n.errApplyFailed('$e');
      _publish();
    }
  }

  /// Every few minutes: is this phone's shift still open? When the server
  /// says no, stop the SDK and this service. Offline keeps the current state.
  Future<void> _watchShift() async {
    final watch = _shiftWatch;
    if (watch == null || _stopping || _stoppingForEndedShift) return;
    final result = await watch.tick();
    if (result != ShiftWatchResult.ended || _stopping) return;
    _stoppingForEndedShift = true;
    final traccar = sdk.TraccarClientSdk();
    try {
      await traccar.stop();
      if (await traccar.isTracking()) {
        // Not stopped (no tracker in this process?): try again next time.
        _stoppingForEndedShift = false;
        return;
      }
      // Like TrackingController.stop: only once the SDK stopped, so it does
      // not come back after a reboot. The UI shows the ended shift when it
      // opens (its own check).
      await ConfigStore().setTrackingEnabled(false);
      await ConfigStore().setRecording(null);
    } on Exception catch (e) {
      _error = _l10n.errStopFailed('$e');
      _publish();
      _stoppingForEndedShift = false;
      return;
    }
    await _endTrip();
    await FlutterForegroundTask.stopService();
  }

  @override
  void onReceiveData(Object data) {
    if (_access?.receive(data) ?? false) return;
    if (data == statusRequestMessage) _publish();
    if (data == endTripMessage) unawaited(_endTrip());
    if (data == appWatchesShiftMessage) _shiftWatch?.appWatches();
  }

  /// Records which tags are still on board, stops scanning and tries to send
  /// everything before the UI stops the service.
  Future<void> _endTrip() async {
    if (!_tripEnded) {
      _tripEnded = true;
      final scan = _scan;
      final uploader = _uploader;
      if (scan != null && uploader != null) {
        // Read before stop(): stopping forgets the present tags.
        final event = tagsOnBoardEvent(
          scan.tracker.present,
          _filter,
          DateTime.now(),
        );
        await _presence?.cancel();
        _presence = null;
        await scan.stop();
        try {
          await uploader.record(event);
        } on Exception catch (e) {
          _error = _l10n.errEventStore('$e');
        }
      }
      if (_shiftPhone) {
        // The driver ends the shift: health readings never hold that up.
        // What does not go out now waits for the next shift.
        unawaited(_flush());
      } else {
        try {
          await _flush().timeout(const Duration(seconds: 5));
        } on TimeoutException {
          // Sent on the next start.
        }
      }
    }
    FlutterForegroundTask.sendDataToMain({'type': tripEndedMessage});
  }

  Future<void> _flush() async {
    final uploader = _uploader;
    if (uploader == null || _stopping) return;
    await uploader.flushIfDue();
    _publish();
  }

  void _publish() {
    final uploader = _uploader;
    final scan = _scan;
    final health = _health;
    final status = CompanionStatus(
      engineConfigured: uploader?.configured ?? false,
      // Not on a shift phone: the driver has nothing to do about waiting
      // health readings, and "waiting to be sent" means the bus's position.
      eventQueueLength: _shiftPhone ? 0 : uploader?.queue.length ?? 0,
      eventsDropped: uploader?.queue.droppedCount ?? 0,
      eventsSent: uploader?.sentCount ?? 0,
      lastEventsSentAt: uploader?.lastSentAt,
      nextEventAttempt: uploader?.nextAttempt,
      eventError: uploader?.lastError,
      tagsConfigured: !_filter.isEmpty,
      tagScan: scan?.state.value.toString(),
      tagsPresent: scan?.tracker.present.length ?? 0,
      batteryLevel: health?.snapshot?.level,
      warnings: [for (final w in health?.warnings ?? const []) w.code],
      error: _error ?? health?.error,
    );
    FlutterForegroundTask.sendDataToMain(status.toMessage());
  }

  @override
  Future<void> onDestroy(DateTime timestamp, bool isTimeout) async {
    _stopping = true;
    _shiftWatch?.close();
    await _presence?.cancel();
    _presence = null;
    _health?.removeListener(_onHealth);
    _health?.dispose();
    final scan = _scan;
    scan?.state.removeListener(_publish);
    // Abort a running send, let the queue write that follows finish, then
    // hand the queue file over to a restarted service.
    _uploader?.stop();
    _access?.close();
    _client?.close();
    try {
      await scan?.dispose().timeout(const Duration(seconds: 5));
      await _uploader?.idle.timeout(const Duration(seconds: 5));
      // Read the queue lock only now, so it includes writes the flush made
      // while finishing.
      await _queue?.idle.timeout(const Duration(seconds: 5));
    } on TimeoutException {
      // Give up waiting; ownership is released below either way.
    }
    _releaseQueueOwnership();
  }
}
