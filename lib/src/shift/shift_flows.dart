import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../check/system_check.dart';
import '../check/system_check_screen.dart';
import '../car/car_screen.dart';
import '../l10n/l10n.dart';
import '../tracking/permission_screen.dart';
import '../tracking/tracking_permissions.dart';
import '../ui/theme.dart';
import 'checklist_photos.dart';
import 'checklist_screen.dart';
import 'name_dialog.dart';
import 'shift_api.dart';
import 'shift_controller.dart';
import 'shift_models.dart';
import 'shift_texts.dart';

/// How a run of checklists ended.
enum ChecklistsOutcome {
  /// All sent; none failed a blocking item.
  passed,

  /// A blocking item failed: the shift cannot start.
  blocked,

  /// The alcohol check blocked the start and already said so on its own
  /// screen (no second message).
  blockedNoted,

  /// The person went back.
  cancelled,
}

/// Runs [checklists] one after the other.
Future<ChecklistsOutcome> runChecklists(
  BuildContext context, {
  required ShiftApi api,
  required ChecklistPhotos photos,
  required List<Checklist> checklists,
  required String vehicleId,
  String? shiftId,
  String? deviceId,
  String? vehicleName,
  String? driverName,
  DateTime Function() clock = DateTime.now,
  SubmitChecklist? submit,
}) async {
  for (var i = 0; i < checklists.length; i++) {
    final r = await Navigator.of(context).push<ChecklistResult>(
      MaterialPageRoute(
        builder: (_) => ChecklistScreen(
          api: api,
          photos: photos,
          checklist: checklists[i],
          vehicleId: vehicleId,
          shiftId: shiftId,
          deviceId: deviceId,
          step: checklists.length > 1 ? '${i + 1} / ${checklists.length}' : null,
          vehicleName: vehicleName,
          driverName: driverName,
          clock: clock,
          submit: submit,
        ),
      ),
    );
    if (r == null) return ChecklistsOutcome.cancelled;
    if (!context.mounted) return ChecklistsOutcome.cancelled;
    // Start checks hold the start; at the shift end or before a trip the
    // record is kept and Office sees the failure.
    if (r.blockingFailed && checklists[i].moment == ChecklistMoment.shiftStart) {
      return checklists[i].alcoholKind != null ? ChecklistsOutcome.blockedNoted : ChecklistsOutcome.blocked;
    }
    if (!r.passed) {
      await showDialog<void>(
        context: context,
        builder: (c) => AlertDialog(
          content: Text(r.queued ? c.l10n.checklistFailedQueuedNote : c.l10n.checklistFailedNote),
          actions: [TextButton(onPressed: () => Navigator.pop(c), child: Text(c.l10n.okButton))],
        ),
      );
      if (!context.mounted) return ChecklistsOutcome.cancelled;
    }
  }
  return ChecklistsOutcome.passed;
}

/// Says that the start is held. With [offerAnswerAgain], also offers to
/// answer the short alcohol check again (true when chosen).
Future<bool> _showBlocked(BuildContext context, {bool offerAnswerAgain = false, bool change = false}) async =>
    await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(c.l10n.startBlockedTitle),
        content: Text(change ? c.l10n.changeBlockedBody : c.l10n.startBlockedBody),
        actions: [
          if (offerAnswerAgain)
            TextButton(
              style: TextButton.styleFrom(minimumSize: const Size(64, tapTarget)),
              onPressed: () => Navigator.pop(c, true),
              child: Text(c.l10n.startBlockedAnswerAgain),
            ),
          FilledButton(onPressed: () => Navigator.pop(c, false), child: Text(c.l10n.okButton)),
        ],
      ),
    ) ==
    true;

/// The short alcohol check at the shift start of [vehicleId], if the office
/// chose it; null when not (or when it cannot be loaded).
Future<Checklist?> _shortAlcoholCheck(ShiftController controller, String vehicleId) async {
  try {
    final lists = await controller.api.checklistsFor(controller.setup.operatorId, vehicleId, ChecklistMoment.shiftStart);
    return lists.where((c) => c.alcoholKind == AlcoholCheckKind.short).firstOrNull;
  } on ShiftApiException {
    return null;
  }
}

/// The driver line of the alcohol check: the name the server records with it
/// (the own name), else the email.
String? _driverName(ShiftController controller) => controller.ownName ?? controller.api.userEmail;

void showError(BuildContext context, String text) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

/// Tracking needs the location permissions; asks for them before the shift
/// starts so that the shift does not start without positions.
Future<bool> ensureTrackingPermissions(BuildContext context, TrackingPermissions permissions) async {
  if ((await permissions.check()).requiredGranted) return true;
  if (!context.mounted) return false;
  await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => PermissionScreen(permissions: permissions)));
  return (await permissions.check()).requiredGranted;
}

/// Check-in on [vehicle]: the question when today's plan or trips are on
/// another bus, then `start_shift`, the takeover question, the shift-start
/// checklists, and again until the shift runs or the person stops. Returns
/// true when the shift started.
Future<bool> startShiftFlow(
  BuildContext context, {
  required ShiftController controller,
  required Vehicle vehicle,
  String? plannedShiftId,
  TrackingPermissions permissions = const TrackingPermissions(),
}) async {
  // A second tap while one start runs (permission screen, dialogs) is ignored.
  if (controller.startInProgress || controller.busy) return false;
  controller.startInProgress = true;
  try {
    // First check-in without a name of one's own (server#202): asked once
    // per app start, prefilled with the office's suggestion. "Later" or a
    // failed save goes on with the check-in.
    if (controller.shouldAskName) {
      controller.nameAsked();
      await showNameDialog(context, controller: controller, ask: true);
      if (!context.mounted) return false;
    }
    // Before the checks: a gentle question when today's plan or trips are on
    // another bus (vehicle-app#43). Keeping the chosen bus is always fine.
    final picked = await askOtherBus(context, controller: controller, chosen: vehicle, chosenPlanId: plannedShiftId);
    if (picked == null || !context.mounted) return false;
    final (bus, plan) = picked;
    final attempt = StartAttempt();
    try {
      return await _shiftRequestFlow(
        context,
        controller: controller,
        vehicle: bus,
        permissions: permissions,
        attempt: attempt,
        plannedShiftId: plan ?? plannedShiftId,
        request: (takeover) => controller.requestStart(bus, plannedShiftId: plan ?? plannedShiftId, takeover: takeover, attempt: attempt),
      );
    } finally {
      unawaited(controller.startOver(attempt));
    }
  } finally {
    controller.startInProgress = false;
  }
}

/// Asks "Today's trips are on Bus 1. Drive Bus 1?" when the person's plan
/// or today's trips point to another bus than [chosen] ([suggestBus]).
/// Returns the bus to drive and the plan the shift follows (null: none known,
/// keep the caller's), or null when the person went back.
Future<(Vehicle, String?)?> askOtherBus(
  BuildContext context, {
  required ShiftController controller,
  required Vehicle chosen,
  String? chosenPlanId,
}) async {
  // The plan the person tapped: no question.
  if (chosenPlanId != null) return (chosen, null);
  final now = controller.now;
  final planned = currentPlan(controller.plans, now);
  // A plan on a bus the person can pick decides alone: no need to ask the
  // server.
  final planDecides = planned != null && (planned.vehicle!.id == chosen.id || controller.vehicles.any((v) => v.id == planned.vehicle!.id));
  final today = planDecides ? null : await controller.tripsToday();
  if (!context.mounted) return null;
  final suggestion = suggestBus(chosen: chosen, pickable: controller.vehicles, plans: controller.plans, today: today, now: now);
  if (suggestion == null) return (chosen, null);
  final other = suggestion.vehicle;
  final drive = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            suggestion.reason == BusSuggestionReason.plan ? c.l10n.otherBusPlanBody(other.name) : c.l10n.otherBusTripsBody(other.name),
            style: Theme.of(c).textTheme.titleMedium,
          ),
          const SizedBox(height: 12),
          Text(c.l10n.otherBusKeepNote(chosen.name), style: Theme.of(c).textTheme.bodyMedium),
        ],
      ),
      actionsOverflowDirection: VerticalDirection.up,
      actions: [
        TextButton(
          key: const Key('keep-bus'),
          style: TextButton.styleFrom(minimumSize: const Size(64, tapTarget)),
          onPressed: () => Navigator.pop(c, false),
          child: Text(c.l10n.otherBusKeep(chosen.name)),
        ),
        FilledButton(
          key: const Key('drive-other-bus'),
          style: FilledButton.styleFrom(minimumSize: const Size(64, tapTarget)),
          onPressed: () => Navigator.pop(c, true),
          child: Text(c.l10n.otherBusDrive(other.name)),
        ),
      ],
    ),
  );
  if (drive == null) return null;
  if (drive) return (other, suggestion.plannedShiftId);
  // Keeping the bus still follows the plan (Office sees which one).
  return (chosen, suggestion.reason == BusSuggestionReason.plan ? suggestion.plannedShiftId : null);
}

/// "Change bus" during the drive (vehicle-app#43): `change_shift_vehicle`
/// with the takeover question and the new bus's own shift-start checks,
/// as at the start. The drive goes on. Returns true when the shift is on
/// [vehicle] now.
Future<bool> changeBusFlow(
  BuildContext context, {
  required ShiftController controller,
  required Vehicle vehicle,
  TrackingPermissions permissions = const TrackingPermissions(),
}) async {
  if (controller.startInProgress || controller.busy) return false;
  controller.startInProgress = true;
  try {
    final ok = await _shiftRequestFlow(
      context,
      controller: controller,
      vehicle: vehicle,
      permissions: permissions,
      // Permissions matter only when this phone will send the positions.
      needsPermissions: vehicle.signInRequired && (controller.tracksShift || controller.shift?.trackingDeviceId == null),
      change: true,
      request: (takeover) => controller.requestChange(vehicle, takeover: takeover),
    );
    if (ok && context.mounted) showError(context, context.l10n.changeBusDone(vehicle.name));
    return ok;
  } finally {
    controller.startInProgress = false;
  }
}

/// Calls [request] (start_shift or change_shift_vehicle) until the shift
/// runs on [vehicle] or the person stops: the takeover question, the
/// shift-start checklists of [vehicle], a held start. A start ([attempt])
/// that finds no connection goes on from what is kept on the phone
/// ([_startWithoutSignal]).
Future<bool> _shiftRequestFlow(
  BuildContext context, {
  required ShiftController controller,
  required Vehicle vehicle,
  required TrackingPermissions permissions,
  required Future<StartShiftResult> Function(bool takeover) request,
  bool? needsPermissions,
  bool change = false,
  StartAttempt? attempt,
  String? plannedShiftId,
}) async {
  final l = context.l10n;
  if ((needsPermissions ?? vehicle.signInRequired) && !await ensureTrackingPermissions(context, permissions)) {
    if (context.mounted) showError(context, change ? l.permissionsNeededForChange : l.permissionsNeededForShift);
    return false;
  }
  var takeover = false;
  var answeredAgain = false;
  List<String>? lastRequired;
  // A few rounds at most: conflict → checklists → start.
  for (var round = 0; round < 5; round++) {
    if (!context.mounted) return false;
    final StartShiftResult r;
    try {
      r = await request(takeover);
    } on ShiftApiException catch (e) {
      if (!context.mounted) return false;
      if (attempt != null && e.unreachable) return _startWithoutSignal(context, controller: controller, vehicle: vehicle, attempt: attempt, plannedShiftId: plannedShiftId);
      showError(context, apiErrorText(l, e));
      return false;
    }
    if (!context.mounted) return r is ShiftStarted;
    switch (r) {
      case ShiftStarted():
        return true;
      case ShiftConflict(:final openShift, :final deviceInShift):
        if (openShift == null) {
          showError(context, l.errTryAgain);
          return false;
        }
        final yes = await showDialog<bool>(
          context: context,
          builder: (c) => AlertDialog(
            title: Text(c.l10n.takeoverTitle),
            content: Text(
              deviceInShift
                  ? c.l10n.takeoverPhoneBody(openShift.vehicleName, openShift.driverName == null ? c.l10n.someone : c.l10n.personName(openShift.driverName!), clockTime(c, openShift.startedAt))
                  : c.l10n.takeoverBody(openShift.vehicleName, openShift.driverName == null ? c.l10n.someone : c.l10n.personName(openShift.driverName!), clockTime(c, openShift.startedAt)),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(c, false), child: Text(c.l10n.cancelButton)),
              FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(c.l10n.takeoverButton)),
            ],
          ),
        );
        if (yes != true) return false;
        takeover = true;
      case ChecklistsRequired(:final checklistIds):
        if (lastRequired != null && _sameIds(lastRequired, checklistIds)) {
          // Sent but still required: the server did not count them.
          showError(context, l.errTryAgain);
          return false;
        }
        lastRequired = checklistIds;
        final List<Checklist> lists;
        try {
          lists = await controller.api.checklistsById(checklistIds);
        } on ShiftApiException catch (e) {
          if (!context.mounted) return false;
          if (attempt != null && e.unreachable) return _startWithoutSignal(context, controller: controller, vehicle: vehicle, attempt: attempt, plannedShiftId: plannedShiftId);
          showError(context, apiErrorText(l, e));
          return false;
        }
        final device = vehicle.signInRequired ? await controller.deviceId() : null;
        if (!context.mounted) return false;
        final outcome = await _startChecklists(context, controller: controller, vehicle: vehicle, lists: lists, device: device, attempt: attempt);
        if (outcome == ChecklistsOutcome.cancelled || outcome == ChecklistsOutcome.blockedNoted || !context.mounted) return false;
        if (outcome == ChecklistsOutcome.blocked) {
          await _showBlocked(context, change: change);
          return false;
        }
        if (attempt?.withoutSignal ?? false) {
          return _startWithoutSignal(context, controller: controller, vehicle: vehicle, attempt: attempt!, plannedShiftId: plannedShiftId);
        }
      case StartBlocked(:final recordIds):
        // An earlier failed check holds the start. A mistaken "No" on the
        // short alcohol check is cleared by answering again, so that is
        // offered only when every held record is one (once only here, so
        // this never loops). The hold counts on every vehicle; the answer
        // is offered only when this vehicle's check is the short one.
        final again = await controller.api.canAnswerAgain(recordIds);
        await controller.noteStartHeld(again: again);
        final short = answeredAgain || !again ? null : await _shortAlcoholCheck(controller, vehicle.id);
        if (!context.mounted) return false;
        if (!await _showBlocked(context, offerAnswerAgain: short != null, change: change) || short == null || !context.mounted) return false;
        answeredAgain = true;
        final device = vehicle.signInRequired ? await controller.deviceId() : null;
        if (!context.mounted) return false;
        final outcome = await _startChecklists(context, controller: controller, vehicle: vehicle, lists: [short], device: device, attempt: attempt);
        if (outcome != ChecklistsOutcome.passed || !context.mounted) return false;
        if (attempt?.withoutSignal ?? false) {
          return _startWithoutSignal(context, controller: controller, vehicle: vehicle, attempt: attempt!, plannedShiftId: plannedShiftId);
        }
    }
  }
  return false;
}

/// Runs the shift-start checklists [lists] of [vehicle]. For a start
/// ([attempt]) the answers may wait on the phone.
Future<ChecklistsOutcome> _startChecklists(
  BuildContext context, {
  required ShiftController controller,
  required Vehicle vehicle,
  required List<Checklist> lists,
  String? device,
  StartAttempt? attempt,
}) => runChecklists(
  context,
  api: controller.api,
  photos: controller.photos,
  checklists: lists,
  vehicleId: vehicle.id,
  deviceId: device,
  vehicleName: vehicle.name,
  driverName: _driverName(controller),
  clock: () => controller.now,
  submit: attempt == null
      ? null
      : (list, answers) => controller.submitStartChecklist(attempt, list, answers, vehicle: vehicle, deviceId: device),
);

/// Goes on with a start that found no connection (vehicle-app#220): the
/// start checks kept on the phone that were not answered yet, then the
/// drive starts here and is sent later. A failed check holds it as with
/// signal. When this phone never loaded the bus's checks, it does not start:
/// the alcohol check is not skipped unasked.
Future<bool> _startWithoutSignal(
  BuildContext context, {
  required ShiftController controller,
  required Vehicle vehicle,
  required StartAttempt attempt,
  String? plannedShiftId,
}) async {
  final kept = await controller.keptStartChecklists(vehicle);
  final held = await controller.startHeld();
  final device = vehicle.signInRequired ? await controller.deviceId() : null;
  if (!context.mounted) return false;
  if (kept == null) {
    showError(context, context.l10n.startNeedsSignal);
    return false;
  }
  attempt.withoutSignal = true;
  if (held != null) {
    final short = held ? kept.where((c) => c.alcoholKind == AlcoholCheckKind.short).firstOrNull : null;
    if (!await _showBlocked(context, offerAnswerAgain: short != null) || short == null || !context.mounted) return false;
    final outcome = await _startChecklists(context, controller: controller, vehicle: vehicle, lists: [short], device: device, attempt: attempt);
    if (outcome != ChecklistsOutcome.passed || !context.mounted) return false;
  }
  final left = [
    for (final c in kept)
      if (!attempt.answered.contains(c.id)) c,
  ];
  final outcome = await _startChecklists(context, controller: controller, vehicle: vehicle, lists: left, device: device, attempt: attempt);
  if (!context.mounted) return false;
  if (outcome == ChecklistsOutcome.blocked) await _showBlocked(context);
  if (outcome != ChecklistsOutcome.passed) return false;
  await controller.startWithoutSignal(attempt, vehicle, plannedShiftId: plannedShiftId);
  return true;
}

bool _sameIds(List<String> a, List<String> b) => a.length == b.length && a.toSet().containsAll(b);

/// Ends the shift: the shift-end checklists (driver only; the alcohol check
/// is the driver's), then `end_shift`. An assistant just leaves. Without
/// signal (vehicle-app#189) the checklists kept on the phone are used, and
/// the answers and the end wait in the outbox ([ShiftController.endShift]).
Future<void> endShiftFlow(BuildContext context, ShiftController controller) async {
  final l = context.l10n;
  final shift = controller.shift;
  if (shift == null) return;
  final driver = controller.crewRole == CrewRole.driver;
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(driver ? c.l10n.endShiftConfirmTitle : c.l10n.leaveShiftConfirmTitle),
      content: Text(
        !driver
            ? c.l10n.leaveShiftConfirmBody
            : controller.tracksShift && !carScreen
            ? c.l10n.endShiftConfirmBody
            : c.l10n.endShiftConfirmBodyNoTracking,
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: Text(c.l10n.cancelButton)),
        FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(driver ? c.l10n.endShiftButton : c.l10n.leaveShiftButton)),
      ],
    ),
  );
  if (ok != true || !context.mounted) return;
  try {
    if (driver && shift.vehicleId != null) {
      final lists = await _endChecklists(controller, shift.vehicleId!);
      final device = controller.tracksShift ? await controller.deviceId() : null;
      if (!context.mounted) return;
      if (lists.isNotEmpty) {
        final outcome = await runChecklists(
          context,
          api: controller.api,
          photos: controller.photos,
          checklists: lists,
          vehicleId: shift.vehicleId!,
          shiftId: shift.id,
          deviceId: device,
          vehicleName: shift.vehicleName,
          driverName: _driverName(controller),
          clock: () => controller.now,
          submit: (list, answers) =>
              controller.submitEndChecklist(list, answers, shiftId: shift.id, vehicleId: shift.vehicleId!, deviceId: device),
        );
        if (outcome == ChecklistsOutcome.cancelled || !context.mounted) return;
      }
    }
    await controller.endShift();
  } on ShiftApiException catch (e) {
    if (context.mounted) showError(context, apiErrorText(l, e));
  }
}

/// The shift-end checklists of [vehicleId]; without signal or session the ones kept on
/// the phone for this shift. None kept: the error stands (the end-of-shift
/// alcohol check is never skipped unasked).
Future<List<Checklist>> _endChecklists(ShiftController controller, String vehicleId) async {
  // The start is not sent yet, so there is most likely still no signal: no
  // waiting for the server.
  if (controller.startWaiting) {
    if (await controller.keptEndChecklists() case final kept?) return kept;
  }
  try {
    return await controller.api.checklistsFor(controller.setup.operatorId, vehicleId, ChecklistMoment.shiftEnd);
  } on ShiftApiException catch (e) {
    if (!e.mayWait) rethrow;
    return await controller.keptEndChecklists() ?? (throw e);
  }
}

/// The before-trip checklists of the shift's vehicle.
Future<void> beforeTripFlow(BuildContext context, ShiftController controller) async {
  final l = context.l10n;
  final shift = controller.shift;
  if (shift == null || shift.vehicleId == null) return;
  try {
    await controller.ensureStartSent();
    final lists = await controller.api.checklistsFor(controller.setup.operatorId, shift.vehicleId!, ChecklistMoment.beforeTrip);
    final device = controller.tracksShift ? await controller.deviceId() : null;
    if (!context.mounted) return;
    if (lists.isEmpty) {
      showError(context, l.noBeforeTripChecklists);
      return;
    }
    final outcome = await runChecklists(
      context,
      api: controller.api,
      photos: controller.photos,
      checklists: lists,
      vehicleId: shift.vehicleId!,
      shiftId: shift.id,
      deviceId: device,
      vehicleName: shift.vehicleName,
      driverName: _driverName(controller),
      clock: () => controller.now,
    );
    if (outcome == ChecklistsOutcome.passed && context.mounted) showError(context, l.checklistSent);
  } on ShiftApiException catch (e) {
    if (context.mounted) showError(context, apiErrorText(l, e));
  }
}

/// Opens the phone check (vehicle-app#18) for the current shift; nothing
/// when it is not offered (no engine address, no vehicle).
Future<void> openPhoneCheck(
  BuildContext context, {
  required ShiftController controller,
  required SystemCheckApi? api,
  required PhoneChecks? phone,
  TrackingPermissions permissions = const TrackingPermissions(),
  bool atStop = false,
}) async {
  final s = controller.shift;
  if (api == null || phone == null || s == null || s.vehicleId == null) return;
  // Run now: the automatic check after the start is not needed any more.
  controller.takeCheckPending();
  final runner = SystemCheckRunner(
    atStop: atStop,
    api: api,
    phone: phone,
    vehicleId: s.vehicleId!,
    shiftId: s.id,
    tracksShift: controller.tracksShift,
    recording: controller.recording?.isRecording,
    language: Localizations.localeOf(context).languageCode,
  );
  await Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => SystemCheckScreen(runner: runner, permissions: permissions, onPermissionsFixed: controller.retryTracking),
    ),
  );
  if (runner.state == CheckRunState.done) controller.checkFinished(runner.problems.isEmpty);
  runner.dispose();
}
