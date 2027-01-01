import 'dart:async';

import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../tracking/permission_screen.dart';
import '../tracking/tracking_permissions.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';
import 'battery_snapshot.dart';
import 'device_channel.dart';
import 'device_health_monitor.dart';
import 'device_warnings.dart';
import 'one_bus_screen.dart';
import 'sending_info.dart';

/// "Device status": tiles with a value each (location, connection, battery,
/// running with the screen off, location last sent, waiting to send), in
/// plain words. A tile with a problem is soft amber and opens one sentence
/// of why plus the button to the right setting. The app version and the
/// phone's code for the office are at the bottom.
class DeviceStatusScreen extends StatefulWidget {
  const DeviceStatusScreen({
    super.key,
    this.monitor,
    this.permissions = const TrackingPermissions(),
    this.sending,
    this.clock = DateTime.now,
  });

  /// Injected in tests; otherwise the screen creates and owns one.
  final DeviceHealthMonitor? monitor;
  final TrackingPermissions permissions;

  /// Sending the location; without it those tiles are left out.
  final SendingSource? sending;
  final DateTime Function() clock;

  @override
  State<DeviceStatusScreen> createState() => _DeviceStatusScreenState();
}

enum _Tone { ok, attention, neutral }

class _DeviceStatusScreenState extends State<DeviceStatusScreen> with WidgetsBindingObserver {
  late final DeviceHealthMonitor _monitor;
  late final bool _ownsMonitor;
  PermissionState? _permissions;
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    _ownsMonitor = widget.monitor == null;
    _monitor = widget.monitor ?? DeviceHealthMonitor();
    if (_ownsMonitor) _monitor.start();
    WidgetsBinding.instance.addObserver(this);
    _checkPermissions();
    widget.sending?.refresh();
    _startTicker();
  }

  /// While the screen is visible: "12 s ago" moves on, and the SDK's log
  /// and the connection are read again. Stopped in the background, like
  /// the main screen's log timer, so a forgotten screen costs no battery.
  void _startTicker() {
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(seconds: 5), (_) {
      widget.sending?.refresh();
      _monitor.refresh();
      if (mounted) setState(() {});
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      // Back from a system setting: read everything again.
      _refresh();
      _startTicker();
    } else if (state == AppLifecycleState.paused) {
      _ticker?.cancel();
      _ticker = null;
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    if (_ownsMonitor) _monitor.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    await Future.wait([_monitor.refresh(), _checkPermissions(), if (widget.sending != null) widget.sending!.refresh()]);
  }

  Future<void> _checkPermissions() async {
    try {
      final p = await widget.permissions.check();
      if (mounted) setState(() => _permissions = p);
    } on Exception {
      // No permission plugin (tests, non-Android): the tile says unknown.
    }
  }

  void _say(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  /// One sentence of why, and at most one button that fixes it.
  Future<void> _explain({required String text, String? action, Future<void> Function()? onAction, Widget? extra}) =>
      showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        isScrollControlled: true,
        builder: (c) => SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(text, style: Theme.of(c).textTheme.bodyLarge),
                ?extra,
                const SizedBox(height: 16),
                if (action != null) ...[
                  FilledButton(
                    onPressed: () async {
                      Navigator.pop(c);
                      await onAction?.call();
                      await _refresh();
                    },
                    child: Text(action),
                  ),
                  const SizedBox(height: 8),
                ],
                OutlinedButton(onPressed: () => Navigator.pop(c), child: Text(c.l10n.closeButton)),
              ],
            ),
          ),
        ),
      );

  Future<void> _openPermissionSteps() async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => PermissionScreen(permissions: widget.permissions)));
    await _refresh();
  }

  Future<void> _openLocationSettings() async {
    final opened = await _monitor.channel.openLocationSettings().catchError((_) => false);
    if (!opened && mounted) _say(context.l10n.settingsNotOpened);
  }

  Future<void> _allowBackground() async {
    try {
      await widget.permissions.requestBatteryExemption();
    } on Exception {
      if (mounted) _say(context.l10n.settingsNotOpened);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final sending = widget.sending;
    return Scaffold(
      appBar: AppBar(title: Text(l.deviceStatusTitle)),
      body: ListenableBuilder(
        listenable: Listenable.merge([_monitor, ?sending]),
        builder: (context, _) {
          final tiles = [
            _locationTile(l),
            _connectionTile(l),
            _batteryTile(l),
            _backgroundTile(l),
            if (sending != null) ...[_lastSentTile(l, sending.info), _waitingTile(l, sending.info)],
          ];
          final state = _monitor.deviceState;
          return RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(
              padding: pagePadding,
              children: [
                if (_monitor.error != null) Notice(text: _monitor.error!),
                for (final w in _monitor.warnings) Notice(tone: NoticeTone.attention, text: w.message),
                Padding(padding: const EdgeInsets.fromLTRB(16, 6, 16, 6), child: _TileGrid(tiles: tiles)),
                // Kiosk mode is set up in the settings of a bus phone; here
                // only a way back to it, so that nobody is stuck.
                if (state.lockTaskState != LockTaskState.none)
                  Notice(
                    icon: Icons.lock_outline,
                    text: l.oneBusActive,
                    action: l.oneBusChange,
                    onAction: () async {
                      await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => OneBusScreen(channel: _monitor.channel)));
                      await _refresh();
                    },
                  ),
                _Footer(version: state.appVersion, phoneCode: sending?.info.phoneCode, onCopied: () => _say(l.copiedMessage)),
              ],
            ),
          );
        },
      ),
    );
  }

  _TileData _locationTile(AppLocalizations l) {
    final p = _permissions;
    if (p == null) return _TileData(icon: Icons.location_on_outlined, label: l.tileLocation, value: '–');
    if (!p.locationServiceOn) {
      return _TileData(
        icon: Icons.location_off_outlined,
        label: l.tileLocation,
        value: l.valueOff,
        tone: _Tone.attention,
        onTap: () => _explain(text: p.alwaysNeeded ? l.fixLocationOffWhy : l.iphoneStepLocationOnText, action: l.openSettingsButton, onAction: _openLocationSettings),
      );
    }
    if (!p.locationEnough) {
      return _TileData(
        icon: Icons.location_off_outlined,
        label: l.tileLocation,
        value: l.valueNotAllowed,
        tone: _Tone.attention,
        onTap: () => _explain(text: p.alwaysNeeded ? l.fixLocationWhy : l.iphoneFixLocationWhy, action: l.allowButton, onAction: _openPermissionSteps),
      );
    }
    return _TileData(icon: Icons.location_on_outlined, label: l.tileLocation, value: l.valueAllowed, tone: _Tone.ok);
  }

  _TileData _connectionTile(AppLocalizations l) => switch (_monitor.deviceState.online) {
    null => _TileData(icon: Icons.signal_cellular_alt, label: l.tileConnection, value: '–'),
    true => _TileData(icon: Icons.signal_cellular_alt, label: l.tileConnection, value: l.valueOnline, tone: _Tone.ok),
    false => _TileData(
      icon: Icons.signal_cellular_connected_no_internet_0_bar,
      label: l.tileConnection,
      value: l.valueOffline,
      tone: _Tone.attention,
      onTap: () => _explain(text: l.fixOfflineWhy),
    ),
  };

  _TileData _batteryTile(AppLocalizations l) {
    final s = _monitor.snapshot;
    if (s == null) return _TileData(icon: Icons.battery_unknown_outlined, label: l.batteryTitle, value: '–');
    final warn = _monitor.warnings.isNotEmpty;
    return _TileData(
      icon: s.status == BatteryChargeStatus.charging ? Icons.battery_charging_full : Icons.battery_std,
      label: l.batteryTitle,
      value: s.level == null ? '–' : '${s.level} %',
      detail: switch (s.status) {
        BatteryChargeStatus.charging => l.valueCharging,
        BatteryChargeStatus.full => l.valueFull,
        _ => null,
      },
      tone: warn ? _Tone.attention : _Tone.ok,
      // Always open: the details are what the office asks for.
      onTap: () => _explain(
        text: warn ? _monitor.warnings.map((w) => w.message).join('\n\n') : l.batteryTitle,
        extra: _BatteryDetails(snapshot: s),
      ),
    );
  }

  _TileData _backgroundTile(AppLocalizations l) {
    final p = _permissions;
    // Unknown until the permissions are read: no amber flash on opening.
    if (p == null) return _TileData(icon: Icons.bedtime_outlined, label: l.tileBackground, value: '–');
    return p.batteryOptimizationOff
        ? _TileData(icon: Icons.bedtime_outlined, label: l.tileBackground, value: l.valueRuns, tone: _Tone.ok)
        : _TileData(
            icon: Icons.bedtime_outlined,
            label: l.tileBackground,
            value: l.valueRestricted,
            tone: _Tone.attention,
            onTap: () => _explain(text: l.fixBackgroundWhy, action: l.allowRunningButton, onAction: _allowBackground),
          );
  }

  _TileData _lastSentTile(AppLocalizations l, SendingInfo s) {
    final last = s.lastSent;
    final value = last == null ? '–' : _ago(l, widget.clock().difference(last), last);
    if (s.lastFailed) {
      return _TileData(
        icon: Icons.cloud_off_outlined,
        label: l.tileLastSent,
        value: value,
        detail: l.valueSendFailed,
        tone: _Tone.attention,
        onTap: () => _explain(text: l.fixSendFailedWhy),
      );
    }
    return _TileData(
      icon: Icons.cloud_done_outlined,
      label: l.tileLastSent,
      value: value,
      detail: s.sharing ? null : l.valueNotSharing,
      tone: s.sharing && last != null ? _Tone.ok : _Tone.neutral,
    );
  }

  _TileData _waitingTile(AppLocalizations l, SendingInfo s) => _TileData(
    icon: Icons.outbox_outlined,
    label: l.tileWaiting,
    value: s.waiting == null ? '–' : l.waitingCount(s.waiting!),
    tone: s.waiting == null ? _Tone.neutral : _Tone.ok,
  );

  static String _ago(AppLocalizations l, Duration d, DateTime at) {
    if (d.inSeconds < 60) return l.agoSeconds(d.inSeconds < 0 ? 0 : d.inSeconds);
    if (d.inMinutes < 60) return l.agoMinutes(d.inMinutes);
    if (d.inHours < 12) return l.agoHours(d.inHours);
    return l.atTime(DateFormat.MMMd(l.localeName).add_Hm().format(at.toLocal()));
  }
}

class _TileData {
  const _TileData({required this.icon, required this.label, required this.value, this.detail, this.tone = _Tone.neutral, this.onTap});

  final IconData icon;
  final String label;
  final String value;
  final String? detail;
  final _Tone tone;
  final VoidCallback? onTap;
}

/// Two tiles per row on a phone; one per row when the text is large or the
/// screen narrow, so that values are never cut.
class _TileGrid extends StatelessWidget {
  const _TileGrid({required this.tiles});

  final List<_TileData> tiles;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
      final columns = box.maxWidth < 330 || scale > 1.3 ? 1 : 2;
      const gap = 10.0;
      final rows = <Widget>[];
      for (var i = 0; i < tiles.length; i += columns) {
        final row = tiles.sublist(i, (i + columns).clamp(0, tiles.length));
        rows.add(
          Padding(
            padding: EdgeInsets.only(top: i == 0 ? 0 : gap),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var j = 0; j < columns; j++) ...[
                    if (j > 0) const SizedBox(width: gap),
                    Expanded(child: j < row.length ? _Tile(row[j]) : const SizedBox()),
                  ],
                ],
              ),
            ),
          ),
        );
      }
      return Column(children: rows);
    },
  );
}

class _Tile extends StatelessWidget {
  const _Tile(this.data);

  final _TileData data;

  @override
  Widget build(BuildContext context) {
    final bp = context.brand;
    final text = Theme.of(context).textTheme;
    final d = data;
    final (bg, border, iconBg, fg) = switch (d.tone) {
      _Tone.ok => (bp.surface, bp.border, bp.primaryTint, bp.onPrimaryTint),
      _Tone.attention => (bp.arrivingTint, bp.arriving, bp.surface, bp.arrivingText),
      _Tone.neutral => (bp.surface, bp.border, bp.unknownTint, bp.unknownText),
    };
    final hint = d.onTap == null
        ? null
        : d.tone == _Tone.attention
        ? context.l10n.tileNeedsHelp
        : context.l10n.tileDetails;
    return Semantics(
      button: d.onTap != null,
      child: Material(
        color: bg,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(cardRadius),
          side: BorderSide(color: border, width: d.tone == _Tone.attention ? 1.5 : 1),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: d.onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: tapTarget * 2),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(color: iconBg, shape: BoxShape.circle),
                        child: Icon(d.icon, size: 18, color: fg),
                      ),
                      const SizedBox(width: 8),
                      Expanded(child: Text(d.label, style: text.labelLarge?.copyWith(color: bp.textMuted))),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(d.value, style: text.titleLarge?.copyWith(color: d.tone == _Tone.attention ? bp.arrivingText : bp.text)),
                  if (d.detail != null) Text(d.detail!, style: text.bodyMedium?.copyWith(color: bp.textMuted)),
                  if (hint != null) ...[
                    const Spacer(),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Flexible(child: Text(hint, style: text.labelMedium?.copyWith(color: fg == bp.unknownText ? bp.primaryStrong : fg))),
                        Icon(Icons.chevron_right, size: 18, color: fg == bp.unknownText ? bp.primaryStrong : fg),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The battery's values for the office (in the battery tile's sheet).
class _BatteryDetails extends StatelessWidget {
  const _BatteryDetails({required this.snapshot});

  final BatterySnapshot snapshot;

  @override
  Widget build(BuildContext context) {
    final s = snapshot;
    final l = context.l10n;
    final text = Theme.of(context).textTheme;
    String orDash(Object? v, [String unit = '']) => v == null ? '–' : '$v$unit';
    final rows = [
      (l.batteryLevel, orDash(s.level, ' %')),
      (l.batteryStatus, switch (s.status) {
        BatteryChargeStatus.charging => l.chargeStatusCharging,
        BatteryChargeStatus.discharging => l.chargeStatusDischarging,
        BatteryChargeStatus.full => l.chargeStatusFull,
        BatteryChargeStatus.notCharging => l.chargeStatusNotCharging,
        BatteryChargeStatus.unknown => l.unknownValue,
      }),
      (l.batteryPowerSource, switch (s.source) {
        PowerSource.none => l.powerSourceNone,
        PowerSource.ac => l.powerSourceAc,
        PowerSource.usb => l.powerSourceUsb,
        PowerSource.wireless => l.powerSourceWireless,
        PowerSource.dock => l.powerSourceDock,
        PowerSource.unknown => l.unknownValue,
      }),
      (l.batteryTemperature, orDash(s.temperatureC?.toStringAsFixed(1), ' °C')),
      (l.batteryHealth, batteryHealthText(l, s.health)),
      (l.batteryVoltage, orDash(s.voltageMv, ' mV')),
      (l.batteryChargeCycles, orDash(s.cycleCount)),
    ];
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        children: [
          for (final (label, value) in rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  Expanded(child: Text(label, style: text.bodyLarge?.copyWith(color: context.brand.textMuted))),
                  Text(value, style: text.bodyLarge),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// App version and the phone's code for the office, small, copyable.
class _Footer extends StatelessWidget {
  const _Footer({required this.version, required this.phoneCode, required this.onCopied});

  final String? version;
  final String? phoneCode;
  final VoidCallback onCopied;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final small = Theme.of(context).textTheme.bodyMedium?.copyWith(color: context.brand.textMuted);
    // The phone's ID is also what lets it send positions: show and copy
    // only its end, which is enough for the office to tell phones apart.
    final full = phoneCode;
    final code = full == null || full.length <= 8 ? full : '…${full.substring(full.length - 8)}';
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 8, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (code != null && code.isNotEmpty)
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(l.phoneCodeLabel, style: small),
                      SelectableText(code, key: const Key('phone-code'), style: Theme.of(context).textTheme.bodyLarge),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: l.copyTooltip,
                  constraints: const BoxConstraints.tightFor(width: tapTarget, height: tapTarget),
                  icon: const Icon(Icons.copy),
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: code));
                    onCopied();
                  },
                ),
              ],
            ),
          if (version != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(l.appVersionLine(version!), style: small)),
        ],
      ),
    );
  }
}
