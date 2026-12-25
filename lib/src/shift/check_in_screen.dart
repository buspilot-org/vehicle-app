import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../config/tracking_config.dart' show isEnginePositionsUrl;
import '../car/car_screen.dart';
import '../l10n/l10n.dart';
import '../messages/message_rows.dart';
import '../messages/my_shifts_page.dart';
import '../messages/notices_page.dart';
import '../setup/qr_scan_screen.dart';
import '../tracking/tracking_permissions.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';
import '../update/update_available_notice.dart';
import 'booking_log_screen.dart';
import 'shift_api.dart';
import 'shift_controller.dart';
import 'shift_flows.dart';
import 'shift_models.dart';
import 'shift_texts.dart';
import 'sign_in_screen.dart';

/// No shift yet: today's plan and bookings, the vehicles, and joining a
/// shift as crew.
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
        listenable: Listenable.merge([controller, ?controller.messages]),
        builder: (context, _) {
          final c = controller;
          final unread = c.messages?.unread ?? 0;
          final planChanged = (c.messages?.shifts.changes ?? 0) > 0;
          final plans = c.plans;
          final vehicles = c.vehicles;
          final busy = c.busy;
          final bookings = c.bookings;
          final planVehicleIds = {for (final p in plans) ?p.vehicle?.id};
          // A booked vehicle the person may drive gets its own start button
          // on the booking card (unless a plan card has one already).
          final bookedVehicles = <String, Vehicle>{
            for (final b in bookings)
              if (!c.bookingsKept && !planVehicleIds.contains(b.vehicleId) && c.now.isBefore(b.endsAt))
                for (final v in vehicles)
                  if (v.id == b.vehicleId) v.id: v,
          };
          final others = [
            for (final v in vehicles)
              if (!planVehicleIds.contains(v.id) && !bookedVehicles.containsKey(v.id)) v,
          ];
          // Cards with a start button: then the vehicle list is "another
          // vehicle".
          final cards = plans.length + bookedVehicles.length;
          // Right after this phone ended a booked drive: the optional trip
          // log, once.
          if (c.logPending) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              final b = c.takeLogPending();
              if (context.mounted && b != null) openBookingLog(context, c, b);
            });
          }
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
                // Ended without signal (vehicle-app#189): sent by itself.
                if (c.endWaiting)
                  Notice(
                    key: const Key('end-waiting'),
                    text: c.leaveWaiting ? l.shiftLeaveWaiting : l.shiftEndWaiting,
                    icon: Icons.cloud_upload_outlined,
                  ),
                // Photos of a check on their way (server#32).
                if (c.photos.waiting)
                  Notice(key: const Key('photos-waiting'), text: l.photosWaiting, icon: Icons.photo_camera_outlined),
                ...noteNotices(l, c),
                // From the office, said once and calmly; read in the menu later.
                if (unread > 0)
                  Notice(
                    key: const Key('notices-new'),
                    text: l.noticesNew(unread),
                    icon: Icons.mail_outline,
                    action: l.noticesRead,
                    onAction: () => openNotices(context, c),
                  ),
                if (planChanged)
                  Notice(
                    key: const Key('plan-changed'),
                    text: l.myShiftsChanged,
                    icon: Icons.calendar_month,
                    action: l.myShiftsShow,
                    onAction: () => openMyShifts(context, c),
                  ),
                // A queued end-of-drive check the server refused for good.
                if (c.endCheckUndelivered)
                  Notice(
                    key: const Key('end-check-undelivered'),
                    text: l.endCheckUndelivered,
                    onDismiss: c.dismissUndelivered,
                    dismissTooltip: l.closeButton,
                  ),
                // No connection: the drive can start all the same
                // (vehicle-app#220); the screen updates by itself.
                if (c.checkInKept)
                  Notice(key: const Key('check-in-kept'), text: c.keptCanStart ? l.checkInKept : l.checkInKeptOnly, icon: Icons.cloud_off)
                else if (c.loadError != null)
                  Notice(
                    text: c.loadError!.error == ShiftApiError.network && vehicles.isEmpty ? l.checkInNotLoaded : apiErrorText(l, c.loadError!),
                    tone: NoticeTone.attention,
                    icon: Icons.cloud_off,
                    action: l.retryButton,
                    onAction: c.retry,
                  ),
                for (final p in plans) _PlanCard(plan: p, now: c.now, busy: busy, onStart: (v) => _start(context, v, plannedShiftId: p.id)),
                for (final b in bookings)
                  _BookingCard(
                    booking: b,
                    now: c.now,
                    kept: c.bookingsKept,
                    vehicle: bookedVehicles[b.vehicleId],
                    // Started from the plan card for the same vehicle.
                    planned: planVehicleIds.contains(b.vehicleId),
                    busy: busy,
                    onStart: (v) => _start(context, v),
                    onLog: () => openBookingLog(context, c, b),
                  ),
                if (others.isNotEmpty) ...[
                  SectionTitle(cards == 0 ? l.pickVehicle : l.otherVehicle),
                  // One vehicle and no plan or booking: one big button
                  // ("Start today's drive").
                  if (vehicles.length == 1 && cards == 0)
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
                ] else if (c.loadError == null && plans.isEmpty && bookings.isEmpty && vehicles.isEmpty)
                  Notice(text: l.noVehicles),
                // A newer build is in the store (vehicle-app#103): a calm
                // line after today's choices, never during a shift.
                const UpdateAvailableNotice(),
                // Joining scans the driver's QR code; a car screen has no
                // camera and is the bus's own screen (vehicle-app#150), like
                // a bus screen (vehicle-app#154).
                if (!carScreen && !c.busScreen) ...[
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
                ],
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
  const _PlanCard({required this.plan, required this.now, required this.busy, required this.onStart});

  final PlannedShift plan;
  final DateTime now;
  final bool busy;
  final void Function(Vehicle v) onStart;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final v = plan.vehicle;
    // With the date when it starts on another day: two night shifts in a
    // row have the same times (vehicle-app#195).
    final today = DateUtils.isSameDay(plan.startsAt, now);
    final date = today ? '' : '${MaterialLocalizations.of(context).formatShortMonthDay(plan.startsAt)} ';
    final time = '$date${clockTime(context, plan.startsAt)}–${clockTime(context, plan.endsAt)}';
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
            if (today) ...[Tag(l.todayPlan), const SizedBox(height: 8)],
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

/// Today's vehicle booking (vehicle-app#114): "Today's booking · Bus 2 ·
/// 7:30–18:00 · away game Kobe", and starting the drive on that vehicle.
/// Calm: no countdown, nothing that hurries.
class _BookingCard extends StatelessWidget {
  const _BookingCard({
    required this.booking,
    required this.now,
    required this.kept,
    required this.vehicle,
    required this.planned,
    required this.busy,
    required this.onStart,
    required this.onLog,
  });

  final VehicleBooking booking;
  final DateTime now;

  /// Kept on the phone from the last load (no connection): only shown.
  final bool kept;

  /// The booked vehicle when the person may start a drive on it.
  final Vehicle? vehicle;

  /// A plan card for the same vehicle has the start button.
  final bool planned;
  final bool busy;
  final void Function(Vehicle v) onStart;
  final VoidCallback onLog;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final b = booking;
    final v = vehicle;
    final name = b.vehicleName.isEmpty ? l.bookingNoVehicleName : b.vehicleName;
    return Card(
      key: Key('booking-${b.id}'),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(cardRadius),
        side: BorderSide(color: context.brand.primary, width: 2),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Tag(l.bookingToday, icon: Icons.event),
            const SizedBox(height: 8),
            Text(name, style: theme.textTheme.displaySmall),
            Text(bookingSpan(context, b, now: now), style: theme.textTheme.titleMedium),
            if (b.purpose.isNotEmpty) Text(b.purpose, style: theme.textTheme.bodyLarge),
            if (kept) ...[
              const SizedBox(height: 8),
              Text(l.bookingKept, style: theme.textTheme.bodyMedium?.copyWith(color: context.brand.textMuted)),
            ] else ...[
              // Not once the booking is over.
              if (!planned && now.isBefore(b.endsAt)) ...[
                const SizedBox(height: 16),
                if (v != null)
                  FilledButton.icon(icon: const Icon(Icons.directions_bus), onPressed: busy ? null : () => onStart(v), label: Text(l.startShiftOn(v.name)))
                else
                  Notice(text: l.bookingNotYourVehicle, margin: EdgeInsets.zero),
              ],
              // After the trip (the server takes a log once it started).
              if (b.hasStarted(now)) ...[
                const SizedBox(height: 8),
                if (b.logged)
                  Row(
                    children: [
                      Icon(Icons.check_circle_outline, size: 20, color: context.brand.textMuted),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(l.bookingLogDone, style: theme.textTheme.bodyMedium?.copyWith(color: context.brand.textMuted)),
                      ),
                      TextButton(onPressed: busy ? null : onLog, child: Text(l.bookingLogEdit)),
                    ],
                  )
                else
                  TextButton.icon(icon: const Icon(Icons.edit_note), onPressed: busy ? null : onLog, label: Text(l.bookingLogAdd)),
              ],
            ],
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

  /// The person's own name (server#202).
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
