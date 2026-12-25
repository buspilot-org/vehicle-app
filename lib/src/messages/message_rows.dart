import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../road/road_controller.dart';
import '../shift/shift_controller.dart';
import '../ui/crew_menu.dart' show MenuDot;
import '../ui/widgets.dart';
import 'my_shifts_page.dart';
import 'notes_page.dart';
import 'notices_page.dart';
import 'while_standing.dart';

/// Notices from the office, the person's planned shifts and the note to the
/// office, on the shift screen.
class MessageRows extends StatelessWidget {
  const MessageRows({super.key, required this.controller, this.road});

  final ShiftController controller;
  final RoadController? road;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final held = heldWhileDriving(controller, road);
    final unread = controller.messages?.unread ?? 0;
    final changes = controller.messages?.shifts.changes ?? 0;
    return Card(
      child: Column(
        children: [
          ListTile(
            key: const Key('open-notices'),
            leading: const TintIcon(Icons.mail_outline),
            title: Text(l.noticesTitle),
            subtitle: Text(held ? l.roadMenuWhenStopped : (unread > 0 ? l.noticesNew(unread) : l.noticesHint)),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (unread > 0 && !held) ...[MenuDot(key: const Key('notices-dot'), label: l.noticeNew), const SizedBox(width: 8)],
                const Icon(Icons.chevron_right),
              ],
            ),
            enabled: !held,
            onTap: () => openNotices(context, controller, road: road),
          ),
          ListTile(
            key: const Key('open-my-shifts'),
            leading: const TintIcon(Icons.calendar_month),
            title: Text(l.myShiftsTitle),
            subtitle: Text(held ? l.roadMenuWhenStopped : (changes > 0 ? l.myShiftsChangedShort : l.myShiftsHint)),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (changes > 0 && !held) ...[MenuDot(key: const Key('my-shifts-dot'), label: l.noticeNew), const SizedBox(width: 8)],
                const Icon(Icons.chevron_right),
              ],
            ),
            enabled: !held,
            onTap: () => openMyShifts(context, controller, road: road),
          ),
          ListTile(
            key: const Key('open-notes'),
            leading: const TintIcon(Icons.edit_note),
            title: Text(l.noteTitle),
            subtitle: Text(held ? l.roadMenuWhenStopped : l.noteRowHint),
            trailing: const Icon(Icons.chevron_right),
            enabled: !held,
            onTap: () => openNotes(context, controller, road: road),
          ),
        ],
      ),
    );
  }
}

/// About notes to the office that are not there yet, or never will be.
List<Widget> noteNotices(AppLocalizations l, ShiftController c) => [
  // A drive started without signal (vehicle-app#220).
  if (c.startWaiting && !c.startRefused)
    Notice(key: const Key('start-waiting'), text: l.shiftStartWaiting, icon: Icons.cloud_upload_outlined),
  if (c.startRefused) Notice(key: const Key('start-refused'), text: l.shiftStartRefused, icon: Icons.save_outlined),
  if (c.startUndelivered)
    Notice(
      key: const Key('start-undelivered'),
      text: l.shiftStartUndelivered,
      onDismiss: c.dismissUndeliveredStart,
      dismissTooltip: l.closeButton,
    ),
  if (c.noteWaiting) Notice(key: const Key('note-waiting'), text: l.noteWaitingLater, icon: Icons.cloud_upload_outlined),
  if (c.noteUndelivered)
    Notice(
      key: const Key('note-undelivered'),
      text: l.noteUndelivered,
      onDismiss: c.dismissUndeliveredNote,
      dismissTooltip: l.closeButton,
    ),
];
