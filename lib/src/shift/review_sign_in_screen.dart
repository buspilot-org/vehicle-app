import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../ui/widgets.dart';
import 'shift_api.dart';
import 'shift_controller.dart';
import 'shift_texts.dart';

/// Sign-in for app store reviewers (server#64): address and password of the
/// review account. Reached only from the sign-in screen's menu on a phone set
/// up with the app review setup; the server refuses passwords for every other
/// account. Crews sign in with the email code.
class ReviewSignInScreen extends StatefulWidget {
  const ReviewSignInScreen({super.key, required this.controller});

  final ShiftController controller;

  @override
  State<ReviewSignInScreen> createState() => _ReviewSignInScreenState();
}

class _ReviewSignInScreenState extends State<ReviewSignInScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  bool get _ready => !_busy && _email.text.trim().isNotEmpty && _password.text.isNotEmpty;

  Future<void> _signIn() async {
    if (!_ready) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.controller.signInWithPassword(_email.text, _password.text);
      // Only this screen, and only while it is still shown.
      if (mounted) Navigator.of(context).pop();
    } on ShiftApiException catch (e) {
      if (!mounted) return;
      final l = context.l10n;
      setState(
        () => _error = switch (e.error) {
          ShiftApiError.invalidCode => l.appReviewWrong,
          ShiftApiError.rateLimited => l.appReviewRateLimited,
          _ => apiErrorText(l, e),
        },
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    // No way back while signing in: the sign-in continues either way.
    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        appBar: AppBar(title: Text(l.appReviewMenu)),
        body: AutofillGroup(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
            children: [
              Text(l.appReviewIntro, style: theme.textTheme.bodyLarge),
              const SizedBox(height: 20),
              TextField(
                key: const Key('review-email'),
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                autocorrect: false,
                autofillHints: const [AutofillHints.email],
                textInputAction: TextInputAction.next,
                decoration: InputDecoration(labelText: l.emailLabel),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('review-password'),
                controller: _password,
                obscureText: true,
                autocorrect: false,
                enableSuggestions: false,
                autofillHints: const [AutofillHints.password],
                decoration: InputDecoration(labelText: l.passwordLabel),
                onChanged: (_) => setState(() {}),
                onSubmitted: (_) => _signIn(),
              ),
              const SizedBox(height: 16),
              FilledButton(onPressed: _ready ? _signIn : null, child: Text(l.signInButton)),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Notice(text: _error!, tone: NoticeTone.attention, margin: EdgeInsets.zero),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
