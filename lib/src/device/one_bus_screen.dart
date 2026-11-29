import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../ui/widgets.dart';
import 'device_channel.dart';

/// "This phone for one bus": shows only Buspilot Crew on a phone that stays
/// in the bus (Android lock task mode, called kiosk mode in the code). An
/// office setup step, so it lives in the settings of a bus phone, not on the
/// status screen; it says what happens before it starts, and ending it needs
/// a press and hold and a confirmation.
class OneBusScreen extends StatefulWidget {
  const OneBusScreen({super.key, this.channel});

  /// Injected in tests.
  final DeviceChannel? channel;

  @override
  State<OneBusScreen> createState() => _OneBusScreenState();
}

class _OneBusScreenState extends State<OneBusScreen> with WidgetsBindingObserver {
  late final DeviceChannel _channel = widget.channel ?? DeviceChannel();
  DeviceState? _state;
  bool _busy = false;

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
    // Android's own pinning dialog pauses the app.
    if (state == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _refresh() async {
    try {
      final s = await _channel.readDeviceState();
      if (mounted) setState(() => _state = s);
    } on MissingPluginException {
      if (mounted) setState(() => _state = const DeviceState());
    } on PlatformException {
      if (mounted) setState(() => _state = const DeviceState());
    }
  }

  Future<bool> _confirm(String title, String body, String yes) async =>
      await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(title),
          content: Text(body),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: Text(c.l10n.cancelButton)),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(yes)),
          ],
        ),
      ) ==
      true;

  Future<void> _start() async {
    final l = context.l10n;
    if (!await _confirm(l.oneBusStartTitle, l.oneBusStartBody, l.oneBusStart)) return;
    await _run(_channel.enterKiosk);
  }

  Future<void> _end() async {
    final l = context.l10n;
    if (!await _confirm(l.leaveKioskTitle, l.leaveKioskBody, l.leaveKioskButton)) return;
    await _run(_channel.exitKiosk);
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
    } on PlatformException catch (e) {
      if (mounted) _say(context.l10n.kioskProblem(e.message ?? e.code));
    } on MissingPluginException {
      if (mounted) _say(context.l10n.kioskAndroidOnly);
    } finally {
      await _refresh();
      if (mounted) setState(() => _busy = false);
    }
  }

  void _say(String text) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final s = _state;
    final on = s != null && s.lockTaskState != LockTaskState.none;
    final text = Theme.of(context).textTheme;
    Widget point(IconData icon, String t) => Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [TintIcon(icon, size: 36), const SizedBox(width: 12), Expanded(child: Text(t, style: text.bodyLarge))],
      ),
    );
    return Scaffold(
      appBar: AppBar(title: Text(l.oneBusTitle)),
      body: s == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: pagePadding,
              children: [
                Padding(padding: const EdgeInsets.fromLTRB(20, 8, 20, 8), child: Text(l.oneBusIntro, style: text.bodyLarge)),
                // Full lock and start on boot need the office's device-owner
                // setup; otherwise Android only pins the app, and says so.
                if (s.deviceOwner) ...[
                  point(Icons.phone_android, l.oneBusWhatApps),
                  point(Icons.power_settings_new, l.oneBusWhatBootOwner),
                ] else
                  point(Icons.push_pin_outlined, l.oneBusWhatBootPinned),
                point(Icons.touch_app, l.oneBusWhatLeave),
                Notice(
                  key: const Key('one-bus-state'),
                  tone: on ? NoticeTone.ok : NoticeTone.info,
                  icon: on ? Icons.lock_outline : Icons.lock_open,
                  text: on ? l.oneBusActive : l.oneBusInactive,
                  margin: const EdgeInsets.fromLTRB(16, 12, 16, 6),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                  child: on
                      // Press and hold only, so a stray tap does not end it.
                      ? OutlinedButton(
                          key: const Key('one-bus-end'),
                          onPressed: _busy ? null : () => _say(l.longPressToLeaveKiosk),
                          onLongPress: _busy ? null : _end,
                          child: Text(l.leaveKioskLongPressButton),
                        )
                      : FilledButton(
                          key: const Key('one-bus-start'),
                          onPressed: _busy ? null : _start,
                          child: Text(l.oneBusStart),
                        ),
                ),
              ],
            ),
    );
  }
}
