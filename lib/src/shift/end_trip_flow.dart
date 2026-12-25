import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../road/road_controller.dart';
import 'shift_api.dart';
import 'shift_controller.dart';
import 'shift_models.dart' show CrewRole;
import 'shift_texts.dart';

/// Why the crew ends a trip early; the server's `trip_end_reason`.
enum EndTripReason {
  breakdown('breakdown'),
  accident('accident'),
  roadClosed('road_closed'),
  other('other');

  const EndTripReason(this.wire);

  final String wire;
}

/// With more positions than this still on the phone (about 40 s of driving),
/// a recording does not end yet.
const maxUnsentAtRecordingEnd = 20;

/// "End this trip" (vehicle-app#125, server#237): before departure the trip
/// won't run, on the way it ends where the bus is. One confirmation that
/// says riders are told; the reason is optional. Nothing that hurries or
/// blames: the driver decides, safety first.
Future<void> endTripFlow(BuildContext context, ShiftController controller, RoadController road) async {
  final trip = road.trip;
  if (trip == null) return;
  final running = trip.active;
  // The screen under the dialog may change meanwhile (a new trip shows the
  // road screen): messages go to the app's messenger, not to that screen.
  final messenger = ScaffoldMessenger.of(context);
  final l = context.l10n;
  // null: back; else end it, with the reason chosen (or none).
  // Nobody waits for a drive that records a route's line (vehicle-app#228).
  final recorded = controller.recording?.ofTrip(trip) != null;
  final choice = await showDialog<({EndTripReason? reason})>(
    context: context,
    builder: (_) => recorded ? _EndRecordingDialog(running: running) : _EndTripDialog(running: running),
  );
  if (choice == null) return;
  // The trip started, ended or changed while the dialog was open: what it
  // said no longer holds. Nothing is ended; the driver looks again.
  bool changed() {
    final now = road.trip;
    if (now != null && now.id == trip.id && now.active == running) return false;
    messenger.showSnackBar(SnackBar(content: Text(l.endTripChanged)));
    return true;
  }

  if (changed()) return;
  // Back in signal, the way driven without it goes out first: what comes
  // after the end may no longer count for the line.
  if (recorded && running && (await road.countPositions?.call().catchError((_) => null) ?? 0) > maxUnsentAtRecordingEnd) {
    if (!context.mounted) return;
    final anyway = await showDialog<bool>(context: context, builder: (_) => const _StillSendingDialog());
    if (anyway != true || changed()) return;
  }
  try {
    final status = await controller.endTripEarly(trip.id, reason: choice.reason?.wire);
    road.tripEnded(trip.id);
    final thanks = recorded && const {'ended', 'completed'}.contains(status);
    // The driver's shift screen says it (recordingNotices).
    if (!thanks || controller.crewRole != CrewRole.driver) {
      messenger.showSnackBar(SnackBar(content: Text(switch (status) {
        _ when thanks => l.recordThanks,
        'cancelled' when recorded => l.recordCancelled,
        'cancelled' => l.endTripDoneCancelled,
        'completed' => l.endTripDoneCompleted,
        'already_ended' => l.endTripAlreadyEnded,
        _ => l.endTripDoneEnded,
      })));
    }
  } on ShiftApiException catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(e.error == ShiftApiError.notAllowed ? l.endTripNotAllowed : apiErrorText(l, e))));
  }
  // The trip is over (or the engine says what it is now).
  await road.refresh();
}

class _StillSendingDialog extends StatelessWidget {
  const _StillSendingDialog();

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return AlertDialog(
      title: Text(l.recordSendingTitle),
      content: Text(l.recordSendingBody),
      actions: [
        TextButton(key: const Key('record-end-anyway'), onPressed: () => Navigator.pop(context, true), child: Text(l.recordSendingAnyway)),
        FilledButton(key: const Key('record-wait'), onPressed: () => Navigator.pop(context, false), child: Text(l.recordSendingWait)),
      ],
    );
  }
}

class _EndRecordingDialog extends StatelessWidget {
  const _EndRecordingDialog({required this.running});

  final bool running;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return AlertDialog(
      title: Text(running ? l.recordEndTitle : l.recordCancelTitle),
      content: Text(running ? l.recordEndBody : l.recordCancelBody),
      actions: [
        TextButton(key: const Key('end-trip-back'), onPressed: () => Navigator.pop(context), child: Text(l.endTripBack)),
        FilledButton(
          key: const Key('end-trip-confirm'),
          onPressed: () => Navigator.pop(context, (reason: null)),
          child: Text(running ? l.recordEnd : l.recordCancelConfirm),
        ),
      ],
    );
  }
}

class _EndTripDialog extends StatefulWidget {
  const _EndTripDialog({required this.running});

  final bool running;

  @override
  State<_EndTripDialog> createState() => _EndTripDialogState();
}

class _EndTripDialogState extends State<_EndTripDialog> {
  EndTripReason? _reason;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final labels = {
      EndTripReason.breakdown: l.endTripReasonBreakdown,
      EndTripReason.accident: l.endTripReasonAccident,
      EndTripReason.roadClosed: l.endTripReasonRoadClosed,
      EndTripReason.other: l.endTripReasonOther,
    };
    return AlertDialog(
      title: Text(widget.running ? l.endTripTitleActive : l.endTripTitlePlanned),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l.endTripBody, style: theme.textTheme.bodyLarge),
            const SizedBox(height: 16),
            Text(l.endTripReason, style: theme.textTheme.titleSmall),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final r in EndTripReason.values)
                  ChoiceChip(
                    key: Key('end-trip-reason-${r.wire}'),
                    label: Text(labels[r]!),
                    selected: _reason == r,
                    onSelected: (on) => setState(() => _reason = on ? r : null),
                  ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(key: const Key('end-trip-back'), onPressed: () => Navigator.pop(context), child: Text(l.endTripBack)),
        FilledButton(
          key: const Key('end-trip-confirm'),
          onPressed: () => Navigator.pop(context, (reason: _reason)),
          child: Text(widget.running ? l.endTripConfirmActive : l.endTripConfirmPlanned),
        ),
      ],
    );
  }
}
