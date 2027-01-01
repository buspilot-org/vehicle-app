import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';

import '../device/iphone.dart';
import '../l10n/l10n.dart';
import 'tracking_permissions.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';

/// Walks through the Android permissions tracking needs, one step at a time.
/// Shown on first start and whenever a required permission is missing.
class PermissionScreen extends StatefulWidget {
  const PermissionScreen({
    super.key,
    this.permissions = const TrackingPermissions(),
  });

  final TrackingPermissions permissions;

  @override
  State<PermissionScreen> createState() => _PermissionScreenState();
}

class _PermissionScreenState extends State<PermissionScreen>
    with WidgetsBindingObserver {
  PermissionState? _state;

  /// Set once "all the time" was requested. If Android then still reports it
  /// as missing, it does not show the request again (the user declined it
  /// before), whatever permission_handler reports, so the step offers the
  /// app settings instead.
  bool _alwaysRequested = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // The user may come back from Android's settings pages.
    if (state == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _refresh() async {
    final s = await widget.permissions.check();
    if (mounted) setState(() => _state = s);
  }

  Future<void> _run(Future<void> Function() action) async {
    await action();
    await _refresh();
  }

  List<Widget> _iphoneSteps(PermissionState s, TrackingPermissions p, AppLocalizations l) => [
    _Step(
      number: 1,
      title: l.stepLocationOnTitle,
      text: l.iphoneStepLocationOnText,
      done: s.locationServiceOn,
      action: l.openSettingsButton,
      onPressed: () => _run(p.openLocationSettings),
    ),
    _Step(
      number: 2,
      title: l.stepLocationTitle,
      text: s.locationDeniedForever ? l.stepLocationDeniedText : l.iphoneStepLocationText,
      done: s.locationWhileInUse,
      action: s.locationDeniedForever ? l.openSettingsButton : l.allowButton,
      onPressed: () => _run(p.requestLocation),
    ),
    _Step(
      number: 3,
      title: l.iphoneStepAlwaysTitle,
      text: l.iphoneStepAlwaysText,
      done: s.locationAlwaysGranted,
      enabled: s.locationWhileInUse,
      // iOS asks for "always" once; then only the settings can change it.
      action: _alwaysRequested || s.locationAlways.isPermanentlyDenied ? l.openSettingsButton : l.allowButton,
      onPressed: _alwaysRequested || s.locationAlways.isPermanentlyDenied
          ? () => _run(p.openSettings)
          : () => _run(() async {
              await p.requestLocationAlways();
              _alwaysRequested = true;
            }),
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final s = _state;
    final p = widget.permissions;
    final l = context.l10n;
    String action(PermissionStatus status) =>
        status.isPermanentlyDenied ? l.openSettingsButton : l.allowButton;
    return Scaffold(
      appBar: AppBar(title: Text(l.permissionsTitle)),
      body: s == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: pagePadding,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                  child: Text(l.permissionsIntro, style: Theme.of(context).textTheme.bodyLarge),
                ),
                if (onIphone) ..._iphoneSteps(s, p, l) else ...[
                _Step(
                  number: 1,
                  title: l.stepNotificationsTitle,
                  text: l.stepNotificationsText,
                  done: s.notificationsGranted,
                  action: action(s.notifications),
                  onPressed: () => _run(p.requestNotifications),
                ),
                _Step(
                  number: 2,
                  title: l.stepLocationTitle,
                  text: s.locationDeniedForever
                      ? l.stepLocationDeniedText
                      : l.stepLocationText,
                  done: s.locationWhileInUse,
                  action: action(s.location),
                  onPressed: () => _run(p.requestLocation),
                ),
                _Step(
                  number: 3,
                  title: l.stepLocationAlwaysTitle,
                  text: _alwaysRequested
                      ? '${l.stepLocationAlwaysText} '
                            '${l.stepLocationAlwaysSettingsHint}'
                      : l.stepLocationAlwaysText,
                  done: s.locationAlwaysGranted,
                  enabled: s.locationWhileInUse,
                  action: _alwaysRequested
                      ? l.openSettingsButton
                      : action(s.locationAlways),
                  onPressed: _alwaysRequested
                      ? () => _run(p.openSettings)
                      : () => _run(() async {
                          await p.requestLocationAlways();
                          _alwaysRequested = true;
                        }),
                ),
                _Step(
                  number: 4,
                  title: l.stepActivityTitle,
                  text: l.stepActivityText,
                  done: s.activityGranted,
                  action: action(s.activityRecognition),
                  onPressed: () => _run(p.requestActivityRecognition),
                ),
                _Step(
                  number: 5,
                  title: l.stepLocationOnTitle,
                  text: l.stepLocationOnText,
                  done: s.locationServiceOn,
                  action: l.openSettingsButton,
                  onPressed: () => _run(p.openLocationSettings),
                ),
                _Step(
                  number: 6,
                  title: l.stepBatteryTitle,
                  text: l.stepBatteryText,
                  done: s.batteryOptimizationOff,
                  action: l.allowButton,
                  onPressed: () => _run(p.requestBatteryExemption),
                ),
                _Step(
                  number: 7,
                  title: l.stepNearbyTitle,
                  text: l.stepNearbyText,
                  done: s.bluetoothGranted,
                  action: action(s.bluetooth),
                  onPressed: () => _run(p.requestBluetooth),
                ),
                ],
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 24, 16, 0),
                  child: FilledButton(
                  onPressed: s.requiredGranted
                      ? () => Navigator.of(context).pop(true)
                      : null,
                  child: Text(s.requiredGranted ? l.doneButton : onIphone ? l.iphoneStepsNeeded : l.stepsNeeded),
                  ),
                ),
              ],
            ),
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({
    required this.number,
    required this.title,
    required this.text,
    required this.done,
    required this.action,
    required this.onPressed,
    this.enabled = true,
  });

  final int number;
  final String title;
  final String text;
  final bool done;
  final bool enabled;
  final String action;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bp = context.brand;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (done)
              Icon(Icons.check_circle, color: bp.onTime, size: 32, semanticLabel: '$number, ${context.l10n.doneButton}')
            else
              Container(
                width: 32,
                height: 32,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: bp.primaryTint, shape: BoxShape.circle),
                child: Text('$number', style: theme.textTheme.labelLarge?.copyWith(color: bp.onPrimaryTint)),
              ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(title, style: theme.textTheme.titleMedium),
                  Text(text, style: theme.textTheme.bodyMedium?.copyWith(color: bp.textMuted)),
                  // The action under the text, full width: easy to hit and
                  // the text keeps the whole line.
                  if (!done) ...[
                    const SizedBox(height: 12),
                    OutlinedButton(onPressed: enabled ? onPressed : null, child: Text(action)),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
