import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import 'battery_snapshot.dart';
import 'device_channel.dart';
import 'device_health_monitor.dart';
import 'device_warnings.dart';

/// Small status screen: battery values, warnings and dedicated-phone state.
class DeviceStatusScreen extends StatefulWidget {
  const DeviceStatusScreen({super.key, this.monitor});

  /// Injected in tests; otherwise the screen creates and owns one.
  final DeviceHealthMonitor? monitor;

  @override
  State<DeviceStatusScreen> createState() => _DeviceStatusScreenState();
}

class _DeviceStatusScreenState extends State<DeviceStatusScreen>
    with WidgetsBindingObserver {
  late final DeviceHealthMonitor _monitor;
  late final bool _ownsMonitor;

  @override
  void initState() {
    super.initState();
    _ownsMonitor = widget.monitor == null;
    _monitor = widget.monitor ?? DeviceHealthMonitor();
    if (_ownsMonitor) _monitor.start();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Lock task state changes while the app is paused (pinning dialog).
    if (state == AppLifecycleState.resumed) _monitor.refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (_ownsMonitor) _monitor.dispose();
    super.dispose();
  }

  Future<void> _enterKiosk() => _runKioskAction(_monitor.channel.enterKiosk);

  Future<void> _exitKiosk() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.l10n.leaveKioskTitle),
        content: Text(context.l10n.leaveKioskBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.l10n.cancelButton),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.l10n.leaveKioskButton),
          ),
        ],
      ),
    );
    if (confirmed == true) await _runKioskAction(_monitor.channel.exitKiosk);
  }

  Future<void> _runKioskAction(Future<void> Function() action) async {
    try {
      await action();
    } on PlatformException catch (e) {
      if (mounted) _showMessage(context.l10n.kioskProblem(e.message ?? e.code));
    } on MissingPluginException {
      if (mounted) _showMessage(context.l10n.kioskAndroidOnly);
    }
    await _monitor.refresh();
  }

  void _showMessage(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _openBatterySettings() async {
    final opened = await _monitor.channel.openBatteryOptimizationSettings();
    if (!opened && mounted) _showMessage(context.l10n.settingsNotOpened);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(context.l10n.deviceStatusTitle)),
      body: ListenableBuilder(
        listenable: _monitor,
        builder: (context, _) => RefreshIndicator(
          onRefresh: _monitor.refresh,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (_monitor.error != null)
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.info_outline),
                    title: Text(_monitor.error!),
                  ),
                ),
              _WarningsCard(warnings: _monitor.warnings),
              _BatteryCard(snapshot: _monitor.snapshot),
              _DedicatedPhoneCard(
                state: _monitor.deviceState,
                onEnterKiosk: _enterKiosk,
                onExitKiosk: _exitKiosk,
                onOpenBatterySettings: _openBatterySettings,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _WarningsCard extends StatelessWidget {
  const _WarningsCard({required this.warnings});

  final List<DeviceWarning> warnings;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (warnings.isEmpty) {
      return Card(
        child: ListTile(
          leading: const Icon(Icons.check_circle_outline),
          title: Text(context.l10n.noWarnings),
        ),
      );
    }
    return Card(
      color: scheme.errorContainer,
      child: Column(
        children: [
          for (final w in warnings)
            ListTile(
              leading: Icon(
                Icons.warning_amber,
                color: scheme.onErrorContainer,
              ),
              title: Text(
                w.message,
                style: TextStyle(color: scheme.onErrorContainer),
              ),
            ),
        ],
      ),
    );
  }
}

class _BatteryCard extends StatelessWidget {
  const _BatteryCard({required this.snapshot});

  final BatterySnapshot? snapshot;

  @override
  Widget build(BuildContext context) {
    final s = snapshot;
    final l = context.l10n;
    String orDash(Object? v, [String unit = '']) => v == null ? '–' : '$v$unit';
    return Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ListTile(title: Text(l.batteryTitle)),
          if (s == null)
            ListTile(title: Text(l.noReadingYet))
          else ...[
            _row(l.batteryLevel, orDash(s.level, ' %')),
            _row(l.batteryStatus, switch (s.status) {
              BatteryChargeStatus.charging => l.chargeStatusCharging,
              BatteryChargeStatus.discharging => l.chargeStatusDischarging,
              BatteryChargeStatus.full => l.chargeStatusFull,
              BatteryChargeStatus.notCharging => l.chargeStatusNotCharging,
              BatteryChargeStatus.unknown => l.unknownValue,
            }),
            _row(l.batteryPowerSource, switch (s.source) {
              PowerSource.none => l.powerSourceNone,
              PowerSource.ac => l.powerSourceAc,
              PowerSource.usb => l.powerSourceUsb,
              PowerSource.wireless => l.powerSourceWireless,
              PowerSource.dock => l.powerSourceDock,
              PowerSource.unknown => l.unknownValue,
            }),
            _row(
              l.batteryTemperature,
              orDash(s.temperatureC?.toStringAsFixed(1), ' °C'),
            ),
            _row(l.batteryHealth, batteryHealthText(l, s.health)),
            _row(l.batteryVoltage, orDash(s.voltageMv, ' mV')),
            _row(l.batteryChargeCycles, orDash(s.cycleCount)),
          ],
        ],
      ),
    );
  }
}

class _DedicatedPhoneCard extends StatelessWidget {
  const _DedicatedPhoneCard({
    required this.state,
    required this.onEnterKiosk,
    required this.onExitKiosk,
    required this.onOpenBatterySettings,
  });

  final DeviceState state;
  final VoidCallback onEnterKiosk;
  final VoidCallback onExitKiosk;
  final VoidCallback onOpenBatterySettings;

  @override
  Widget build(BuildContext context) {
    final inLockTask = state.lockTaskState != LockTaskState.none;
    final l = context.l10n;
    return Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ListTile(title: Text(l.dedicatedPhoneTitle)),
          _row(l.deviceOwnerLabel, state.deviceOwner ? l.yes : l.no),
          _row(l.kioskLabel, switch (state.lockTaskState) {
            LockTaskState.locked => l.kioskLocked,
            LockTaskState.pinned => l.kioskPinned,
            LockTaskState.none => l.kioskOff,
          }),
          _row(
            l.batteryOptimisationLabel,
            state.ignoringBatteryOptimizations
                ? l.batteryOptimisationDisabled
                : l.batteryOptimisationActive,
          ),
          Padding(
            padding: const EdgeInsets.all(8),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (!inLockTask)
                  FilledButton(
                    onPressed: onEnterKiosk,
                    child: Text(l.startKioskButton),
                  ),
                if (inLockTask)
                  // Long press only, so a stray tap does not leave kiosk mode.
                  OutlinedButton(
                    onPressed: () => ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(l.longPressToLeaveKiosk)),
                    ),
                    onLongPress: onExitKiosk,
                    child: Text(l.leaveKioskLongPressButton),
                  ),
                if (!state.ignoringBatteryOptimizations && !inLockTask)
                  OutlinedButton(
                    onPressed: onOpenBatterySettings,
                    child: Text(l.batteryOptimisationSettingsButton),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

Widget _row(String label, String value) =>
    ListTile(dense: true, title: Text(label), trailing: Text(value));
