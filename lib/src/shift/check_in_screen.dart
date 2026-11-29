import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../setup/qr_scan_screen.dart';
import '../tracking/tracking_permissions.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';
import 'shift_api.dart';
import 'shift_controller.dart';
import 'shift_flows.dart';
import 'shift_models.dart';
import 'shift_texts.dart';
import 'sign_in_screen.dart';

/// No shift yet: today's plan, the vehicles, and joining a shift as crew.
class CheckInScreen extends StatelessWidget {
  const CheckInScreen({
    super.key,
    required this.controller,
    required this.menu,
    this.permissions = const TrackingPermissions(),
    this.scan,
  });

  final ShiftController controller;
  final List<Widget> menu;
  final TrackingPermissions permissions;

  /// Opens the scanner; replaced in tests.
  final Future<String?> Function(BuildContext context)? scan;

  Future<void> _start(BuildContext context, Vehicle v, {String? plannedShiftId}) =>
      startShiftFlow(context, controller: controller, vehicle: v, plannedShiftId: plannedShiftId, permissions: permissions);

  Future<void> _join(BuildContext context) async {
    if (controller.startInProgress || controller.busy) return;
    controller.startInProgress = true;
    try {
      await _joinFlow(context);
    } finally {
      controller.startInProgress = false;
    }
  }

  Future<void> _joinFlow(BuildContext context) async {
    final l = context.l10n;
    final text = await (scan ?? _openScanner)(context);
    if (text == null || !context.mounted) return;
    final code = JoinCode.tryParse(text);
    if (code == null) {
      showError(context, l.joinNotJoinCode);
      return;
    }
    try {
      await controller.join(code.shiftId);
    } on ShiftApiException catch (e) {
      // join_shift refuses an ended shift with P0001.
      if (context.mounted) showError(context, e.error == ShiftApiError.refused ? l.errShiftNotOpen : apiErrorText(l, e));
    }
  }

  static Future<String?> _openScanner(BuildContext context) => Navigator.of(context).push<String>(
    MaterialPageRoute(builder: (c) => QrScanScreen(title: c.l10n.joinScanTitle, hint: c.l10n.joinScanHint)),
  );

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: BrandTitle(l.checkInTitle), actions: menu),
      body: ListenableBuilder(
        listenable: controller,
        builder: (context, _) {
          final c = controller;
          final plans = c.plans;
          final vehicles = c.vehicles;
          final busy = c.busy;
          final planVehicleIds = {for (final p in plans) ?p.vehicle?.id};
          final others = [for (final v in vehicles) if (!planVehicleIds.contains(v.id)) v];
          return RefreshIndicator(
            onRefresh: c.retry,
            child: ListView(
              padding: pagePadding,
              children: [
                if (c.endedElsewhere != null) EndedNotice(shift: c.endedElsewhere!, onDismiss: c.dismissEndedNotice),
                if (c.loadError != null)
                  Notice(
                    text: apiErrorText(l, c.loadError!),
                    tone: NoticeTone.attention,
                    icon: Icons.cloud_off,
                    action: l.retryButton,
                    onAction: c.retry,
                  ),
                for (final p in plans) _PlanCard(plan: p, busy: busy, onStart: (v) => _start(context, v, plannedShiftId: p.id)),
                if (others.isNotEmpty) ...[
                  SectionTitle(plans.isEmpty ? l.pickVehicle : l.otherVehicle),
                  // One vehicle and no plan: one big button ("Start today's
                  // drive").
                  if (vehicles.length == 1 && plans.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      child: FilledButton.icon(
                        icon: const Icon(Icons.directions_bus),
                        label: Text(l.startShiftOn(vehicles.single.name)),
                        onPressed: busy ? null : () => _start(context, vehicles.single),
                      ),
                    )
                  else
                    Card(
                      child: Column(
                        children: [
                          for (final v in others)
                              ListTile(
                                leading: VehicleAvatar(ownTracker: !v.signInRequired),
                                // One line: the name, and "Last time" as a tag
                                // instead of a sentence below it.
                                title: Row(
                                  children: [
                                    Flexible(child: Text(v.name, overflow: TextOverflow.ellipsis)),
                                    if (v.id == c.lastVehicleId) ...[
                                      const SizedBox(width: 12),
                                      Tag(l.lastDriven, icon: Icons.history),
                                    ],
                                  ],
                                ),
                                trailing: const Icon(Icons.chevron_right),
                                enabled: !busy,
                                onTap: () => _start(context, v),
                              ),
                        ],
                      ),
                    ),
                ] else if (c.loadError == null && plans.isEmpty && vehicles.isEmpty)
                  Notice(text: l.noVehicles),
                const SizedBox(height: 12),
                SectionTitle(l.joinTitle),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Text(l.joinBody, style: theme.textTheme.bodyMedium?.copyWith(color: context.brand.textMuted)),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.qr_code_scanner),
                    label: Text(l.joinButton),
                    onPressed: busy ? null : () => _join(context),
                  ),
                ),
                if (busy) const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator())),
              ],
            ),
          );
        },
      ),
    );
  }
}


class _PlanCard extends StatelessWidget {
  const _PlanCard({required this.plan, required this.busy, required this.onStart});

  final PlannedShift plan;
  final bool busy;
  final void Function(Vehicle v) onStart;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final v = plan.vehicle;
    final time = '${clockTime(context, plan.startsAt)}–${clockTime(context, plan.endsAt)}';
    return Card(
      // Today's plan is the main thing on this screen: outlined in asagi.
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(cardRadius),
        side: BorderSide(color: context.brand.primary, width: 2),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Tag(l.todayPlan),
            const SizedBox(height: 8),
            if (v != null) Text(v.name, style: theme.textTheme.displaySmall),
            Text(time, style: theme.textTheme.titleMedium),
            if (plan.note != null && plan.note!.trim().isNotEmpty)
              Text(plan.note!, style: theme.textTheme.bodyMedium?.copyWith(color: context.brand.textMuted)),
            const SizedBox(height: 16),
            if (v != null)
              FilledButton.icon(
                icon: const Icon(Icons.directions_bus),
                onPressed: busy ? null : () => onStart(v),
                label: Text(l.startShiftOn(v.name)),
              )
            else
              Notice(text: l.planNoVehicle, margin: EdgeInsets.zero),
          ],
        ),
      ),
    );
  }
}
