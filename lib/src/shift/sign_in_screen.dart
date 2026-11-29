import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import 'shift_api.dart';
import 'shift_controller.dart';
import 'shift_models.dart';
import 'shift_texts.dart';

/// Staff sign-in with a one-time code by email (the same accounts as
/// Office; nobody can sign up here).
class SignInScreen extends StatefulWidget {
  const SignInScreen({super.key, required this.controller, required this.menu});

  final ShiftController controller;

  /// The app bar menu (set up again, settings, licences).
  final List<Widget> menu;

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  final _email = TextEditingController();
  final _code = TextEditingController();
  bool _codeSent = false;
  bool _busy = false;
  String? _error;

  static final _emailPattern = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');

  @override
  void dispose() {
    _email.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() f) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await f();
    } on ShiftApiException catch (e) {
      if (mounted) setState(() => _error = apiErrorText(context.l10n, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Like Office: the same next step whether or not the address has an
  /// account; only a wait or a missing connection is said.
  Future<void> _send() => _run(() async {
    try {
      await widget.controller.sendCode(_email.text);
    } on ShiftApiException catch (e) {
      if (e.error == ShiftApiError.rateLimited || e.error == ShiftApiError.network) rethrow;
    }
    if (mounted) setState(() => _codeSent = true);
  });

  Future<void> _verify() => _run(() => widget.controller.verifyCode(_email.text, _code.text.replaceAll(RegExp(r'\s'), '')));

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final c = widget.controller;
    final ended = c.endedElsewhere;
    return Scaffold(
      appBar: AppBar(title: Text(l.signInTitle), actions: widget.menu),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (ended != null) ...[
            EndedNotice(shift: ended, onDismiss: c.dismissEndedNotice),
            const SizedBox(height: 16),
          ],
          if (c.setup.operatorName != null) Text(c.setup.operatorName!, style: theme.textTheme.titleLarge),
          Text(_codeSent ? l.signInCodeIntro(_email.text.trim()) : l.signInIntro),
          const SizedBox(height: 16),
          if (!_codeSent) ...[
            TextField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              autocorrect: false,
              autofillHints: const [AutofillHints.email],
              decoration: InputDecoration(border: const OutlineInputBorder(), labelText: l.emailLabel),
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => _emailPattern.hasMatch(_email.text.trim()) ? _send() : null,
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: !_busy && _emailPattern.hasMatch(_email.text.trim()) ? _send : null,
              child: Text(l.sendCodeButton),
            ),
          ] else ...[
            TextField(
              controller: _code,
              keyboardType: TextInputType.number,
              autofillHints: const [AutofillHints.oneTimeCode],
              inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(10)],
              decoration: InputDecoration(border: const OutlineInputBorder(), labelText: l.codeLabel),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: !_busy && _code.text.length >= 6 ? _verify : null,
              child: Text(l.signInButton),
            ),
            TextButton(
              onPressed: _busy
                  ? null
                  : () => setState(() {
                      _codeSent = false;
                      _code.clear();
                    }),
              child: Text(l.otherEmailButton),
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(_error!),
          ],
        ],
      ),
    );
  }
}

/// "Your shift on Bus 2 ended automatically at 17:40."
class EndedNotice extends StatelessWidget {
  const EndedNotice({super.key, required this.shift, required this.onDismiss});

  final Shift shift;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final s = shift;
    final at = s.endedAt == null ? '' : clockTime(context, s.endedAt!);
    final text = switch (s.endedHow) {
      EndedHow.automatic => l.shiftEndedAutomatically(s.vehicleName, at),
      EndedHow.takeover => l.shiftEndedTakeover(s.vehicleName, at),
      _ => l.shiftEndedElsewhere(s.vehicleName, at),
    };
    return Card(
      color: Theme.of(context).colorScheme.primaryContainer,
      child: ListTile(
        leading: const Icon(Icons.info_outline),
        title: Text(text),
        trailing: IconButton(tooltip: l.closeButton, icon: const Icon(Icons.close), onPressed: onDismiss),
      ),
    );
  }
}
