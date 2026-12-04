import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../config/tracking_config.dart' show isEnginePositionsUrl;
import '../l10n/l10n.dart';
import '../setup/qr_scan_screen.dart';
import '../tracking/tracking_permissions.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';
import '../update/update_available_notice.dart';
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
      appBar: AppBar(title: BrandTitle(l.appTitle), actions: menu),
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
                _Welcome(name: c.staffName, operator: c.operatorName(Localizations.localeOf(context).languageCode), now: c.now),
                // Set up for the old Traccar server: it keeps working until
                // that server is switched off, but the new setup code from
                // Office points to Buspilot. No button here: setting up again
                // signs out and needs the QR code from the office.
                if (!isEnginePositionsUrl(c.setup.traccarUrl))
                  Notice(text: l.setupOldAddress, icon: Icons.qr_code_scanner),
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
                                // The name, and "Last time" as a tag instead of a
                                // sentence; the tag moves below the name when the
                                // line is short (large text), the name is never cut.
                                title: Wrap(
                                  spacing: 12,
                                  runSpacing: 4,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Text(v.name),
                                    if (v.id == c.lastVehicleId) Tag(l.lastDriven, icon: Icons.history),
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
                // A newer build is in the store (vehicle-app#103): a calm
                // line after today's choices, never during a shift.
                const UpdateAvailableNotice(),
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

/// "Good morning, Tanaka", today's date and the operator: a short, warm
/// start. Both names come from the server on each load (vehicle-app#108).
class _Welcome extends StatelessWidget {
  const _Welcome({required this.name, required this.operator, required this.now});

  /// The person's own name, else the one the operator gave.
  final String? name;

  /// The operator's current name in the app's language.
  final String? operator;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final h = now.hour;
    final greeting = h >= 4 && h < 11 ? l.greetingMorning : (h >= 11 && h < 17 ? l.greetingDay : l.greetingEvening);
    final lang = Localizations.localeOf(context).toLanguageTag();
    // The Japanese text adds さん: drop one that is already in the name.
    final who = name?.replaceFirst(RegExp(r'\s*(さん|様|さま)$'), '');
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(who == null || who.isEmpty ? greeting : l.greetingName(greeting, who), style: theme.textTheme.titleLarge),
          Text(DateFormat.MMMEd(lang).format(now), style: theme.textTheme.titleMedium?.copyWith(color: context.brand.textMuted)),
          if (operator != null)
            Text(
              operator!,
              key: const Key('welcome-operator'),
              style: theme.textTheme.bodyMedium?.copyWith(color: context.brand.textMuted),
            ),
        ],
      ),
    );
  }
}
