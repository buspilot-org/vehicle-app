import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:path_provider/path_provider.dart';
import 'package:traccar_client_sdk/traccar_client_sdk.dart' as sdk;

import '../config/config_store.dart';
import '../config/tracking_config.dart';
import '../device/device_channel.dart';
import '../device/iphone.dart';
import '../events/shift_event_sender.dart';
import '../l10n/l10n.dart';
import 'companion_status.dart';
import 'companion_task_handler.dart';
import 'shift_watch.dart';
import 'traccar_config.dart';

/// Call once in `main()` before `runApp`.
void initTrackingCommunication() {
  FlutterForegroundTask.initCommunicationPort();
}

/// The Traccar Client SDK's notification ID and channel
/// (`TrackerService.NOTIFICATION_ID` / `CHANNEL_ID` in SDK 1.1.4).
///
/// Our background service posts its foreground notification with the same
/// ID, so both services share one notification: Android keeps a notification
/// that another foreground service of the app still uses when one of them
/// stops. If a future SDK changes the ID, the phone just shows two
/// notifications; nothing breaks.
const sharedNotificationId = 0x7AC0;
const sharedNotificationChannelId = 'tracker';

/// UI-side control of tracking.
///
/// Two parts run while tracking is on:
/// - The Traccar Client SDK sends positions to the Buspilot engine
///   (`/v1/positions`, OsmAnd protocol). It runs natively in
///   its own foreground service, pauses GPS while the bus is parked (stop
///   detection), buffers positions in SQLite and restarts itself after a
///   reboot. It has no position callback; the app only sees its log.
/// - Our background service ([companionTaskCallback], flutter_foreground_task)
///   runs tag scanning, device health and the vehicle event upload in a
///   Flutter engine of its own, so it keeps running without the UI and
///   restarts after a reboot (autoRunOnBoot).
///
/// On an iPhone only the SDK runs (trial, vehicle-app#297): no tags, no device
/// health. The app itself keeps running while positions come, so it checks
/// here whether the shift is still open ([ShiftWatch]).
class TrackingController extends ChangeNotifier {
  TrackingController({ConfigStore? store, sdk.TraccarClientSdk? traccar, ShiftWatch? shiftWatch, this._iphoneLocation = IphoneLocation.read})
    : store = store ?? ConfigStore(),
      _sdk = traccar ?? sdk.TraccarClientSdk(),
      _shiftWatch = onIphone ? shiftWatch ?? ShiftWatch() : null;

  /// Only on an iPhone; else the background service has its own.
  final ShiftWatch? _shiftWatch;
  Timer? _shiftTimer;

  final Future<IphoneLocation> Function() _iphoneLocation;

  /// On an iPhone: tracking is wanted, but iOS gives no location or only an
  /// approximate one. The SDK is stopped meanwhile (it would send places
  /// kilometres away) and started again once the location is back.
  bool _waitsForLocation = false;

  bool _sdkOn = false;

  /// On an iPhone or iPad: positions go out, but the last four looks that
  /// found a new one found only a rough one, as on an iPad without GPS (vehicle-app#303).
  bool get roughLocation => running && _roughLooks >= 4;
  int _roughLooks = 0;

  /// Tracks, or will by itself ([running] is false while it waits for the
  /// location). To be stopped with the shift in both cases.
  bool get active => _sdkOn || _waitsForLocation;

  /// Whether our background service exists on this phone.
  bool get _hasCompanion => _shiftWatch == null;

  final ConfigStore store;
  final sdk.TraccarClientSdk _sdk;

  /// Bump when the background service's callback, notification ID or type
  /// changes. A service started by an older app version (it keeps running
  /// across an app update, with the old settings) is then stopped and
  /// started again.
  static const serviceVersion = 2;

  /// Plain http:// servers are allowed in debug builds only.
  static const allowHttp = kDebugMode;

  TrackingConfig? config;

  /// Whether the SDK is tracking (positions).
  bool running = false;

  /// Whether our background service (tags, health, events) is running.
  bool companionRunning = false;
  CompanionStatus companion = const CompanionStatus();

  /// Why the last start, stop or settings change failed, in the phone's
  /// language (no BuildContext here; see appL10n).
  String? startError;
  List<sdk.LogEntry> logs = const [];
  Completer<void>? _tripEnded;

  /// Where the background service may send a shift phone's health and the
  /// signed-in driver's token for it (server#35); null: nowhere.
  Future<EventAccess?> Function({required bool refresh})? eventAccess;
  bool _busy = false;

  /// The drive that records a route's line now (vehicle-app#228): positions
  /// come more often. Kept on the phone, so that it is the same right after
  /// an app restart on the way; the settings are not touched.
  String? get recording => _recording?.tripId;
  KeptRecording? _recording;

  sdk.Config _sdkConfig(TrackingConfig c) => toTraccarConfig(c, recording: _recording != null);

  bool get busy => _busy;
  bool get configValid => config?.isValid(allowHttp: allowHttp) ?? false;

  Future<void> init() async {
    if (_hasCompanion) await _initCompanion();
    config = await store.load();
    _recording = await store.recording();
    final kept = _recording;
    if (kept?.forgotten(DateTime.now()) ?? false) _recording = null;
    if (configValid) {
      try {
        // Installs the SDK's tracker with our settings unless it is already
        // running in this process (for example started after a reboot).
        await _sdk.init(_sdkConfig(config!));
        // That one may have the other pace (the app was closed in between).
        if (kept != null) await _sdk.setConfig(_sdkConfig(config!));
        if (kept != null && _recording == null) await store.setRecording(null);
      } on PlatformException catch (e) {
        startError = appL10n().errSetupFailed(e.message ?? e.code);
      }
    }
    // It waited for the location when the app was closed.
    if (!_hasCompanion && await store.isTrackingEnabled() && !await _locationUsable()) _waitsForLocation = true;
    await _refreshRunning();
    if (companionRunning) {
      FlutterForegroundTask.sendDataToTask(statusRequestMessage);
    }
    await refreshLogs();
  }

  Future<void> _initCompanion() async {
    FlutterForegroundTask.init(
      androidNotificationOptions: AndroidNotificationOptions(
        // The SDK's channel: it exists already (the SDK creates it when the
        // process starts, named "Location tracking"), so these name and
        // importance values only apply if not. In practice the system
        // settings show the SDK's English channel name.
        channelId: sharedNotificationChannelId,
        channelName: appL10n().notificationChannelName,
        channelImportance: NotificationChannelImportance.LOW,
        priority: NotificationPriority.LOW,
        onlyAlertOnce: true,
      ),
      iosNotificationOptions: const IOSNotificationOptions(),
      foregroundTaskOptions: ForegroundTaskOptions(
        // Retry sending queued events every 15 seconds (the uploader's
        // backoff decides whether it actually sends).
        eventAction: ForegroundTaskEventAction.repeat(15000),
        autoRunOnBoot: true,
        autoRunOnMyPackageReplaced: true,
        // No wake lock of our own: the SDK holds one while the bus moves
        // (TrackingConfig → wakeLock), and the phone may sleep while parked.
        allowWakeLock: false,
        allowWifiLock: false,
      ),
    );
    FlutterForegroundTask.addTaskDataCallback(_onTaskData);
    if (await FlutterForegroundTask.isRunningService &&
        await store.serviceVersion() != serviceVersion) {
      // Restarted after the update with the old version's task (version 1
      // sent positions itself); resumeIfEnabled starts the current one.
      await FlutterForegroundTask.stopService();
    }
    if (await store.serviceVersion() == null) await _removeVersion1Leftovers();
  }

  /// Tells the background service that the app is in front and checks the
  /// shift itself, so it skips its own check for a while
  /// ([appWatchesShiftMessage], vehicle-app#135).
  void appWatchesShift() {
    _shiftWatch?.appWatches();
    if (companionRunning) FlutterForegroundTask.sendDataToTask(appWatchesShiftMessage);
  }

  /// Version 1 kept unsent positions in its own queue file and used its own
  /// notification channel. Positions now go through the SDK, so the file is
  /// never sent; delete it rather than keep location history on the phone.
  Future<void> _removeVersion1Leftovers() async {
    try {
      final dir = await getApplicationSupportDirectory();
      final file = File('${dir.path}/tracking/position_queue.jsonl');
      if (await file.exists()) await file.delete();
      await DeviceChannel().deleteNotificationChannel('buspilot_tracking');
    } on Exception {
      // Best effort; tried again on the next start until a service runs.
    }
  }

  Future<void> _refreshRunning() async {
    _sdkOn = await _sdkTracks();
    var usable = true;
    if (!_hasCompanion && active && !(usable = await _locationUsable())) {
      if (_sdkOn) {
        try {
          await _sdk.stop();
        } on PlatformException {
          // Tried again with the next look.
        }
        _sdkOn = await _sdkTracks();
      }
      // Not if a stop was faster.
      _waitsForLocation = await store.isTrackingEnabled();
    }
    running = _sdkOn && usable && !_waitsForLocation;
    companionRunning = _hasCompanion && await FlutterForegroundTask.isRunningService;
    _watchShift();
    notifyListeners();
  }

  Future<bool> _sdkTracks() async {
    try {
      return await _sdk.isTracking();
    } on PlatformException {
      return false;
    }
  }

  Future<bool> _locationUsable() async {
    try {
      return (await _iphoneLocation()).usable;
    } on Exception {
      return true; // unknown: as the SDK says
    }
  }

  /// On an iPhone: looks every 15 s whether a check of the shift is due, as
  /// the background service does on Android.
  void _watchShift() {
    final watch = _shiftWatch;
    if (watch == null || _disposed || active == (_shiftTimer != null)) return;
    _shiftTimer?.cancel();
    _roughLooks = 0;
    _shiftTimer = active
        ? Timer.periodic(const Duration(seconds: 15), (_) async {
            if (_busy) return;
            // As the background service does: nobody looked after the drive
            // that records a line for hours.
            if (_recording?.forgotten(DateTime.now()) ?? false) await setRecording(null);
            if (await watch.tick() == ShiftWatchResult.ended) {
              if (!_disposed) await stop();
            } else {
              await _watchLocation();
              await _watchAccuracy();
            }
          })
        : null;
  }

  /// On an iPhone: the location was taken away or given back during a shift.
  /// Started anew only with the app in front, where iOS allows it.
  Future<void> _watchLocation() async {
    final usable = await _locationUsable();
    if (_disposed || _busy) return;
    if (!usable) {
      if (!_sdkOn) return;
      // Looks twice: behind another app, a stop lasts until the driver opens
      // Crew again, so one wrong answer must not cause it.
      await Future<void>.delayed(const Duration(seconds: 3));
      if (_disposed || await _locationUsable()) return;
      await _guard(_refreshRunning);
    } else if (_waitsForLocation && WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
      await resumeIfEnabled();
    }
  }

  /// A tunnel or a tall building is no reason to say anything: only when four
  /// looks, 15 s apart, found a new but rough position. One good one ends it;
  /// without a new one, all stays as it was.
  Future<void> _watchAccuracy() async {
    final bool? rough;
    try {
      rough = (await _iphoneLocation()).rough;
    } on Exception {
      return;
    }
    if (_disposed) return;
    final before = roughLocation;
    if (!running || rough == false) {
      _roughLooks = 0;
    } else if (rough == true) {
      _roughLooks++;
    }
    if (roughLocation != before) notifyListeners();
  }

  bool _disposed = false;

  /// Starts tracking again if the user had it switched on but a part is not
  /// running (for example after the app was force-stopped).
  Future<void> resumeIfEnabled() async {
    await _refreshRunning();
    final staleService =
        companionRunning && await store.serviceVersion() != serviceVersion;
    if ((!running || (_hasCompanion && !companionRunning) || staleService) &&
        configValid &&
        await store.isTrackingEnabled()) {
      await start();
    }
  }

  void _onTaskData(Object data) {
    if (data is Map && data['type'] == tripEndedMessage) {
      _tripEnded?.complete();
      _tripEnded = null;
      return;
    }
    if (data is Map && data['type'] == EventAccessRequests.requestType) {
      unawaited(_answerEventAccess(data));
      return;
    }
    final s = CompanionStatus.fromMessage(data);
    if (s == null) return;
    companion = s;
    notifyListeners();
  }

  Future<void> _answerEventAccess(Object request) async {
    final answer = await EventAccessRequests.answer(request, eventAccess);
    if (answer != null) FlutterForegroundTask.sendDataToTask(answer);
  }

  /// Reads the SDK's diagnostic log (newest last).
  Future<void> refreshLogs() async {
    try {
      final all = await _sdk.getLogs();
      logs = all.length > 200 ? all.sublist(all.length - 200) : all;
    } on PlatformException {
      logs = const [];
    }
    notifyListeners();
  }

  Future<void> clearLogs() async {
    try {
      await _sdk.clearLogs();
    } on PlatformException {
      // Nothing to clear.
    }
    await refreshLogs();
  }

  Future<void> start() => _guard(_start);

  Future<void> _start() async {
    startError = null;
    final config = this.config;
    if (config == null || !configValid) {
      startError = appL10n().errCompleteSettings;
      return;
    }
    try {
      final c = _sdkConfig(config);
      await _sdk.init(c); // no-op if a tracker exists
      // Apply the config even if a tracker exists: it may carry the config
      // an older app version saved (fixed values like wakeLock can change).
      await _sdk.setConfig(c);
      if (!_hasCompanion && !await _locationUsable()) {
        await store.setTrackingEnabled(true);
        _waitsForLocation = true;
        await _refreshRunning();
        return;
      }
      _waitsForLocation = false;
      // Asks for missing permissions itself; the permission screen grants
      // them all beforehand, so normally nothing is shown here.
      await _sdk.start();
    } on PlatformException catch (e) {
      startError = appL10n().errStartFailed(e.message ?? e.code);
      await _refreshRunning();
      return;
    }
    await store.setTrackingEnabled(true);
    if (_hasCompanion) await _startCompanion();
    await _refreshRunning();
  }

  Future<void> _startCompanion() async {
    if (await FlutterForegroundTask.isRunningService) {
      if (await store.serviceVersion() == serviceVersion) return;
      // An older version's task, restarted by the app update after init()
      // checked (MY_PACKAGE_REPLACED races with the app start).
      await FlutterForegroundTask.stopService();
    }
    final result = await FlutterForegroundTask.startService(
      serviceId: sharedNotificationId,
      serviceTypes: const [ForegroundServiceTypes.location],
      notificationTitle: 'Buspilot',
      notificationText: trackingNotificationText,
      // The brand mark in one colour (brand Icons board, monochrome layer).
      // The same drawable overrides the Traccar SDK's icon of the shared
      // notification (res/drawable*/ic_tracker_notification.png). The name
      // must match the meta-data in AndroidManifest.xml.
      notificationIcon: const NotificationIcon(metaDataName: 'org.buspilot.vehicle.NOTIFICATION_ICON'),
      callback: companionTaskCallback,
    );
    if (result is ServiceRequestSuccess) {
      await store.setServiceVersion(serviceVersion);
    } else if (result is ServiceRequestFailure) {
      startError = appL10n().errCompanionFailed('${result.error}');
    }
  }

  Future<void> stop() => _guard(() async {
    if (_hasCompanion && await FlutterForegroundTask.isRunningService) {
      // Let the service record the tags still on board and send what it can.
      final ended = _tripEnded = Completer<void>();
      FlutterForegroundTask.sendDataToTask(endTripMessage);
      try {
        await ended.future.timeout(const Duration(seconds: 8));
      } on TimeoutException {
        // Stop anyway; queued events are sent on the next start.
      }
      _tripEnded = null;
      await FlutterForegroundTask.stopService();
    }
    try {
      await _sdk.stop();
      // Only now: if the SDK did not stop, it would come back after a
      // reboot, and the app must still know that tracking is on.
      await store.setTrackingEnabled(false);
      _waitsForLocation = false;
      // The shift is over, or another phone sends: back to the usual pace.
      // The next start hands the SDK its configuration.
      if (_recording != null) await _setRecording(null);
    } on PlatformException catch (e) {
      startError = appL10n().errStopFailed(e.message ?? e.code);
    }
    companion = const CompanionStatus();
    await _refreshRunning();
  });

  /// Saves new settings and applies them: the SDK gets the new
  /// configuration (it restarts its tracker internally) and our background
  /// service is restarted, unless only the position address changed (that
  /// one is the SDK's alone).
  Future<void> saveConfig(TrackingConfig newConfig) async {
    final onlyAddress = config?.copyWith(serverUrl: newConfig.serverUrl) == newConfig;
    await store.save(newConfig);
    config = newConfig;
    notifyListeners();
    // Wait for a start/stop in progress, then apply as one guarded step so
    // the new settings always take effect.
    while (_busy) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    await _guard(() async {
      startError = null;
      if (configValid) {
        try {
          final c = _sdkConfig(newConfig);
          await _sdk.init(c); // no-op if a tracker exists
          await _sdk.setConfig(c);
        } on PlatformException catch (e) {
          startError = appL10n().errApplyFailed(e.message ?? e.code);
        }
      }
      if (_hasCompanion && !onlyAddress && await FlutterForegroundTask.isRunningService) {
        await FlutterForegroundTask.stopService();
        if (configValid) await _startCompanion();
      }
      await _refreshRunning();
    });
  }

  Future<void> _setRecording(KeptRecording? r) async {
    _recording = r;
    await store.setRecording(r);
  }

  /// Hands the SDK its configuration again. It restarts its tracker; the
  /// positions it keeps, and whether it tracks, stay.
  Future<void> _applyConfig() async {
    final c = config;
    if (c == null || !configValid) return;
    await _sdk.init(_sdkConfig(c)); // no-op if a tracker exists
    await _sdk.setConfig(_sdkConfig(c));
  }

  /// Positions come more often from now on, for the drive [tripId]; null: at
  /// the usual pace. Called again for the same drive, it only notes that the
  /// app still looks after it.
  Future<void> setRecording(String? tripId, {DateTime? now}) async {
    final at = now ?? DateTime.now();
    final known = _recording;
    if (known?.tripId == tripId) {
      if (known == null || at.difference(known.seenAt).abs() < KeptRecording.seenEvery) return;
      // The background service gave up on it meanwhile: again from the start.
      final stored = await store.recording();
      // A stop was faster.
      if (!identical(_recording, known)) return;
      if (stored != null) return _setRecording(KeptRecording(known.tripId, at));
    }
    while (_busy) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    // Another call, or a stop, was faster.
    if (!identical(_recording, known)) return;
    await _guard(() async {
      try {
        // Kept first and forgotten last: an app killed in between sets the
        // pace again at its next start.
        _recording = tripId == null ? null : KeptRecording(tripId, at);
        if (tripId != null) await store.setRecording(_recording);
        await _applyConfig();
        if (tripId == null) await store.setRecording(null);
      } on PlatformException catch (e) {
        // As before; the next call tries again.
        await _setRecording(known);
        startError = appL10n().errApplyFailed(e.message ?? e.code);
      }
      await _refreshRunning();
    });
  }

  Future<void> _guard(Future<void> Function() action) async {
    if (_busy) return;
    _busy = true;
    notifyListeners();
    try {
      await action();
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _shiftTimer?.cancel();
    _shiftWatch?.close();
    FlutterForegroundTask.removeTaskDataCallback(_onTaskData);
    super.dispose();
  }
}
