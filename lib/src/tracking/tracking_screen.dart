import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../ble/ble_debug_screen.dart';
import '../config/settings_screen.dart';
import '../config/tracking_config.dart' show isEngineDeviceId, isEnginePositionsUrl;
import '../device/device_status_screen.dart';
import '../device/one_bus_screen.dart';
import '../device/sending_info.dart';
import '../device/device_warnings.dart';
import '../ble/tag_scan_service.dart';
import '../l10n/l10n.dart';
import 'permission_screen.dart';
import 'tracking_controller.dart';
import 'tracking_permissions.dart';
import 'companion_status.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';

/// Main screen: tracking on/off, the background service (tags, health,
/// events) and the Traccar Client SDK's log (the SDK reports no positions to
/// the app, so its log is the only window into it).
class TrackingScreen extends StatefulWidget {
  const TrackingScreen({
    super.key,
    required this.controller,
    this.permissions = const TrackingPermissions(),
    this.onSetUpAgain,
    this.onScanCode,
    this.vehicleName,
    this.operatorName,
  });

  final TrackingController controller;
  final TrackingPermissions permissions;

  /// Opens the setup screen (QR code from Office, for shifts).
  final VoidCallback? onSetUpAgain;

  /// Scans the bus's code from Office again (missing or old settings).
  final VoidCallback? onScanCode;

  /// The bus (and operator) from the bus's code, shown at the top.
  final String? vehicleName;
  final String? operatorName;

  @override
  State<TrackingScreen> createState() => _TrackingScreenState();
}

class _TrackingScreenState extends State<TrackingScreen>
    with WidgetsBindingObserver {
  PermissionState? _permissions;
  bool _permissionScreenOpen = false;
  Timer? _logTimer;

  TrackingController get _c => widget.controller;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _startup();
    _startLogTimer();
  }

  @override
  void dispose() {
    _logTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _checkPermissions();
      _c.refreshLogs();
      _startLogTimer();
    } else if (state == AppLifecycleState.paused) {
      _logTimer?.cancel();
      _logTimer = null;
    }
  }

  /// The SDK has no callbacks; poll its log while the screen is visible.
  void _startLogTimer() {
    _logTimer?.cancel();
    _logTimer = Timer.periodic(
      const Duration(seconds: 5),
      (_) => _c.refreshLogs(),
    );
  }

  Future<void> _startup() async {
    await _c.init();
    await _checkPermissions(openFlow: true);
    if (_permissions?.requiredGranted ?? false) await _c.resumeIfEnabled();
  }

  Future<void> _checkPermissions({bool openFlow = false}) async {
    final s = await widget.permissions.check();
    if (!mounted) return;
    setState(() => _permissions = s);
    if (openFlow && !s.requiredGranted) await _openPermissions();
  }

  Future<void> _openPermissions() async {
    if (_permissionScreenOpen) return;
    _permissionScreenOpen = true;
    await Navigator.of(context).push(
      MaterialPageRoute<bool>(
        builder: (_) => PermissionScreen(permissions: widget.permissions),
      ),
    );
    _permissionScreenOpen = false;
    await _checkPermissions();
  }

  Future<void> _openSettings() async {
    final config = _c.config;
    if (config == null) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SettingsScreen(
          initial: config,
          onSave: _c.saveConfig,
          allowHttp: TrackingController.allowHttp,
          scanHint: widget.onScanCode != null,
          // A phone that stays in one bus: showing only this app is set up here.
          onOneBus: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const OneBusScreen())),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Scaffold(
      appBar: AppBar(
        // Symbol and name, as in the rider app (brand App board).
        title: BrandTitle(l.appTitle),
        actions: [
          // Not in release builds: the debug screen shows MAC addresses.
          if (!kReleaseMode)
            IconButton(
              tooltip: l.bleDebugTitle,
              icon: const Icon(Icons.bluetooth_searching),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const BleDebugScreen()),
              ),
            ),
          IconButton(
            tooltip: l.deviceStatusTitle,
            icon: const Icon(Icons.battery_std),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => DeviceStatusScreen(sending: TrackingSendingSource(_c)),
              ),
            ),
          ),
          IconButton(
            tooltip: l.settingsTitle,
            icon: const Icon(Icons.settings),
            onPressed: _openSettings,
          ),
          if (widget.onSetUpAgain != null)
            IconButton(
              tooltip: l.setUpAgainMenu,
              icon: const Icon(Icons.qr_code_scanner),
              onPressed: widget.onSetUpAgain,
            ),
          // Licences of the app, its packages and the bundled font.
          IconButton(
            tooltip: l.licencesTooltip,
            icon: const Icon(Icons.info_outline),
            onPressed: () => showLicensePage(context: context, applicationName: l.appTitle),
          ),
        ],
      ),
      body: ListenableBuilder(
        listenable: _c,
        builder: (context, _) => ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (_permissions != null && !_permissions!.requiredGranted)
              Card(
                color: Theme.of(context).colorScheme.errorContainer,
                child: ListTile(
                  // Text, icon and button in onErrorContainer: the brand
                  // primary is under 4.5:1 on errorContainer.
                  textColor: Theme.of(context).colorScheme.onErrorContainer,
                  iconColor: Theme.of(context).colorScheme.onErrorContainer,
                  leading: const Icon(Icons.warning),
                  title: Text(l.permissionsMissingTitle),
                  subtitle: Text(l.permissionsMissingBody),
                  trailing: TextButton(
                    style: TextButton.styleFrom(foregroundColor: Theme.of(context).colorScheme.onErrorContainer),
                    onPressed: _openPermissions,
                    child: Text(l.fixButton),
                  ),
                ),
              ),
            // The bus of a phone set up with the bus's code; scanning again
            // is how a new code (after "replace code" in Office) gets here.
            if (widget.vehicleName != null)
              Card(
                key: const Key('fixed-vehicle'),
                child: ListTile(
                  leading: const Icon(Icons.directions_bus),
                  title: Text(l.fixedThisPhone(widget.vehicleName!)),
                  subtitle: widget.operatorName == null ? null : Text(widget.operatorName!),
                  trailing: widget.onScanCode == null
                      ? null
                      : TextButton(onPressed: widget.onScanCode, child: Text(l.fixedScanAgainShort)),
                ),
              ),
            if (_c.config != null && !_c.configValid)
              Card(
                key: const Key('settings-incomplete'),
                child: ListTile(
                  leading: Icon(widget.onScanCode != null ? Icons.qr_code_scanner : Icons.settings),
                  title: Text(widget.onScanCode != null ? l.fixedMissingTitle : l.settingsIncompleteTitle),
                  subtitle: Text(widget.onScanCode != null ? l.fixedMissingBody : l.settingsIncompleteBody),
                  trailing: TextButton(
                    onPressed: widget.onScanCode ?? _openSettings,
                    child: Text(widget.onScanCode != null ? l.fixedScanShort : l.openButton),
                  ),
                ),
              ),
            // Set up for the old Traccar server, or with an ID the engine
            // ignores: it still runs, but the office should update it.
            if (_c.config != null &&
                _c.configValid &&
                (!isEnginePositionsUrl(_c.config!.serverUrl) ||
                    !isEngineDeviceId(_c.config!.deviceId)))
              Card(
                child: ListTile(
                  leading: const Icon(Icons.info_outline),
                  title: Text(l.settingsUpdateTitle),
                  subtitle: Text(widget.onScanCode != null ? l.fixedUpdateBody : l.settingsUpdateBody),
                  trailing: TextButton(
                    onPressed: widget.onScanCode ?? _openSettings,
                    child: Text(widget.onScanCode != null ? l.fixedScanShort : l.openButton),
                  ),
                ),
              ),
            _StateCard(controller: _c, canStart: _canStart),
            _CompanionCard(
              status: _c.companion,
              running: _c.companionRunning,
              deviceId: _c.config?.deviceId,
            ),
            _SdkLogCard(controller: _c),
          ],
        ),
      ),
    );
  }

  bool get _canStart =>
      _c.configValid && (_permissions?.requiredGranted ?? false);
}

class _StateCard extends StatelessWidget {
  const _StateCard({required this.controller, required this.canStart});

  final TrackingController controller;
  final bool canStart;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final theme = Theme.of(context);
    final l = context.l10n;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  c.running ? Icons.gps_fixed : Icons.gps_off,
                  color: c.running ? context.brand.onTime : theme.disabledColor,
                  size: 32,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    c.running ? l.trackingOn : l.trackingOff,
                    style: theme.textTheme.titleLarge,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(c.running ? l.trackingOnBody : l.trackingOffBody),
            if (c.startError != null) ...[
              const SizedBox(height: 8),
              Text(
                c.startError!,
                style: TextStyle(color: theme.colorScheme.error),
              ),
            ],
            const SizedBox(height: 16),
            c.running
                ? OutlinedButton(
                    onPressed: c.busy ? null : c.stop,
                    child: Text(l.stopTracking),
                  )
                : FilledButton(
                    onPressed: c.busy || !canStart ? null : c.start,
                    child: Text(l.startTracking),
                  ),
          ],
        ),
      ),
    );
  }
}

class _CompanionCard extends StatelessWidget {
  const _CompanionCard({
    required this.status,
    required this.running,
    required this.deviceId,
  });

  final CompanionStatus status;
  final bool running;
  final String? deviceId;

  @override
  Widget build(BuildContext context) {
    final s = status;
    final theme = Theme.of(context);
    final l = context.l10n;
    final eventText = StringBuffer(
      l.eventsCounts(s.eventQueueLength, s.eventsSent),
    );
    if (s.lastEventsSentAt != null) {
      eventText.write(' · ${l.eventsLastSent(_time(s.lastEventsSentAt))}');
    }
    if (s.eventsDropped > 0) {
      eventText.write(' · ${l.eventsDropped(s.eventsDropped)}');
    }
    if (!s.engineConfigured) {
      eventText.write('\n${l.eventsNoEngine}');
    }
    if (s.eventError != null) {
      eventText.write('\n${s.eventError}');
      if (s.nextEventAttempt != null) {
        eventText.write(' · ${l.eventsRetry(_time(s.nextEventAttempt))}');
      }
    }
    return Card(
      child: Column(
        children: [
          ListTile(
            leading: Icon(
              running ? Icons.sync : Icons.sync_disabled,
              color: running ? context.brand.onTime : theme.disabledColor,
            ),
            title: Text(l.companionTitle),
            subtitle: Text(
              running ? l.companionRunning : l.companionNotRunning,
            ),
          ),
          ListTile(
            leading: const Icon(Icons.outbox),
            title: Text(l.eventsTitle),
            subtitle: Text(eventText.toString()),
          ),
          ListTile(
            leading: const Icon(Icons.bluetooth),
            title: Text(l.tagsTitle),
            subtitle: Text(
              !s.tagsConfigured
                  ? l.tagsNotConfigured
                  : '${l.tagsOnBoard(s.tagsPresent)} · '
                        '${s.tagScan == null ? '–' : tagScanText(l, s.tagScan!)}',
            ),
          ),
          ListTile(
            leading: const Icon(Icons.battery_std),
            title: Text(l.batteryTitle),
            subtitle: Text(
              '${s.batteryLevel != null ? '${s.batteryLevel} %' : '–'}'
              '${s.warnings.isEmpty ? '' : ' · ${[for (final w in s.warnings) warningCodeText(l, w)].join(', ')}'}',
            ),
          ),
          if (s.error != null)
            ListTile(
              leading: Icon(Icons.error, color: theme.colorScheme.error),
              title: Text(l.needsAttention),
              subtitle: Text(s.error!),
            ),
          ListTile(
            leading: const Icon(Icons.badge),
            title: Text(l.deviceIdLabel),
            subtitle: Text(deviceId ?? '–'),
          ),
        ],
      ),
    );
  }
}

/// The Traccar Client SDK's diagnostic log, newest first.
class _SdkLogCard extends StatelessWidget {
  const _SdkLogCard({required this.controller});

  final TrackingController controller;

  @override
  Widget build(BuildContext context) {
    final logs = controller.logs;
    final theme = Theme.of(context);
    final l = context.l10n;
    final upload = lastUploadLine(logs.map((e) => e.message).toList());
    final uploadEntry = upload == null
        ? null
        : logs.lastWhere((e) => e.message == upload);
    return Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListTile(
            leading: const Icon(Icons.cloud_upload),
            title: Text(l.lastUploadTitle),
            subtitle: Text(
              uploadEntry == null
                  ? l.lastUploadNone
                  : '${_time(DateTime.fromMillisecondsSinceEpoch(uploadEntry.time))} · '
                        '${uploadEntry.message}',
            ),
          ),
          ExpansionTile(
            leading: const Icon(Icons.article),
            title: Text(l.sdkLogTitle),
            subtitle: Text(l.sdkLogEntries(logs.length)),
            expandedAlignment: Alignment.centerLeft,
            expandedCrossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final e in logs.reversed.take(50))
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 2,
                  ),
                  child: Text(
                    '${_time(DateTime.fromMillisecondsSinceEpoch(e.time))}  '
                    '${e.message}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontFamily: 'monospace',
                    ),
                  ),
                ),
              OverflowBar(
                alignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: controller.refreshLogs,
                    child: Text(l.refreshButton),
                  ),
                  TextButton(
                    onPressed: controller.clearLogs,
                    child: Text(l.clearButton),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The newest SDK log line about a position upload ("Upload response 200",
/// "Upload error: ..."), or null.
@visibleForTesting
String? lastUploadLine(List<String> messages) {
  for (final m in messages.reversed) {
    if (m.startsWith('Upload response') || m.startsWith('Upload error')) {
      return m;
    }
  }
  return null;
}

/// The scanner state the background service sends ([TagScanState.toString]:
/// the status name, maybe followed by ": " and an English detail) in the UI
/// language. Only an error keeps its detail, as it is: the other details
/// just restate the status.
@visibleForTesting
String tagScanText(AppLocalizations l, String state) {
  final i = state.indexOf(': ');
  final name = i < 0 ? state : state.substring(0, i);
  final detail = i < 0 ? null : state.substring(i + 2);
  final status = TagScanStatus.values.where((v) => v.name == name);
  if (status.isEmpty) return state;
  final text = switch (status.first) {
    TagScanStatus.stopped => l.tagScanStopped,
    TagScanStatus.scanning => l.tagScanScanning,
    TagScanStatus.waitingForBluetooth => l.tagScanWaitingForBluetooth,
    TagScanStatus.locationOff => l.tagScanLocationOff,
    TagScanStatus.noPermission => l.tagScanNoPermission,
    TagScanStatus.notConfigured => l.tagScanNotConfigured,
    TagScanStatus.busy => l.tagScanBusy,
    TagScanStatus.error => l.tagScanError,
  };
  return detail == null || status.first != TagScanStatus.error
      ? text
      : '$text ($detail)';
}

/// Short text for a device warning code (`DeviceWarning.code`), as sent by
/// the background service.
String warningCodeText(AppLocalizations l, String code) {
  final type = DeviceWarningType.values.where((t) => t.name == code);
  if (type.isEmpty) return code;
  return switch (type.first) {
    DeviceWarningType.batteryHot => l.warningShortBatteryHot,
    DeviceWarningType.fullChargeTooLong => l.warningShortFullCharge,
    DeviceWarningType.batteryHealthNotGood => l.warningShortBatteryHealth,
  };
}

String _time(DateTime? t) {
  if (t == null) return '–';
  final l = t.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  final now = DateTime.now();
  final sameDay =
      l.year == now.year && l.month == now.month && l.day == now.day;
  final date = sameDay ? '' : '${l.year}-${two(l.month)}-${two(l.day)} ';
  return '$date${two(l.hour)}:${two(l.minute)}:${two(l.second)}';
}
