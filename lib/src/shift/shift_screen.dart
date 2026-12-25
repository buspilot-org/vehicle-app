import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../check/system_check.dart';
import '../car/car_screen.dart';
import '../car/car_tracking.dart';
import '../l10n/l10n.dart';
import '../messages/late_message_card.dart';
import '../messages/message_rows.dart';
import '../road/on_road_screen.dart' show positionsKeptText;
import '../road/road_controller.dart';
import '../tracking/permission_screen.dart';
import '../tracking/tracking_permissions.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';
import 'change_bus_screen.dart';
import 'end_trip_flow.dart';
import 'shift_controller.dart';
import 'shift_flows.dart';
import 'shift_models.dart';
import 'shift_texts.dart';

/// During the shift: vehicle, since when, whether this phone sends
/// positions, checklists, the join code for assistants, and the end.
/// How soon after the start of a drive the automatic phone check counts the
/// bus as standing (vehicle-app#122).
const justStartedWithin = Duration(minutes: 2);

class ShiftScreen extends StatelessWidget {
  const ShiftScreen({
    super.key,
    required this.controller,
    required this.menu,
    this.permissions = const TrackingPermissions(),
    this.checkApi,
    this.phoneChecks,
    this.road,
    this.onOpenRoad,
  });

  final ShiftController controller;
  final List<Widget> menu;
  final TrackingPermissions permissions;

  /// The phone check (vehicle-app#18); null: not offered (no engine address).
  final SystemCheckApi? checkApi;
  final PhoneChecks? phoneChecks;

  /// The vehicle's trip (vehicle-app#19): while one runs or is due, a row
  /// opens the on-the-road screen with [onOpenRoad].
  final RoadController? road;
  final VoidCallback? onOpenRoad;

  /// Opens the phone check for the current shift. [atStop]: the bus stands,
  /// so the check runs even while the engine still counts a trip as running
  /// (vehicle-app#122).
  Future<void> _openCheck(BuildContext context, {bool atStop = false}) =>
      openPhoneCheck(context, controller: controller, api: checkApi, phone: phoneChecks, permissions: permissions, atStop: atStop);

  /// The bus stands when the automatic check opens: the drive started just
  /// now and the road shows no running trip. A check postponed by the road
  /// screen may open later, while driving: then the "on a trip" guard stays.
  bool _justStarted(Shift s) =>
      controller.now.difference(s.startedAt) < justStartedWithin && road?.trip?.active != true;

  Future<void> _fixTracking(BuildContext context) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => PermissionScreen(permissions: permissions)));
    await controller.retryTracking();
  }

  /// The sign-in during the shift. Without a session the screen cannot tell
  /// whether the bus drives, so the driver is asked first (ながら運転).
  Future<void> _signIn(BuildContext context) async {
    if (controller.crewRole == CrewRole.driver && road?.trip?.active == true) {
      final stopped = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(c.l10n.signInStoppedTitle),
          content: Text(c.l10n.signInStoppedBody),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: Text(c.l10n.signInBackToDrive)),
            FilledButton(key: const Key('sign-in-stopped'), onPressed: () => Navigator.pop(c, true), child: Text(c.l10n.signInButton)),
          ],
        ),
      );
      if (stopped != true) return;
    }
    controller.openSignIn();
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
            Text(c.l10n.joinCodeBody, style: Theme.of(c).textTheme.bodyLarge),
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
      appBar: AppBar(title: BrandTitle(l.shiftTitle), actions: menu),
      body: ListenableBuilder(
        listenable: Listenable.merge([controller, controller.tracking.changes, ?road, ?controller.messages]),
        builder: (context, _) {
          final c = controller;
          final s = c.shift;
          if (s == null) return const SizedBox.shrink();
          final checkOffered = checkApi != null && phoneChecks != null && s.vehicleId != null;
          // Right after check-in (the bus stands): once, without a tap.
          if (checkOffered && c.checkPending) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (context.mounted && c.takeCheckPending()) _openCheck(context, atStop: _justStarted(s));
            });
          }
          final driver = c.crewRole == CrewRole.driver;
          // A car screen shares the car's own position (vehicle-app#151).
          // When the car sends none, that is said calmly: nothing to fix
          // on the screen, it goes on by itself.
          final carTracks = c.tracksShift && carScreen;
          final carTracking = c.tracking;
          final carSilent = carTracks && (!c.trackingRunning || (carTracking is CarScreenTracking && carTracking.silent));
          final tracking = c.tracksShift && !carScreen;
          final String trackingText;
          if (carTracks) {
            trackingText = carSilent ? l.shiftTrackingCarSilent : l.shiftTrackingCar;
          } else if (tracking) {
            trackingText = c.trackingRunning ? l.shiftTrackingOn : l.shiftTrackingFailed;
          } else if (s.trackingDeviceId != null) {
            trackingText = l.shiftTrackedByOtherPhone;
          } else {
            trackingText = l.shiftNoTracking;
          }
          final trackingOk = c.trackingRunning && !carSilent;
          // Calm colours only: a problem is said once, in soft amber, with
          // what to do; nothing blinks or asks for haste.
          final trackingTone = carTracks
              ? (carSilent ? NoticeTone.info : NoticeTone.ok)
              : !tracking
              ? NoticeTone.info
              : trackingOk
              ? NoticeTone.ok
              : NoticeTone.attention;
          final roadOffered = road?.trip != null && onOpenRoad != null;
          // The trip of the bus, running or due (vehicle-app#125): the crew
          // may end it here; the server says when only the office may.
          final endTrip = road?.trip;
          // Not while the driver drives (ながら運転): the row stays, says when.
          final endTripHeld = driver && road?.moving == true;
          return ListView(
            padding: pagePadding,
            children: [
              if (roadOffered)
                Card(
                  child: ListTile(
                    key: const Key('open-road'),
                    leading: const TintIcon(Icons.route),
                    title: Text(l.roadOpen),
                    subtitle: Text(l.roadOpenHint),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: onOpenRoad,
                  ),
                ),
              if (endTrip != null && c.messages != null) LateMessageCard(controller: c, road: road!),
              if (endTrip != null)
                Card(
                  child: ListTile(
                    key: const Key('end-trip'),
                    leading: const TintIcon(Icons.do_not_disturb_on_outlined),
                    title: Text(l.endTripButton),
                    subtitle: Text(endTripHeld ? l.roadMenuWhenStopped : endTrip.active ? l.endTripHintActive : l.endTripHintPlanned),
                    trailing: const Icon(Icons.chevron_right),
                    enabled: !c.busy && !endTripHeld,
                    onTap: () => endTripFlow(context, c, road!),
                  ),
                ),
              Card(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Tag(driver ? l.shiftRoleDriver : l.shiftRoleAssistant),
                      const SizedBox(height: 8),
                      Text(s.vehicleName, style: theme.textTheme.displaySmall),
                      Text(l.shiftSince(clockTime(context, s.startedAt)), style: theme.textTheme.titleMedium?.copyWith(color: context.brand.textMuted)),
                    ],
                  ),
                ),
              ),
              // Started without connection from the shift kept on the phone
              // (vehicle-app#187): calm, nothing to do. While the start itself
              // is not sent, its own line says so.
              if (c.shiftKept && !c.signInNeeded && !c.startWaiting && !c.startRefused) Notice(key: const Key('shift-kept'), text: l.shiftKeptOffline, icon: Icons.cloud_off),
              // The session is gone, the shift is not (vehicle-app#186): the
              // sign-in waits until after the drive. A bus screen has none.
              if (c.signInNeeded)
                Notice(
                  key: const Key('sign-in-later'),
                  text: c.busScreen ? l.shiftBusScreenLater : l.shiftSignInLater,
                  icon: Icons.login,
                  action: c.busScreen || road?.moving == true ? null : l.signInButton,
                  onAction: c.busy ? null : () => _signIn(context),
                ),
              if (positionsKeptText(l, road) case final kept?) Notice(key: const Key('positions-kept'), text: kept, icon: Icons.save_outlined),
              ...noteNotices(l, c),
              // Started without signal a moment ago: tracking is just starting.
              if (!(c.busy && c.startWaiting && tracking && !trackingOk))
                Notice(
                  text: trackingText,
                  tone: trackingTone,
                  icon: trackingOk ? Icons.gps_fixed : (s.trackingDeviceId == null ? Icons.cell_tower : Icons.gps_off),
                  action: tracking && !trackingOk ? l.fixButton : null,
                  onAction: c.busy ? null : () => _fixTracking(context),
                ),
              const SizedBox(height: 6),
              if (c.messages != null) MessageRows(controller: c, road: road),
              Card(
                child: Column(
                  children: [
                    if (checkOffered)
                      ListTile(
                        key: const Key('open-check'),
                        leading: const TintIcon(Icons.verified_outlined),
                        title: Text(l.checkRowTitle),
                        subtitle: Text(c.lastCheckOk == null ? l.checkRowHint : c.lastCheckOk! ? l.checkRowOk : l.checkRowWarn),
                        trailing: const Icon(Icons.chevron_right),
                        enabled: !c.busy,
                        onTap: () => _openCheck(context),
                      ),
                    ListTile(
                      leading: const TintIcon(Icons.checklist),
                      title: Text(l.beforeTripButton),
                      trailing: const Icon(Icons.chevron_right),
                      enabled: !c.busy,
                      onTap: () => beforeTripFlow(context, c),
                    ),
                    // A bus screen stays with its bus.
                    if (driver && !c.busScreen)
                      ListTile(
                        key: const Key('change-bus'),
                        leading: const TintIcon(Icons.swap_horiz),
                        title: Text(l.changeBusButton),
                        subtitle: Text(l.changeBusHint),
                        trailing: const Icon(Icons.chevron_right),
                        enabled: !c.busy,
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute<bool>(builder: (_) => ChangeBusScreen(controller: c, permissions: permissions)),
                        ),
                      ),
                    // Nobody can join a shift the server does not know yet.
                    if (driver && !c.startWaiting)
                      ListTile(
                        leading: const TintIcon(Icons.qr_code),
                        title: Text(l.joinCodeButton),
                        subtitle: Text(l.joinCodeHint),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => _showJoinCode(context, s),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 24, 16, 8),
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
