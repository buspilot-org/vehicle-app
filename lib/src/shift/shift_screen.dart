import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../l10n/l10n.dart';
import '../tracking/permission_screen.dart';
import '../tracking/tracking_permissions.dart';
import '../ui/theme.dart';
import 'shift_controller.dart';
import 'shift_flows.dart';
import 'shift_models.dart';
import 'shift_texts.dart';

/// During the shift: vehicle, since when, whether this phone sends
/// positions, checklists, the join code for assistants, and the end.
class ShiftScreen extends StatelessWidget {
  const ShiftScreen({super.key, required this.controller, required this.menu, this.permissions = const TrackingPermissions()});

  final ShiftController controller;
  final List<Widget> menu;
  final TrackingPermissions permissions;

  Future<void> _fixTracking(BuildContext context) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => PermissionScreen(permissions: permissions)));
    await controller.retryTracking();
  }

  void _showJoinCode(BuildContext context, Shift shift) => showDialog<void>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(c.l10n.joinCodeTitle),
      content: SizedBox(
        width: 260,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Dark on white for any scanner, whatever the theme.
            ColoredBox(
              color: Colors.white,
              child: QrImageView(data: JoinCode(shift.id).encode(), size: 240, padding: const EdgeInsets.all(12)),
            ),
            const SizedBox(height: 12),
            Text(c.l10n.joinCodeBody),
          ],
        ),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(c), child: Text(c.l10n.closeButton))],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l.shiftTitle), actions: menu),
      body: ListenableBuilder(
        listenable: controller,
        builder: (context, _) {
          final c = controller;
          final s = c.shift;
          if (s == null) return const SizedBox.shrink();
          final driver = c.crewRole == CrewRole.driver;
          final tracking = c.tracksShift;
          final String trackingText;
          if (tracking) {
            trackingText = c.trackingError != null ? l.shiftTrackingFailed : l.shiftTrackingOn;
          } else if (s.trackingDeviceId != null) {
            trackingText = l.shiftTrackedByOtherPhone;
          } else {
            trackingText = l.shiftNoTracking;
          }
          final trackingOk = tracking && c.trackingError == null;
          return ListView(
            padding: const EdgeInsets.symmetric(vertical: 8),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(driver ? l.shiftRoleDriver : l.shiftRoleAssistant, style: theme.textTheme.labelLarge),
                      Text(s.vehicleName, style: theme.textTheme.displaySmall),
                      Text(l.shiftSince(clockTime(context, s.startedAt))),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Icon(
                            trackingOk ? Icons.gps_fixed : Icons.gps_off,
                            color: trackingOk ? context.brand.onTime : (tracking ? theme.colorScheme.error : theme.disabledColor),
                          ),
                          const SizedBox(width: 8),
                          Expanded(child: Text(trackingText)),
                        ],
                      ),
                      if (tracking && c.trackingError != null) ...[
                        if (c.trackingError!.isNotEmpty)
                          Text(c.trackingError!, style: TextStyle(color: theme.colorScheme.error)),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton(onPressed: c.busy ? null : () => _fixTracking(context), child: Text(l.fixButton)),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              Card(
                child: Column(
                  children: [
                    ListTile(
                      leading: const Icon(Icons.checklist),
                      title: Text(l.beforeTripButton),
                      trailing: const Icon(Icons.chevron_right),
                      enabled: !c.busy,
                      onTap: () => beforeTripFlow(context, c),
                    ),
                    if (driver)
                      ListTile(
                        leading: const Icon(Icons.qr_code),
                        title: Text(l.joinCodeButton),
                        subtitle: Text(l.joinCodeHint),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => _showJoinCode(context, s),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: OutlinedButton(
                  onPressed: c.busy ? null : () => endShiftFlow(context, c),
                  child: Text(driver ? l.endShiftButton : l.leaveShiftButton),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
