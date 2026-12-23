import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../onboarding/intro_pages.dart';
import '../tracking/tracking_permissions.dart';
import 'system_check.dart';
import 'system_check_screen.dart';

/// "Try it once" in the intro (vehicle-app#40): the phone check as it looks
/// before a drive, with the rows that make sense without one. "Next" always
/// works, also while it runs or when something is missing.
class PracticeCheckPage extends StatefulWidget {
  const PracticeCheckPage({
    super.key,
    required this.api,
    required this.phone,
    required this.vehicleId,
    required this.step,
    required this.steps,
    required this.next,
    required this.back,
    this.permissions = const TrackingPermissions(),
  });

  final SystemCheckApi api;
  final PhoneChecks phone;

  /// A bus the person may drive: the connection is checked by asking
  /// Buspilot about it.
  final String vehicleId;
  final int step;
  final int steps;
  final VoidCallback next;
  final VoidCallback back;
  final TrackingPermissions permissions;

  @override
  State<PracticeCheckPage> createState() => _PracticeCheckPageState();
}

class _PracticeCheckPageState extends State<PracticeCheckPage> {
  SystemCheckRunner? _runner;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _runner ??= SystemCheckRunner(
      api: widget.api,
      phone: widget.phone,
      vehicleId: widget.vehicleId,
      tracksShift: true,
      practice: true,
      language: Localizations.localeOf(context).languageCode,
    )..run();
  }

  @override
  void dispose() {
    _runner?.dispose();
    super.dispose();
  }

  Future<void> _fix(CheckProblem p) async {
    if (!await fixCheckProblem(context, p, widget.permissions)) return;
    if (mounted) await _runner!.run();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final r = _runner!;
    return ListenableBuilder(
      listenable: r,
      builder: (context, _) {
        final running = r.state == CheckRunState.running;
        return IntroPage(
          key: const Key('intro-practice'),
          icon: Icons.fact_check_outlined,
          title: l.introPracticeTitle,
          body: l.introPracticeBody,
          content: [
            const SizedBox(height: 16),
            Card(
              margin: EdgeInsets.zero,
              child: Column(children: [for (final row in r.rows) CheckRowTile(row: row, onFix: running ? null : _fix)]),
            ),
            const SizedBox(height: 8),
            CheckResultLine(runner: r),
            const SizedBox(height: 8),
            Text(l.introPracticeLater, style: Theme.of(context).textTheme.bodyLarge),
          ],
          action: l.introNext,
          onAction: widget.next,
          secondary: l.checkAgain,
          onSecondary: running ? null : r.run,
          step: widget.step,
          steps: widget.steps,
          onBack: widget.step == 0 ? null : widget.back,
        );
      },
    );
  }
}
