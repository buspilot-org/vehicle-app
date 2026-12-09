import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../road/road_controller.dart';
import 'shift_api.dart';
import 'shift_controller.dart';
import 'shift_flows.dart' show showError;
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

/// "End this trip" (vehicle-app#125, server#237): before departure the trip
/// won't run, on the way it ends where the bus is. One confirmation that
/// says riders are told; the reason is optional. Nothing that hurries or
/// blames: the driver decides, safety first.
Future<void> endTripFlow(BuildContext context, ShiftController controller, RoadController road) async {
  final trip = road.trip;
  if (trip == null) return;
  final running = trip.active;
  // null: back; else end it, with the reason chosen (or none).
  final choice = await showDialog<({EndTripReason? reason})>(
    context: context,
    builder: (_) => _EndTripDialog(running: running),
  );
  if (choice == null || !context.mounted) return;
  final l = context.l10n;
  try {
    final status = await controller.endTripEarly(trip.id, reason: choice.reason?.wire);
    if (!context.mounted) return;
    showError(context, switch (status) {
      'cancelled' => l.endTripDoneCancelled,
      'completed' => l.endTripDoneCompleted,
      'already_ended' => l.endTripAlreadyEnded,
      _ => l.endTripDoneEnded,
    });
  } on ShiftApiException catch (e) {
    if (context.mounted) showError(context, e.error == ShiftApiError.notAllowed ? l.endTripNotAllowed : apiErrorText(l, e));
  }
  // The trip is over (or the engine says what it is now).
  await road.refresh();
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
