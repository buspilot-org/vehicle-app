import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../setup/qr_scan_screen.dart';
import '../setup/setup_payload.dart' show PhoneKind;
import '../ui/captcha_view.dart';
import '../ui/widgets.dart';
import 'captcha_host.dart';
import 'shift_api.dart';
import 'shift_controller.dart';
import 'shift_models.dart';
import 'shift_texts.dart';
import 'staff_card.dart' show StaffCardApi;
import 'staff_card_sign_in.dart';
import 'staff_card_view.dart';

/// Staff sign-in with a one-time code by email (the same accounts as
/// Office; nobody can sign up here). On a registered shared phone
/// (vehicle-app#204) the staff card comes first, the email below it.
class SignInScreen extends StatefulWidget {
  const SignInScreen({super.key, required this.controller, required this.menu, this.cardApi, this.scanCard});

  final ShiftController controller;

  /// The app bar menu (set up again, settings, licences).
  final List<Widget> menu;

  /// The staff card sign-in; null: the email alone.
  final StaffCardApi? cardApi;

  /// Scans a card; replaced in tests.
  final Future<String?> Function(BuildContext context)? scanCard;

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

/// Scans a staff card, below [title].
Future<String?> scanStaffCard(BuildContext context, {required String title}) => Navigator.of(context).push<String>(
  MaterialPageRoute(builder: (c) => QrScanScreen(title: title, hint: c.l10n.cardScanHint, light: true)),
);

class _SignInScreenState extends State<SignInScreen> with WidgetsBindingObserver {
  /// Whether this phone is registered for cards; null while that is read.
  bool? _cards;
  PhoneKind? _kind;
  bool _scanning = false;

  /// The email form was opened below the card button.
  bool _email = false;

  late final StaffCardSignIn? _card = switch (widget.cardApi) {
    null => null,
    final api => StaffCardSignIn(
      api: api,
      phoneSecret: widget.controller.store.phoneSecret,
      open: widget.controller.signInWithCard,
      giveUp: (s) => widget.controller.api.giveUpSession(s.refreshToken),
      clock: () => widget.controller.now,
    )..addListener(_changed),
  };

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _readRegistered();
  }

  @override
  void didUpdateWidget(SignInScreen old) {
    super.didUpdateWidget(old);
    // Changed to personal in the menu: no cards from then on.
    if (_kind != widget.controller.setup.phone) _readRegistered();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _card?.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _card?.check();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  Future<void> _readRegistered() async {
    final kind = _kind = widget.controller.setup.phone;
    if (_card == null || kind != PhoneKind.shelf) {
      _cards = false;
      return;
    }
    final registered = await widget.controller.store.phoneSecret() != null;
    if (mounted && _kind == kind) setState(() => _cards = registered);
  }

  Future<void> _scan() async {
    final card = _card;
    if (_scanning || card == null) return;
    _scanning = true;
    card.clearNote();
    final String? text;
    try {
      final scan = widget.scanCard;
      text = scan != null ? await scan(context) : await scanStaffCard(context, title: context.l10n.cardSignIn);
    } finally {
      _scanning = false;
    }
    if (mounted && text != null) await card.scanned(text);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final c = widget.controller;
    final card = _card;
    if (card != null && card.step != CardStep.start) {
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) card.cancel();
        },
        child: Scaffold(
          appBar: AppBar(title: Text(l.cardSignIn)),
          body: ListView(padding: const EdgeInsets.fromLTRB(20, 16, 20, 32), children: [StaffCardSteps(signIn: card)]),
        ),
      );
    }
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
          ] else if (c.noteWaitsForSignIn) ...[
            Notice(key: const Key('note-waits'), text: l.signInNoteWaits, margin: EdgeInsets.zero),
            const SizedBox(height: 16),
          ],
          if (c.signedOutIdle && card?.note == null) ...[
            Notice(key: const Key('signed-out-idle'), text: l.signedOutIdle, margin: EdgeInsets.zero),
            const SizedBox(height: 16),
          ],
          if (card != null && _cards == true) ...[
            if (card.note != null) ...[CardNoteView(card), const SizedBox(height: 16)],
            FilledButton.icon(
              key: const Key('card-sign-in'),
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(96), textStyle: Theme.of(context).textTheme.titleLarge),
              onPressed: _scan,
              icon: const Icon(Icons.badge_outlined, size: 32),
              label: Text(l.cardSignIn),
            ),
            const SizedBox(height: 24),
            if (!_email) OutlinedButton(key: const Key('email-sign-in'), onPressed: () => setState(() => _email = true), child: Text(l.emailSignIn)),
          ],
          // No operator name before sign-in (vehicle-app#108): the operator's
          // record is not readable yet, and a name kept from the setup may be
          // out of date.
          // Keyed: the notice above may go away while a code is on its way.
          if (_cards == false || (_cards == true && _email))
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
    // Still running, without this person: the driver took them off
    // (server#35), or they left on another phone.
    final text = switch (s.endedHow) {
      _ when s.endedAt == null => l.shiftNoLongerOn(s.vehicleName),
      EndedHow.automatic => l.shiftEndedAutomatically(s.vehicleName, at),
      EndedHow.takeover => l.shiftEndedTakeover(s.vehicleName, at),
      _ => l.shiftEndedElsewhere(s.vehicleName, at),
    };
    return Notice(text: text, margin: margin, onDismiss: onDismiss, dismissTooltip: l.closeButton);
  }
}
