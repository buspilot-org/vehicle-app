import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';
import 'drive_recorder.dart';
import 'test_drives.dart';
import 'test_drives_page.dart' show driveFacts;

/// While a drive is recorded (vehicle-app#259): one big button, "Stop here",
/// that works while the bus stands. Closes with the recorded drive.
class RecordDrivePage extends StatefulWidget {
  const RecordDrivePage({super.key, required this.drives, this.keepScreenOn});

  final TestDrives drives;
  final Future<void> Function(bool on)? keepScreenOn;

  @override
  State<RecordDrivePage> createState() => _RecordDrivePageState();
}

class _RecordDrivePageState extends State<RecordDrivePage> {
  late final DriveRecorder? _recorder = widget.drives.recorder;

  /// Redraws when positions stay away, too.
  Timer? _tick;
  bool _finishing = false;

  /// What came of the last tap; on the page, as a message at the bottom would
  /// cover the button there.
  String? _said;
  Timer? _saidFor;

  @override
  void initState() {
    super.initState();
    _recorder;
    _tick = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
    widget.drives.addListener(_changed);
    unawaited(widget.keepScreenOn?.call(true).catchError((_) {}));
  }

  @override
  void dispose() {
    _tick?.cancel();
    _saidFor?.cancel();
    widget.drives.removeListener(_changed);
    unawaited(widget.keepScreenOn?.call(false).catchError((_) {}));
    super.dispose();
  }

  /// Ended elsewhere (a shift began): it is kept, and this page goes.
  void _changed() {
    if (_finishing || identical(widget.drives.recorder, _recorder)) return;
    _finishing = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final route = mounted ? ModalRoute.of(context) : null;
      if (route == null || !route.isActive) return;
      Navigator.of(context)
        ..popUntil((r) => r == route)
        ..pop();
    });
  }

  void _say(String text) {
    _saidFor?.cancel();
    _saidFor = Timer(const Duration(seconds: 6), () => setState(() => _said = null));
    setState(() => _said = text);
  }

  void _stopHere() {
    final l = context.l10n;
    switch (widget.drives.stopHere()) {
      case StopMark.marked:
        _say(l.testDriveStopMarked);
      case StopMark.alreadyMarked:
        _say(l.testDriveStopAlready);
      case StopMark.notStanding:
        _say(l.testDriveWhenStanding);
    }
  }

  Future<void> _finish() async {
    if (_finishing) return;
    final r = _recorder;
    if (r != null && r.metres < DriveRecorder.shortest) {
      final yes = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(c.l10n.testDriveShortTitle),
          content: Text(c.l10n.testDriveShortBody),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: Text(c.l10n.testDriveGoOn)),
            FilledButton(key: const Key('test-drive-short-end'), onPressed: () => Navigator.pop(c, true), child: Text(c.l10n.testDriveShortEnd)),
          ],
        ),
      );
      if (yes != true || !mounted || _finishing) return;
    }
    setState(() => _finishing = true);
    try {
      final d = await widget.drives.finish();
      // Not when it closed meanwhile (a shift began).
      if (mounted && (ModalRoute.of(context)?.isCurrent ?? false)) Navigator.of(context).pop(d);
    } on Object {
      if (!mounted) return;
      setState(() => _finishing = false);
      _say(context.l10n.testDriveNotSaved);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.textTheme.titleMedium?.copyWith(color: context.brand.textMuted);
    final r = _finishing ? null : widget.drives.recorder;
    final located = r?.located ?? false;
    final drives = r?.drives ?? false;
    return Scaffold(
      appBar: AppBar(title: Text(l.testDriveRecording)),
      body: SafeArea(
        child: r == null
            ? const Center(child: CircularProgressIndicator())
            : LayoutBuilder(
                builder: (context, box) => SingleChildScrollView(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: box.maxHeight),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Column(
                            children: [
                              Text(
                                driveFacts(l, metres: r.metres, stops: r.stopCount, time: r.since),
                                key: const Key('test-drive-facts'),
                                style: theme.textTheme.titleLarge,
                                textAlign: TextAlign.center,
                              ),
                              const SizedBox(height: 8),
                              if (_said case final said?)
                                Semantics(liveRegion: true, child: Text(said, style: theme.textTheme.titleLarge, textAlign: TextAlign.center))
                              else if (located)
                                Text(l.testDriveFirstLast, style: muted, textAlign: TextAlign.center)
                              else
                                Notice(text: l.testDriveLocating, margin: EdgeInsets.zero),
                            ],
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 24),
                            child: FilledButton(
                              key: const Key('test-drive-stop-here'),
                              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(160), textStyle: theme.textTheme.headlineMedium),
                              onPressed: located && !drives ? _stopHere : null,
                              child: Text(drives ? l.testDriveWhenStanding : l.testDriveStopHere, textAlign: TextAlign.center),
                            ),
                          ),
                          OutlinedButton(
                            key: const Key('test-drive-finish'),
                            onPressed: drives ? null : _finish,
                            child: Text(l.testDriveFinish),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}
