import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import 'shift_api.dart';
import 'shift_controller.dart';
import 'shift_models.dart';
import 'shift_texts.dart';

/// Same limit as the server (`set_staff_display_name`).
const nameMaxLength = 60;

/// Asks for or changes the person's own name (server#202: each person sets
/// their own name; the office no longer names its staff). [ask]: the
/// question before a check-in, with "Later" (always fine, never blocks the
/// shift); otherwise the menu's "Your name". Prefilled with the person's own
/// name, else the name the office suggested when inviting them. Saves through
/// [controller]; returns true when a name was saved.
Future<bool> showNameDialog(BuildContext context, {required ShiftController controller, required bool ask}) async {
  final saved = await showDialog<bool>(
    context: context,
    builder: (_) => _NameDialog(controller: controller, ask: ask),
  );
  return saved ?? false;
}

class _NameDialog extends StatefulWidget {
  const _NameDialog({required this.controller, required this.ask});

  final ShiftController controller;
  final bool ask;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final TextEditingController _text = TextEditingController(text: widget.controller.ownName ?? widget.controller.staff?.givenName ?? '');
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  String get _clean => _text.text.replaceAll(RegExp(r'\s+'), ' ').trim();
  // Code points, as the server counts (char_length).
  bool get _tooLong => _clean.runes.length > nameMaxLength;

  // An empty name is "Later" or "Cancel", not a save.
  bool get _canSave => !_saving && !_tooLong && _clean.isNotEmpty;

  Future<void> _save() async {
    if (!_canSave) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.controller.saveOwnName(cleanName(_clean));
      if (mounted) Navigator.of(context).pop(true);
    } on ShiftApiException catch (e) {
      if (!mounted) return;
      final l = context.l10n;
      setState(() {
        _saving = false;
        _error = switch (e.error) {
          ShiftApiError.network || ShiftApiError.serverBusy => l.nameSaveFailed,
          ShiftApiError.refused => l.nameRefused,
          _ => apiErrorText(l, e),
        };
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = context.l10n.nameSaveFailed;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return AlertDialog(
      title: Text(widget.ask ? l.nameAskTitle : l.myNameMenu),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(widget.ask ? l.nameAskBody : l.nameEditBody),
          const SizedBox(height: 16),
          TextField(
            key: const Key('own-name-field'),
            controller: _text,
            autofocus: true,
            enabled: !_saving,
            textInputAction: TextInputAction.done,
            autofillHints: const [AutofillHints.name],
            decoration: InputDecoration(labelText: l.nameField, hintText: l.nameHint, errorText: _tooLong ? l.nameTooLong : _error, errorMaxLines: 3),
            onChanged: (_) => setState(() => _error = null),
            onSubmitted: (_) => _save(),
          ),
        ],
      ),
      actionsOverflowDirection: VerticalDirection.up,
      actions: [
        TextButton(
          key: const Key('own-name-later'),
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
          child: Text(widget.ask ? l.nameLater : l.cancelButton),
        ),
        FilledButton(key: const Key('own-name-save'), onPressed: _canSave ? _save : null, child: Text(l.saveButton)),
      ],
    );
  }
}
