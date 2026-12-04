import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../ui/captcha_view.dart';
import '../ui/widgets.dart';
import 'captcha_host.dart';
import 'shift_api.dart';
import 'shift_texts.dart';

/// Sign-in for app store reviewers (server#64): address and password of the
/// review account. Reached in builds with the app review setup only: from
/// the quiet link at the bottom of the first screen ("For app store reviewers
/// only (not for drivers)", vehicle-app#81), and from the
/// sign-in screen's menu on a phone set up for the review operator. The
/// server refuses passwords for every other account. Crews sign in with the
/// email code.
///
/// Closes with `true` once signed in.
class ReviewSignInScreen extends StatefulWidget {
  const ReviewSignInScreen({
    super.key,
    required this.signIn,
    this.captchaSiteKey = turnstileSiteKey,
    this.captchaView = turnstileViewBuilder,
  });

  /// Signs in with address and password; throws [ShiftApiException].
  final Future<void> Function(String email, String password, {String? captchaToken}) signIn;

  /// The captcha before the sign-in (vehicle-app#92); tests pass a site key
  /// and a stand-in view.
  final String captchaSiteKey;
  final CaptchaViewBuilder captchaView;

  @override
  State<ReviewSignInScreen> createState() => _ReviewSignInScreenState();
}

class _ReviewSignInScreenState extends State<ReviewSignInScreen> with CaptchaHost {
  @override
  String get captchaSiteKey => widget.captchaSiteKey;

  @override
  CaptchaViewBuilder get captchaView => widget.captchaView;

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
      await withCaptcha((token) => widget.signIn(_email.text, _password.text, captchaToken: token));
      // Only this screen, and only while it is still shown.
      if (mounted) Navigator.of(context).pop(true);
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
    // No way back while signing in: the sign-in continues either way. While
    // the captcha waits nothing has been sent yet, so leaving is fine.
    return PopScope(
      canPop: !_busy || captchaWaiting,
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
              captchaSlot(context),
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
