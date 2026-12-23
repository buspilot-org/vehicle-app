import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../shift/shift_texts.dart' show clockTime;
import '../tracking/permission_screen.dart';
import '../tracking/tracking_permissions.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';
import 'system_check.dart';

/// The system check before a drive (vehicle-app#18), like a pilot checking
/// the instruments: a few rows that turn green one by one, then one result
/// line. Plain words; every problem says what to do. Warnings never block
/// the shift: "Done" is always there.
class SystemCheckScreen extends StatefulWidget {
  const SystemCheckScreen({super.key, required this.runner, this.permissions = const TrackingPermissions(), this.onPermissionsFixed});

  final SystemCheckRunner runner;
  final TrackingPermissions permissions;

  /// After the settings were opened from the check (for example: start
  /// tracking again, which failed without the permission).
  final Future<void> Function()? onPermissionsFixed;

  @override
  State<SystemCheckScreen> createState() => _SystemCheckScreenState();
}

class _SystemCheckScreenState extends State<SystemCheckScreen> {
  SystemCheckRunner get _r => widget.runner;

  @override
  void initState() {
    super.initState();
    if (_r.state == CheckRunState.idle) _r.run();
  }

  Future<void> _fix(CheckProblem p) async {
    if (!await fixCheckProblem(context, p, widget.permissions)) return;
    await widget.onPermissionsFixed?.call();
    if (mounted) await _r.run();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: BrandTitle(l.checkTitle)),
      body: ListenableBuilder(
        listenable: _r,
        builder: (context, _) {
          final running = _r.state == CheckRunState.running;
          return ListView(
            padding: pagePadding,
            children: [
              if (_r.state == CheckRunState.onTrip)
                Notice(text: l.checkOnTrip, icon: Icons.directions_bus_outlined)
              else ...[
                Card(
                  child: Column(
                    children: [for (final row in _r.rows) CheckRowTile(row: row, onFix: running ? null : _fix)],
                  ),
                ),
                const SizedBox(height: 8),
                CheckResultLine(runner: _r),
              ],
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                child: FilledButton(
                  key: const Key('check-done'),
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text(l.checkDone),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: OutlinedButton(
                  key: const Key('check-again'),
                  onPressed: running ? null : _r.run,
                  child: Text(l.checkAgain),
                ),
              ),
              if (running)
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: Text(l.checkRunning, textAlign: TextAlign.center, style: theme.textTheme.bodyMedium?.copyWith(color: context.brand.textMuted)),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// Opens what helps with [p]; false when there is nothing to open.
Future<bool> fixCheckProblem(BuildContext context, CheckProblem p, TrackingPermissions permissions) async {
  switch (p) {
    case CheckProblem.location:
      await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => PermissionScreen(permissions: permissions)));
    case CheckProblem.batteryBackground:
      await permissions.requestBatteryExemption();
    default:
      return false;
  }
  return true;
}

String checkLabel(AppLocalizations l, BuildContext context, CheckRow row) => switch (row.item) {
  CheckItem.location => l.checkLocation,
  CheckItem.connection => l.checkConnection,
  CheckItem.battery => l.checkBattery,
  CheckItem.received => l.checkReceived,
  CheckItem.trip =>
    row.state == CheckState.ok && row.tripName != null
        ? (row.tripTime == null ? l.checkTripToday(row.tripName!) : l.checkTripTodayAt(row.tripName!, clockTime(context, row.tripTime!)))
        : l.checkTrip,
  CheckItem.riders => l.checkRiders,
};

String checkProblemText(AppLocalizations l, CheckProblem p) => switch (p) {
  CheckProblem.location => l.checkFixLocation,
  CheckProblem.connection => l.checkFixConnection,
  CheckProblem.service => l.checkFixService,
  CheckProblem.batteryLow => l.checkFixBatteryLow,
  CheckProblem.batteryBackground => l.checkFixBatteryBackground,
  CheckProblem.notReceived => l.checkFixNotReceived,
  CheckProblem.busPhoneNotSending => l.checkFixBusPhone,
  CheckProblem.noTripToday => l.checkFixNoTrip,
  CheckProblem.noTripLeft => l.checkFixNoTripLeft,
  CheckProblem.otherVehicles => l.checkFixOtherVehicles,
  CheckProblem.ridersCantSee => l.checkFixRiders,
};

/// One row of the check: its state, and what to do when something is missing.
class CheckRowTile extends StatelessWidget {
  const CheckRowTile({super.key, required this.row, required this.onFix});

  final CheckRow row;
  final Future<void> Function(CheckProblem p)? onFix;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final bp = context.brand;
    final Widget leading = switch (row.state) {
      CheckState.running => const SizedBox.square(dimension: 28, child: CircularProgressIndicator(strokeWidth: 3)),
      CheckState.ok => Icon(Icons.check_circle, color: bp.onTimeText, size: 28),
      CheckState.warn => Icon(Icons.error_outline, color: bp.arrivingText, size: 28),
      CheckState.skipped => Icon(Icons.remove_circle_outline, color: bp.textMuted, size: 28),
      CheckState.waiting => Icon(Icons.circle_outlined, color: bp.textMuted, size: 28),
    };
    final p = row.problem;
    final action = p == CheckProblem.location
        ? l.checkOpenSettings
        : p == CheckProblem.batteryBackground
        ? l.checkAllow
        : null;
    return ListTile(
      key: Key('check-${row.item.name}'),
      leading: Semantics(label: _stateLabel(l, row.state), child: leading),
      title: Text(checkLabel(l, context, row), style: Theme.of(context).textTheme.titleMedium),
      subtitle: p == null || row.state != CheckState.warn
          ? null
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(checkProblemText(l, p), style: Theme.of(context).textTheme.bodyLarge),
                if (action != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: OutlinedButton(onPressed: onFix == null ? null : () => onFix!(p), child: Text(action)),
                  ),
              ],
            ),
    );
  }

  static String _stateLabel(AppLocalizations l, CheckState s) => switch (s) {
    CheckState.ok => l.checkStateOk,
    CheckState.warn => l.checkStateWarn,
    CheckState.running => l.checkRunning,
    _ => '',
  };
}

/// The one line below the rows, once the check is done.
class CheckResultLine extends StatelessWidget {
  const CheckResultLine({super.key, required this.runner});

  final SystemCheckRunner runner;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    if (runner.state != CheckRunState.done) return const SizedBox.shrink();
    final problems = runner.problems;
    if (problems.isEmpty) {
      final riders = runner.rows.any((r) => r.item == CheckItem.riders && r.state == CheckState.ok);
      return Notice(key: const Key('check-result'), text: riders ? l.checkAllSet : l.checkAllSetShort, tone: NoticeTone.ok);
    }
    return Notice(
      key: const Key('check-result'),
      tone: NoticeTone.attention,
      text: '${l.checkThingsToFix(problems.length)}\n${checkProblemText(l, problems.first.problem!)}',
    );
  }
}
