import 'dart:async';

import 'package:flutter/services.dart' show MaxLengthEnforcement;
import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../road/road_controller.dart';
import '../shift/shift_api.dart';
import '../shift/shift_controller.dart';
import '../shift/shift_flows.dart' show showError;
import '../shift/shift_texts.dart';
import '../ui/widgets.dart';
import 'messages_models.dart';
import 'notices_page.dart' show MessageCard, messageTime;
import 'while_standing.dart';

Future<void> openNotes(BuildContext context, ShiftController controller, {RoadController? road}) async {
  final shift = controller.shift;
  if (controller.messages == null || shift == null || heldWhileDriving(controller, road)) return;
  await Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => WhileStanding(controller: controller, road: road, child: NotesPage(controller: controller, shiftId: shift.id)),
    ),
  );
}

/// A note to the office, saved with the shift, and the shift's notes so far
/// (vehicle-app#215). Without signal the note waits on the phone.
class NotesPage extends StatefulWidget {
  const NotesPage({super.key, required this.controller, required this.shiftId});

  final ShiftController controller;
  final String shiftId;

  /// As the server allows.
  static const maxLength = 1000;

  @override
  State<NotesPage> createState() => _NotesPageState();
}

class _NotesPageState extends State<NotesPage> {
  ShiftController get _c => widget.controller;
  late final _messages = _c.messages!;
  late final TextEditingController _text;
  late final String? _user = _messages.user;
  List<ShiftNote> _waiting = const [];
  bool _sending = false;

  /// The other notes could not be read now.
  bool _unread = false;

  @override
  void initState() {
    super.initState();
    _user;
    final draft = _messages.noteDraft;
    _text = TextEditingController(text: draft?.shiftId == widget.shiftId ? draft!.text : '');
    // From now on it is in the field; kept again when the page closes.
    _messages.noteDraft = null;
    _c.addListener(_readWaiting);
    unawaited(_readWaiting());
    unawaited(_load());
  }

  @override
  void dispose() {
    _c.removeListener(_readWaiting);
    _messages.closeNotes();
    // Closed because the bus drives: the text is there again at the next
    // stop. Not for another person.
    if (_messages.user == _user) {
      _messages.noteDraft = cleanNote(_text.text) == null ? null : (shiftId: widget.shiftId, text: _text.text);
    }
    _text.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final ok = await _messages.loadNotes(widget.shiftId);
    if (mounted) setState(() => _unread = !ok);
  }

  Future<void> _readWaiting() async {
    final waiting = await _c.waitingNotes(widget.shiftId);
    if (!mounted) return;
    final sent = waiting.length < _waiting.length;
    setState(() => _waiting = waiting);
    if (sent) unawaited(_load());
  }

  Future<void> _send() async {
    final body = cleanNote(_text.text);
    if (body == null || _sending) return;
    final l = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _sending = true);
    try {
      final there = await _c.sendNote(widget.shiftId, body);
      // The page may have closed meanwhile (the bus drives): no draft then.
      if (mounted) {
        _text.clear();
      } else if (_messages.user == _user) {
        _messages.noteDraft = null;
      }
      messenger.showSnackBar(SnackBar(content: Text(there ? l.noteSent : l.noteWaits)));
      if (mounted) {
        unawaited(_readWaiting());
        unawaited(_load());
      }
    } on ShiftApiException catch (e) {
      if (mounted) showError(context, apiErrorText(l, e));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l.noteTitle)),
      body: ListenableBuilder(
        listenable: _messages,
        builder: (context, _) {
          final there = {for (final n in _messages.notes) n.id};
          return ListView(
            padding: pagePadding,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                child: Text(l.noteWhoReads, style: theme.textTheme.bodyLarge),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: TextField(
                  key: const Key('note-text'),
                  controller: _text,
                  enabled: !_sending,
                  minLines: 3,
                  maxLines: 8,
                  maxLength: NotesPage.maxLength,
                  maxLengthEnforcement: MaxLengthEnforcement.truncateAfterCompositionEnds,
                  textCapitalization: TextCapitalization.sentences,
                  // The count only near the end.
                  buildCounter: (context, {required currentLength, required isFocused, required maxLength}) =>
                      currentLength < NotesPage.maxLength - 100 ? null : Text('$currentLength / $maxLength'),
                  decoration: InputDecoration(labelText: l.noteLabel, hintText: l.noteHint, alignLabelWithHint: true),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: ValueListenableBuilder(
                  valueListenable: _text,
                  builder: (context, value, _) => FilledButton(
                    key: const Key('note-send'),
                    onPressed: _sending || cleanNote(value.text) == null ? null : _send,
                    child: Text(l.noteSend),
                  ),
                ),
              ),
              if (_waiting.isNotEmpty || _messages.notes.isNotEmpty) SectionTitle(l.notesOfShift),
              for (final n in _waiting)
                if (!there.contains(n.id))
                  MessageCard(key: Key('note-${n.id}'), body: n.body, at: messageTime(context, n.at, _c.now), tags: [l.noteWaitingTag]),
              for (final n in _messages.notes)
                MessageCard(key: Key('note-${n.id}'), body: n.body, at: messageTime(context, n.at, _c.now)),
              if (_unread) Notice(text: l.notesNotLoaded, icon: Icons.cloud_off),
            ],
          );
        },
      ),
    );
  }
}
