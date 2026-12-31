import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../tracking/tracking_permissions.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';
import 'record_drive_page.dart';
import 'recorded_drive.dart';
import 'test_drive.dart';
import 'test_drives.dart';

/// A drive's name, or when it was recorded.
String driveName(BuildContext context, RecordedDrive d) =>
    d.name ?? context.l10n.testDriveOf(DateFormat.MMMd(Localizations.localeOf(context).languageCode).add_Hm().format(d.recordedAt));

/// "3.2 km · 4 stops · 12 min".
String driveFacts(AppLocalizations l, {required double metres, required int stops, required Duration time}) =>
    [l.testDriveKm((metres / 1000).toStringAsFixed(1)), l.testDriveStops(stops), l.testDriveMinutes(time.inMinutes)].join(' · ');

/// Whether the phone may use its position now; asks for what is missing, and
/// says so when it stays missing. Also asks for notifications, which show that
/// the position is in use (vehicle-app#277): without them it works all the same.
Future<bool> mayUsePosition(BuildContext context, TrackingPermissions permissions) async {
  var s = await permissions.check();
  if (!s.locationWhileInUse) {
    await permissions.requestLocation();
    s = await permissions.check();
  }
  if (s.locationWhileInUse && !s.locationServiceOn) {
    await permissions.openLocationSettings();
    s = await permissions.check();
  }
  final ok = s.locationWhileInUse && s.locationServiceOn;
  if (ok && !s.notificationsGranted) {
    try {
      await permissions.offerNotifications();
    } on Exception catch (e) {
      debugPrint('Notifications not asked for (${e.runtimeType})');
    }
  }
  if (!ok && context.mounted) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(context.l10n.testDriveNeedsPosition)));
  }
  return ok;
}

/// "Test drives" in the menu (vehicle-app#259): record a drive anywhere, then
/// drive it again as a test, or let it play.
class TestDrivesPage extends StatefulWidget {
  const TestDrivesPage({super.key, required this.drives, required this.onTest, this.may, this.permissions = const TrackingPermissions(), this.keepScreenOn});

  final TestDrives drives;

  /// False during a shift: then nothing is recorded.
  final bool Function()? may;

  /// Shows the test drive; this page has closed by then.
  final void Function(TestDrive test) onTest;
  final TrackingPermissions permissions;
  final Future<void> Function(bool on)? keepScreenOn;

  @override
  State<TestDrivesPage> createState() => _TestDrivesPageState();
}

class _TestDrivesPageState extends State<TestDrivesPage> {
  bool _starting = false;

  @override
  void initState() {
    super.initState();
    widget.drives.load();
  }

  Future<void> _record() async {
    if (_starting) return;
    setState(() => _starting = true);
    try {
      if (widget.drives.recorder == null) {
        if (!await mayUsePosition(context, widget.permissions) || !mounted) return;
        final l = context.l10n;
        await widget.drives.record(title: l.testDriveRecording, text: l.testDriveNoticeText, may: widget.may);
        if (!mounted || widget.drives.recorder == null) return;
      }
      final d = await Navigator.of(context).push<RecordedDrive>(
        MaterialPageRoute(builder: (_) => RecordDrivePage(drives: widget.drives, keepScreenOn: widget.keepScreenOn)),
      );
      if (d != null && mounted && (widget.may?.call() ?? true)) _open(d);
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  void _open(RecordedDrive d) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => RecordedDrivePage(drives: widget.drives, id: d.id, permissions: widget.permissions, onTest: widget.onTest),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l.testDrivesTitle)),
      body: ListenableBuilder(
        listenable: widget.drives,
        builder: (context, _) {
          final drives = widget.drives.drives;
          return ListView(
            padding: pagePadding,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
                child: Text(l.testDrivesBody, style: theme.textTheme.bodyLarge),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                child: FilledButton(
                  key: const Key('test-drive-record'),
                  onPressed: _starting ? null : _record,
                  child: Text(widget.drives.recorder == null ? l.testDriveRecord : l.testDriveBackToRecording),
                ),
              ),
              if (drives != null && drives.isNotEmpty) ...[
                SectionTitle(l.testDrivesRecorded),
                Card(
                  child: Column(
                    children: [
                      for (final d in drives)
                        ListTile(
                          key: Key('test-drive-${d.id}'),
                          leading: const TintIcon(Icons.route),
                          title: Text(driveName(context, d)),
                          subtitle: Text(driveFacts(l, metres: d.metres, stops: d.stops.length, time: d.duration)),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => _open(d),
                        ),
                    ],
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

/// One recorded drive: test it, name it and its stops, delete it.
class RecordedDrivePage extends StatefulWidget {
  const RecordedDrivePage({super.key, required this.drives, required this.id, required this.onTest, this.permissions = const TrackingPermissions()});

  final TestDrives drives;
  final String id;
  final void Function(TestDrive test) onTest;
  final TrackingPermissions permissions;

  @override
  State<RecordedDrivePage> createState() => _RecordedDrivePageState();
}

class _RecordedDrivePageState extends State<RecordedDrivePage> {
  bool _busy = false;

  Future<void> _once(Future<void> Function() f) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await f();
    } on Object {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.l10n.testDriveNotSaved)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _show(TestDrive test) {
    Navigator.of(context).popUntil((r) => r.isFirst);
    widget.onTest(test);
  }

  Future<void> _drive(RecordedDrive d) => _once(() async {
    if (!await mayUsePosition(context, widget.permissions) || !mounted) return;
    final l = context.l10n;
    _show(widget.drives.drive(d, title: l.testDriveOn, text: l.testDriveNoticeText));
  });

  Future<void> _rename(String title, String? now, RecordedDrive Function(String name) change) => _once(() async {
    final name = await showDialog<String>(context: context, builder: (_) => _NameDialog(title: title, name: now));
    if (name != null) await widget.drives.update(change(name));
  });

  Future<void> _delete(RecordedDrive d) => _once(() async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(c.l10n.testDriveDeleteTitle),
        content: Text(c.l10n.testDriveDeleteBody),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(c.l10n.cancelButton)),
          FilledButton(key: const Key('test-drive-delete-yes'), onPressed: () => Navigator.pop(c, true), child: Text(c.l10n.testDriveDelete)),
        ],
      ),
    );
    if (yes != true) return;
    await widget.drives.delete(d);
    if (mounted) Navigator.of(context).pop();
  });

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(color: context.brand.textMuted);
    return ListenableBuilder(
      listenable: widget.drives,
      builder: (context, _) {
        final d = widget.drives.drives?.where((d) => d.id == widget.id).firstOrNull;
        if (d == null) return Scaffold(appBar: AppBar());
        // One recording or test at a time: both use the phone's position.
        final free = !_busy && widget.drives.recorder == null;
        String stopLabel(int i) => d.stops[i].name ?? l.roadStopNumber(i + 1);
        return Scaffold(
          appBar: AppBar(
            title: Text(driveName(context, d)),
            actions: [
              IconButton(
                key: const Key('test-drive-rename'),
                tooltip: l.testDriveRename,
                icon: const Icon(Icons.edit_outlined),
                onPressed: _busy ? null : () => _rename(l.testDriveRename, d.name, d.renamed),
              ),
            ],
          ),
          body: ListView(
            padding: pagePadding,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
                child: Text(driveFacts(l, metres: d.metres, stops: d.stops.length, time: d.duration), style: theme.textTheme.titleMedium),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                child: FilledButton(key: const Key('test-drive-again'), onPressed: free ? () => _drive(d) : null, child: Text(l.testDriveAgain)),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Text(l.testDriveAgainHint, style: muted, textAlign: TextAlign.center),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                child: OutlinedButton(
                  key: const Key('test-drive-play'),
                  onPressed: free ? () => _show(widget.drives.play(d)) : null,
                  child: Text(l.testDrivePlay),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Text(l.testDrivePlayHint, style: muted, textAlign: TextAlign.center),
              ),
              SectionTitle(l.testDriveStopNames),
              Card(
                child: Column(
                  children: [
                    for (var i = 0; i < d.stops.length; i++)
                      ListTile(
                        key: Key('test-drive-stop-$i'),
                        leading: const TintIcon(Icons.place_outlined),
                        title: Text(stopLabel(i)),
                        trailing: const Icon(Icons.edit_outlined),
                        onTap: _busy ? null : () => _rename(l.roadStopNumber(i + 1), d.stops[i].name, (name) => d.stopRenamed(i, name)),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                child: TextButton(key: const Key('test-drive-delete'), onPressed: _busy ? null : () => _delete(d), child: Text(l.testDriveDelete)),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _NameDialog extends StatefulWidget {
  const _NameDialog({required this.title, this.name});

  final String title;
  final String? name;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final TextEditingController _text = TextEditingController(text: widget.name);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _save() => Navigator.pop(context, _text.text);

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        key: const Key('test-drive-name'),
        controller: _text,
        autofocus: true,
        maxLength: 60,
        textInputAction: TextInputAction.done,
        decoration: InputDecoration(labelText: l.nameField),
        onSubmitted: (_) => _save(),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(l.cancelButton)),
        FilledButton(key: const Key('test-drive-name-save'), onPressed: _save, child: Text(l.saveButton)),
      ],
    );
  }
}
