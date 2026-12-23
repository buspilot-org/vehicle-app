import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../ui/captcha_view.dart';
import '../ui/widgets.dart';
import 'captcha_host.dart';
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
  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final c = widget.controller;
    final ended = c.endedElsewhere;
    return Scaffold(
      appBar: AppBar(title: BrandTitle(l.signInTitle), actions: widget.menu),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          if (ended != null) ...[
            EndedNotice(shift: ended, onDismiss: c.dismissEndedNotice, margin: EdgeInsets.zero),
            const SizedBox(height: 16),
          ],
          // Opened during the shift (vehicle-app#186): the way back first.
          if (c.shift != null) ...[
            Notice(text: l.signInDriveGoesOn, margin: EdgeInsets.zero),
            const SizedBox(height: 12),
            OutlinedButton(key: const Key('back-to-drive'), onPressed: c.backToShift, child: Text(l.signInBackToDrive)),
            const SizedBox(height: 20),
          ] else if (c.endWaitsForSignIn) ...[
            Notice(key: const Key('end-waits'), text: l.signInEndWaits, margin: EdgeInsets.zero),
            const SizedBox(height: 16),
          ],
          // No operator name before sign-in (vehicle-app#108): the operator's
          // record is not readable yet, and a name kept from the setup may be
          // out of date.
          // Keyed: the notice above may go away while a code is on its way.
          EmailCodeForm(key: const ValueKey('email-code'), sendCode: c.sendCode, verifyCode: c.verifyCode),
        ],
      ),
    );
  }
}

/// The address, then the code from the email (the sign-in screen, and the
/// first sign-in on a phone without a setup code).
class EmailCodeForm extends StatefulWidget {
  const EmailCodeForm({
    super.key,
    required this.sendCode,
    required this.verifyCode,
    this.captchaSiteKey = turnstileSiteKey,
    this.captchaView = turnstileViewBuilder,
  });

  final Future<void> Function(String email, {String? captchaToken}) sendCode;
  final Future<void> Function(String email, String code) verifyCode;

  /// The captcha before each code request (vehicle-app#92); tests pass a
  /// site key and a stand-in view.
  final String captchaSiteKey;
  final CaptchaViewBuilder captchaView;

  @override
  State<EmailCodeForm> createState() => _EmailCodeFormState();
}

class _EmailCodeFormState extends State<EmailCodeForm> with CaptchaHost {
  @override
  String get captchaSiteKey => widget.captchaSiteKey;

  @override
  CaptchaViewBuilder get captchaView => widget.captchaView;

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
  /// account; only a wait, a missing connection or the captcha is said
  /// (Supabase checks the captcha before it looks up the address).
  Future<void> _send() => _run(() async {
    try {
      await withCaptcha((token) => widget.sendCode(_email.text, captchaToken: token));
    } on ShiftApiException catch (e) {
      if (const {
        ShiftApiError.rateLimited,
        ShiftApiError.network,
        ShiftApiError.serverBusy,
        ShiftApiError.captchaFailed,
        ShiftApiError.captchaNotSetUp,
      }.contains(e.error)) {
        rethrow;
      }
    }
    if (mounted) setState(() => _codeSent = true);
  });

  Future<void> _verify() => _run(() => widget.verifyCode(_email.text, _code.text.replaceAll(RegExp(r'\s'), '')));

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(_codeSent ? l.signInCodeIntro(_email.text.trim()) : l.signInIntro, style: theme.textTheme.bodyLarge),
        const SizedBox(height: 20),
        if (!_codeSent) ...[
          TextField(
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            autocorrect: false,
            autofillHints: const [AutofillHints.email],
            style: theme.textTheme.titleMedium,
            decoration: InputDecoration(labelText: l.emailLabel),
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => !_busy && _emailPattern.hasMatch(_email.text.trim()) ? _send() : null,
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: !_busy && _emailPattern.hasMatch(_email.text.trim()) ? _send : null,
            child: Text(l.sendCodeButton),
          ),
          captchaSlot(context),
        ] else ...[
          TextField(
            controller: _code,
            keyboardType: TextInputType.number,
            autofillHints: const [AutofillHints.oneTimeCode],
            inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(10)],
            style: theme.textTheme.titleLarge?.copyWith(letterSpacing: 4),
            decoration: InputDecoration(labelText: l.codeLabel),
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
          const SizedBox(height: 12),
          Notice(text: _error!, tone: NoticeTone.attention, margin: EdgeInsets.zero),
        ],
      ],
    );
  }
}

/// "Your drive with Bus 2 ended automatically at 17:40."
class EndedNotice extends StatelessWidget {
  const EndedNotice({
    super.key,
    required this.shift,
    required this.onDismiss,
    this.margin = const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
  });

  final Shift shift;
  final VoidCallback onDismiss;
  final EdgeInsetsGeometry margin;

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
    return Notice(text: text, margin: margin, onDismiss: onDismiss, dismissTooltip: l.closeButton);
  }
}
