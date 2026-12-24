import 'dart:async' show unawaited;

import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../road/road_controller.dart';
import '../shift/shift_api.dart';
import '../shift/shift_controller.dart';
import '../shift/shift_texts.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';
import 'messages_models.dart';
import 'while_standing.dart';

/// "Tell riders about a delay" on the shift screen (vehicle-app#214): the
/// way in, then what riders were told, with the way back. The driver uses it
/// at stops, an assistant at any time.
class LateMessageCard extends StatefulWidget {
  const LateMessageCard({super.key, required this.controller, required this.road});

  final ShiftController controller;
  final RoadController road;

  @override
  State<LateMessageCard> createState() => _LateMessageCardState();
}

class _LateMessageCardState extends State<LateMessageCard> {
  bool _takingBack = false;

  Future<void> _takeBack(LateMessage m) async {
    if (_takingBack) return;
    final l = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    // Not while the bus drives: the card shows what is true at the next stop.
    void say(String text) {
      if (!heldWhileDriving(widget.controller, widget.road)) messenger.showSnackBar(SnackBar(content: Text(text)));
    }

    setState(() => _takingBack = true);
    try {
      final status = await widget.controller.messages!.withdrawLate(m);
      say(status == 'not_sent' ? l.lateNotSent : l.lateWithdrawn);
    } on ShiftApiException catch (e) {
      say(apiErrorText(l, e));
    } finally {
      if (mounted) setState(() => _takingBack = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final messages = widget.controller.messages;
    if (messages == null) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: Listenable.merge([messages, widget.controller, widget.road]),
      builder: (context, _) {
        final l = context.l10n;
        final trip = widget.road.trip;
        final m = messages.late?.tripId == trip?.id ? messages.late : null;
        final held = heldWhileDriving(widget.controller, widget.road);
        final problem = held ? null : messages.lateProblem;
        if (trip == null || trip.over || (!messages.lateOn && m == null && problem == null)) return const SizedBox.shrink();
        final minutes = m?.minutes ?? 0;
        return Card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (messages.lateOn)
                ListTile(
                  key: const Key('tell-riders'),
                  leading: const TintIcon(Icons.campaign_outlined),
                  title: Text(l.lateButton),
                  subtitle: Text(held ? l.roadMenuWhenStopped : l.lateHint),
                  trailing: const Icon(Icons.chevron_right),
                  enabled: !held,
                  onTap: () => unawaited(tellRidersFlow(context, widget.controller, widget.road)),
                ),
              if (m != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                  child: Notice(
                    key: Key(switch (m.state) {
                      LateState.waiting => 'late-waits',
                      LateState.out => 'late-out',
                      LateState.notSent => 'late-not-sent',
                    }),
                    margin: EdgeInsets.zero,
                    icon: switch (m.state) {
                      LateState.waiting => Icons.schedule_send_outlined,
                      LateState.out => Icons.check_circle_outline,
                      LateState.notSent => Icons.info_outline,
                    },
                    text: switch (m.state) {
                      LateState.waiting => l.lateWaits(minutes),
                      LateState.out => l.lateOut(clockTime(context, m.at), minutes),
                      LateState.notSent => l.lateNotSent,
                    },
                    action: held
                        ? null
                        : switch (m.state) {
                            LateState.waiting => l.lateUndo,
                            LateState.out => l.lateWithdraw,
                            LateState.notSent => null,
                          },
                    onAction: _takingBack ? null : () => _takeBack(m),
                  ),
                ),
              if (problem != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                  child: Notice(
                    key: const Key('late-problem'),
                    margin: EdgeInsets.zero,
                    text: switch (problem) {
                      LateProblem.noAnswer => l.lateNoAnswer,
                      LateProblem.notSent => l.lateNotSent,
                      LateProblem.switchedOff => l.lateSwitchedOff,
                    },
                    onDismiss: () => messages.sayLate(trip.id, null),
                    dismissTooltip: l.closeButton,
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

/// Minutes, reason, what riders read, send.
Future<void> tellRidersFlow(BuildContext context, ShiftController controller, RoadController road) async {
  final trip = road.trip;
  if (trip == null || controller.messages == null || !await standsStill(context, controller, road) || !context.mounted) return;
  await showDialog<void>(
    context: context,
    builder: (_) => WhileStanding(controller: controller, road: road, child: _LateDialog(controller: controller, road: road, tripId: trip.id)),
  );
}

class _LateDialog extends StatefulWidget {
  const _LateDialog({required this.controller, required this.road, required this.tripId});

  final ShiftController controller;
  final RoadController road;
  final String tripId;

  @override
  State<_LateDialog> createState() => _LateDialogState();
}

class _LateDialogState extends State<_LateDialog> {
  static const _choices = [5, 10, 15, 20, 30, 45, 60];

  int? _minutes;
  LateReason? _reason;
  bool _sending = false;
  String? _error;

  Future<void> _send() async {
    final l = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final messages = widget.controller.messages!;
    // The dialog may close before the answer (the bus drives): then the card
    // says it at the next stop, and nothing pops up.
    bool open() => mounted && (ModalRoute.of(context)?.isCurrent ?? false);
    // Another trip meanwhile: what was chosen was about this one.
    if (widget.road.trip?.id != widget.tripId) {
      navigator.pop();
      messenger.showSnackBar(SnackBar(content: Text(l.endTripChanged)));
      return;
    }
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      final status = await messages.sendLate(widget.tripId, _minutes!, _reason!);
      if (!open()) {
        final problem = switch (status) {
          LateStatus.takenBack || LateStatus.notSent => LateProblem.notSent,
          LateStatus.switchedOff => LateProblem.switchedOff,
          LateStatus.sent || LateStatus.alreadySent || LateStatus.tripOver => null,
        };
        if (problem != null) messages.sayLate(widget.tripId, problem);
        return;
      }
      final said = switch (status) {
        LateStatus.sent || LateStatus.alreadySent => null,
        LateStatus.takenBack || LateStatus.notSent => l.lateNotSent,
        LateStatus.switchedOff => l.lateSwitchedOff,
        LateStatus.tripOver => l.endTripAlreadyEnded,
      };
      if (said != null) messenger.showSnackBar(SnackBar(content: Text(said)));
      navigator.pop();
    } on ShiftApiException catch (e) {
      // The choice stays: pressing Send again sends it once.
      if (open()) {
        setState(() => _error = apiErrorText(l, e));
      } else {
        messages.sayLate(widget.tripId, LateProblem.noAnswer);
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final labels = {
      LateReason.traffic: l.lateReasonTraffic,
      LateReason.weather: l.lateReasonWeather,
      LateReason.roadClosed: l.endTripReasonRoadClosed,
      LateReason.manyRiders: l.lateReasonManyRiders,
      LateReason.other: l.lateReasonOther,
    };
    final minutes = _minutes;
    final reason = _reason;
    final preview = minutes == null || reason == null ? null : lateMessageText(minutes, reason);
    final dialog = AlertDialog(
      title: Text(l.lateButton),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l.lateMinutes, style: theme.textTheme.titleSmall),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final m in _choices)
                  ChoiceChip(
                    key: Key('late-minutes-$m'),
                    label: Text(l.lateMinutesChoice(m)),
                    selected: minutes == m,
                    onSelected: _sending ? null : (_) => setState(() => _minutes = m),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            Text(l.lateReason, style: theme.textTheme.titleSmall),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final r in LateReason.values)
                  ChoiceChip(
                    key: Key('late-reason-${r.wire}'),
                    label: Text(labels[r]!),
                    selected: reason == r,
                    onSelected: _sending ? null : (_) => setState(() => _reason = r),
                  ),
              ],
            ),
            if (preview != null) ...[
              const SizedBox(height: 16),
              Text(l.latePreview, style: theme.textTheme.titleSmall),
              const SizedBox(height: 8),
              Text(preview.ja, key: const Key('late-preview-ja'), locale: const Locale('ja'), style: theme.textTheme.bodyLarge),
              const SizedBox(height: 8),
              Text(preview.en, key: const Key('late-preview-en'), locale: const Locale('en'), style: theme.textTheme.bodyLarge),
              const SizedBox(height: 8),
              Text(l.lateUndoHint, style: theme.textTheme.bodyMedium?.copyWith(color: context.brand.textMuted)),
            ],
            if (_error != null) Notice(text: _error!, tone: NoticeTone.attention, margin: const EdgeInsets.only(top: 16)),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: _sending ? null : () => Navigator.pop(context), child: Text(l.endTripBack)),
        FilledButton(key: const Key('late-send'), onPressed: _sending || preview == null ? null : _send, child: Text(l.lateSend)),
      ],
    );
    // Not closed by a tap beside it while the answer is on its way.
    return PopScope(canPop: !_sending, child: dialog);
  }
}
