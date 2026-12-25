import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../car/car_screen.dart';
import '../l10n/l10n.dart';
import '../messages/while_standing.dart';
import '../road/road_controller.dart';
import '../ui/widgets.dart';
import 'shift_api.dart';
import 'shift_controller.dart';
import 'shift_flows.dart';
import 'shift_models.dart';
import 'shift_texts.dart';

/// The driver's rows about assistants on the shift screen
/// (buspilot-org/server#35): who rides along, and the code to join. Nothing
/// pops up when someone joins, and both open only while the bus stands
/// (ながら運転).
List<Widget> assistantRows(BuildContext context, ShiftController c, RoadController? road) {
  // Nobody can join a shift the server does not know yet.
  if (c.crewRole != CrewRole.driver || c.startWaiting) return const [];
  final l = context.l10n;
  final held = heldWhileDriving(c, road);
  final n = c.assistants.length;
  // Riders can see the bus's own screen: how many, no names.
  final shared = c.busScreen || carScreen;
  return [
    if (n > 0)
      ListTile(
        key: const Key('assistants'),
        leading: const TintIcon(Icons.people_outline),
        title: Text(l.assistantsCount(n)),
        subtitle: shared
            ? null
            : Text(held ? l.roadMenuWhenStopped : [for (final a in c.assistants) _nameOf(l, a)].join(l.assistantsSeparator)),
        trailing: shared ? null : const Icon(Icons.chevron_right),
        enabled: !held,
        onTap: shared ? null : () => openAssistants(context, c, road),
      ),
    ListTile(
      key: const Key('join-code'),
      leading: const TintIcon(Icons.qr_code),
      title: Text(l.joinCodeButton),
      subtitle: Text(held ? l.roadMenuWhenStopped : l.joinCodeHint),
      trailing: const Icon(Icons.chevron_right),
      enabled: !held,
      onTap: () => _showJoinCode(context, c, road),
    ),
  ];
}

/// The server refuses the driver only when the shift is no longer theirs: the
/// office ended it, or someone took over, and this phone has not heard yet.
String _driverErrorText(AppLocalizations l, ShiftController c, ShiftApiException e) {
  if (e.error != ShiftApiError.notAllowed) return apiErrorText(l, e);
  unawaited(c.checkShift());
  return l.joinShiftEnded;
}

String _nameOf(AppLocalizations l, ShiftAssistant a) => a.name == null ? l.shiftRoleAssistant : l.personName(a.name!);

/// Opens the list of assistants, while the bus stands.
Future<void> openAssistants(BuildContext context, ShiftController c, RoadController? road) async {
  if (!await standsStill(context, c, road) || !context.mounted) return;
  await Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => WhileStanding(controller: c, road: road, child: AssistantsPage(controller: c)),
    ),
  );
}

/// Who rides along; the driver can take someone off the shift.
class AssistantsPage extends StatelessWidget {
  const AssistantsPage({super.key, required this.controller});

  final ShiftController controller;

  Future<void> _remove(BuildContext context, ShiftAssistant a) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        scrollable: true,
        title: Text(c.l10n.assistantRemoveTitle(_nameOf(c.l10n, a))),
        content: Text(c.l10n.assistantRemoveBody),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(c.l10n.cancelButton)),
          FilledButton(key: const Key('assistant-remove-confirm'), onPressed: () => Navigator.pop(c, true), child: Text(c.l10n.assistantRemove)),
        ],
      ),
    );
    if (yes != true || !context.mounted) return;
    try {
      await controller.removeAssistant(a);
    } on ShiftApiException catch (e) {
      if (context.mounted) showError(context, _driverErrorText(context.l10n, controller, e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Scaffold(
      appBar: AppBar(title: Text(l.assistantsTitle)),
      body: ListenableBuilder(
        listenable: controller,
        builder: (context, _) => ListView(
          padding: pagePadding,
          children: [
            if (controller.assistants.isEmpty)
              Notice(text: l.assistantsNone)
            else
              Card(
                child: Column(
                  children: [
                    for (final a in controller.assistants)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                        // The button moves below the name when the line is
                        // short (large text); the name keeps its room.
                        child: SizedBox(
                          width: double.infinity,
                          child: Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 12,
                            children: [
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const TintIcon(Icons.person_outline),
                                  const SizedBox(width: 16),
                                  Flexible(child: Text(_nameOf(l, a), style: Theme.of(context).textTheme.titleMedium)),
                                ],
                              ),
                              TextButton(
                                key: Key('assistant-remove-${a.userId}'),
                                onPressed: () => _remove(context, a),
                                child: Text(l.assistantRemove, semanticsLabel: '${l.assistantRemove} ${_nameOf(l, a)}'),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

Future<void> _showJoinCode(BuildContext context, ShiftController c, RoadController? road) async {
  if (!await standsStill(context, c, road) || !context.mounted) return;
  await showDialog<void>(
    context: context,
    builder: (_) => WhileStanding(controller: c, road: road, child: _JoinCodeDialog(controller: c)),
  );
}

/// The code an assistant scans; read from the server, which makes a new one
/// after the driver took someone off the shift.
class _JoinCodeDialog extends StatefulWidget {
  const _JoinCodeDialog({required this.controller});

  final ShiftController controller;

  @override
  State<_JoinCodeDialog> createState() => _JoinCodeDialogState();
}

class _JoinCodeDialogState extends State<_JoinCodeDialog> {
  JoinCode? _code;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (_error != null) setState(() => _error = null);
    try {
      final code = await widget.controller.joinCode();
      if (!mounted) return;
      setState(() {
        _code = code;
        if (code == null) _error = context.l10n.joinShiftEnded;
      });
    } on ShiftApiException catch (e) {
      if (mounted) setState(() => _error = _driverErrorText(context.l10n, widget.controller, e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final code = _code, error = _error;
    return AlertDialog(
      title: Text(l.joinCodeTitle),
      content: SizedBox(
        width: 260,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (error != null)
                Text(error, style: Theme.of(context).textTheme.bodyLarge)
              else ...[
                // Dark on white for any scanner, whatever the theme.
                if (code != null)
                  ColoredBox(
                    color: Colors.white,
                    child: QrImageView(data: code.encode(), size: 240, padding: const EdgeInsets.all(12)),
                  )
                else
                  const SizedBox(height: 240, child: Center(child: CircularProgressIndicator())),
                const SizedBox(height: 12),
                Text(l.joinCodeBody, style: Theme.of(context).textTheme.bodyLarge),
              ],
            ],
          ),
        ),
      ),
      actions: [
        if (error != null) TextButton(onPressed: _load, child: Text(l.retryButton)),
        TextButton(onPressed: () => Navigator.pop(context), child: Text(l.closeButton)),
      ],
    );
  }
}
