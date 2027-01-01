import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../onboarding/onboarding.dart' show showNoCodeHelp;
import '../shift/shift_texts.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';
import 'fixed_phone_payload.dart';
import 'fixed_phone_screen.dart';
import 'qr_scan_screen.dart';
import 'service_config.dart';
import 'setup_payload.dart';

/// First start (vehicle-app#82). With a service in the build: sign in with
/// email first (the operator comes from the person's staff roles); the QR
/// code from Office is the way for phones that several drivers share.
/// Without one: the QR code from Office, as before. Both: by hand, or as a
/// phone that stays in one bus (no sign-in: the bus's code from Office, or
/// typed in by the Buspilot team).
class SetupScreen extends StatelessWidget {
  const SetupScreen({
    super.key,
    required this.allowHttp,
    required this.service,
    required this.onSetUp,
    this.onFixed,
    this.onDedicated,
    this.onSignIn,
    this.onReviewSignIn,
    this.onBusScreen,
    this.busy = false,
    this.scan,
  });

  /// A sign-in or setup is starting: the sign-in buttons are off.
  final bool busy;

  final bool allowHttp;

  /// The service of this build (vehicle-app#161): codes for another service
  /// are refused. Null (a self-hosted build): every code is taken, and the
  /// confirmation shows where it connects.
  final ServiceConfig? service;
  final Future<void> Function(SetupPayload payload) onSetUp;

  /// The bus's code (a phone that stays in one bus) was scanned.
  /// Null: no phone that stays in one bus here (a car screen,
  /// vehicle-app#150); the section and the bus's code are not offered.
  final Future<void> Function(FixedPhonePayload payload)? onFixed;

  /// "Advanced": a phone that stays in one bus, typed in the settings.
  final Future<void> Function()? onDedicated;

  /// Opens the scanner; replaced in tests.
  final ScanCode? scan;

  /// "Sign in with email" (the main way); null when the build has no
  /// service: then the QR code is the main way.
  final Future<void> Function()? onSignIn;

  /// The quiet link at the bottom, "For app store reviewers only (not for
  /// drivers)" (vehicle-app#81, server#64): only in builds with the app
  /// review setup.
  final Future<void> Function()? onReviewSignIn;

  /// "Use as the bus screen" (vehicle-app#154): a tablet or car screen
  /// that stays in one bus, connected with the code from Office. Null in
  /// builds without a service.
  final Future<void> Function()? onBusScreen;

  Future<void> _scan(BuildContext context) async {
    final l = context.l10n;
    final text = await (scan ?? _openScanner)(context);
    if (text == null || !context.mounted) return;
    try {
      // The bus's code works here too: one step, no questions.
      final fixed = onFixed;
      if (fixed != null && FixedPhonePayload.isFixedCode(text)) {
        final payload = FixedPhonePayload.parse(text, allowHttp: allowHttp);
        checkPositionsForService(payload.positionsUrl, service);
        await fixed(payload);
        return;
      }
      final payload = SetupPayload.parse(text, allowHttp: allowHttp);
      checkSetupForService(payload, service);
      await confirmSetup(context, payload, onSetUp, showAddresses: service == null);
    } on SetupException catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(setupErrorText(l, e.error))));
    }
  }

  Future<void> _fixedPhone(BuildContext context) async {
    final choice = await Navigator.of(context).push<FixedPhoneChoice>(
      MaterialPageRoute(builder: (_) => FixedPhoneSetupScreen(allowHttp: allowHttp, service: service, scan: scan)),
    );
    if (choice == null || !context.mounted) return;
    switch (choice) {
      case FixedPhoneScanned(:final payload):
        await onFixed?.call(payload);
      case FixedPhoneUseSignIn(:final payload):
        await confirmSetup(context, payload, onSetUp, showAddresses: service == null);
      case FixedPhoneManual():
        await onDedicated?.call();
    }
  }

  static Future<String?> _openScanner(BuildContext context) => Navigator.of(context).push<String>(
    MaterialPageRoute(builder: (c) => QrScanScreen(title: c.l10n.setupScanTitle, hint: c.l10n.setupScanHint)),
  );

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(color: context.brand.textMuted);
    final signIn = busy ? null : onSignIn;
    final review = busy ? null : onReviewSignIn;
    final hasSignIn = onSignIn != null;
    final hasReview = onReviewSignIn != null;
    final scanButton = !hasSignIn
        ? FilledButton.icon(
            icon: const Icon(Icons.qr_code_scanner),
            label: Text(l.setupScanButton),
            onPressed: () => _scan(context),
          )
        : OutlinedButton.icon(
            key: const Key('setup-scan'),
            icon: const Icon(Icons.qr_code_scanner),
            label: Text(l.setupScanButton),
            onPressed: () => _scan(context),
          );
    final codeWays = [
      scanButton,
      const SizedBox(height: 4),
      TextButton(key: const Key('setup-no-code'), onPressed: () => showNoCodeHelp(context), child: Text(l.introNoCode)),
      const SizedBox(height: 8),
      OutlinedButton(
        onPressed: () => Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => ManualSetupScreen(allowHttp: allowHttp, service: service, onSetUp: onSetUp)),
        ),
        child: Text(l.setupManualButton),
      ),
    ];
    return Scaffold(
      appBar: AppBar(title: Text(l.setupTitle)),
      body: ListView(
        // Clear of the gesture bar: the review link is the last item.
        padding: EdgeInsets.fromLTRB(20, 8, 20, 32 + MediaQuery.paddingOf(context).bottom),
        children: [
          const Align(alignment: AlignmentDirectional.centerStart, child: BrandMark(size: 64)),
          const SizedBox(height: 16),
          if (hasSignIn) ...[
            Semantics(header: true, child: Text(l.startTitle, style: theme.textTheme.headlineSmall)),
            const SizedBox(height: 8),
            Text(l.startIntro, style: theme.textTheme.bodyLarge),
            const SizedBox(height: 24),
            FilledButton.icon(
              key: const Key('setup-sign-in'),
              icon: const Icon(Icons.mail_outline),
              label: Text(l.startSignInButton),
              onPressed: signIn,
            ),
            const SizedBox(height: 32),
            const Divider(),
            const SizedBox(height: 20),
            Text(l.startSharedTitle, style: theme.textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(l.startSharedBody, style: muted),
            const SizedBox(height: 12),
            ...codeWays,
          ] else ...[
            Semantics(header: true, child: Text(l.introConnectTitle, style: theme.textTheme.headlineSmall)),
            const SizedBox(height: 8),
            Text(l.setupIntro, style: theme.textTheme.bodyLarge),
            const SizedBox(height: 24),
            ...codeWays,
          ],
          if (onBusScreen != null) ...[
            const SizedBox(height: 32),
            const Divider(),
            const SizedBox(height: 20),
            Text(l.busScreenSetupSectionTitle, style: theme.textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(l.busScreenSetupSectionBody, style: muted),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              key: const Key('setup-bus-screen'),
              icon: const Icon(Icons.tablet_android),
              label: Text(l.busScreenSetupButton),
              onPressed: busy ? null : onBusScreen,
            ),
          ],
          if (onFixed != null) ...[
            const SizedBox(height: 32),
            const Divider(),
            const SizedBox(height: 20),
            Text(l.setupDedicatedTitle, style: theme.textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(l.setupDedicatedBody, style: muted),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                key: const Key('setup-dedicated'),
                onPressed: () => _fixedPhone(context),
                child: Text(l.setupDedicatedButton),
              ),
            ),
          ],
          // The app review entry (vehicle-app#81): only in builds with the
          // review setup, which are the store builds, so every driver sees it.
          // Quiet and last, and it says whom it is for.
          if (hasReview) ...[
            const SizedBox(height: 40),
            Center(
              child: TextButton(
                key: const Key('setup-app-review'),
                style: TextButton.styleFrom(
                  foregroundColor: context.brand.textMuted,
                  textStyle: theme.textTheme.bodySmall,
                  minimumSize: const Size(48, 48),
                ),
                onPressed: review,
                child: Text(l.appReviewLink, textAlign: TextAlign.center),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Asks before the setup is saved, with the phone kind (own or shelf).
/// [showAddresses] (builds without a service, vehicle-app#161): also where
/// the code connects, so a code from somewhere else can be noticed.
Future<void> confirmSetup(
  BuildContext context,
  SetupPayload payload,
  Future<void> Function(SetupPayload) onSetUp, {
  bool showAddresses = false,
}) async {
  var phone = payload.phone;
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) {
      final l = c.l10n;
      return StatefulBuilder(
        builder: (c, setState) => AlertDialog(
          title: Text(l.setupConfirmTitle),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(payload.operatorName == null ? l.setupConfirmBodyNoName : l.setupConfirmBody(payload.operatorName!)),
                if (showAddresses) ...[
                  const SizedBox(height: 12),
                  Text(
                    key: const Key('setup-confirm-addresses'),
                    l.setupConfirmAddresses(setupHosts(payload)),
                  ),
                ],
                const SizedBox(height: 16),
                RadioGroup<PhoneKind>(
                  groupValue: phone,
                  onChanged: (v) => setState(() => phone = v ?? phone),
                  child: Column(
                    children: [
                      RadioListTile<PhoneKind>(
                        contentPadding: EdgeInsets.zero,
                        value: PhoneKind.personal,
                        title: Text(l.phonePersonal),
                        subtitle: Text(l.phonePersonalBody),
                      ),
                      RadioListTile<PhoneKind>(
                        contentPadding: EdgeInsets.zero,
                        value: PhoneKind.shelf,
                        title: Text(l.phoneShelf),
                        subtitle: Text(l.phoneShelfBody),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: Text(l.cancelButton)),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(l.setupConfirmButton)),
          ],
        ),
      );
    },
  );
  if (ok == true) await onSetUp(payload.copyWith(phone: phone));
}

/// The same values as the QR code, typed in (fallback when there is no code
/// or no camera).
class ManualSetupScreen extends StatefulWidget {
  const ManualSetupScreen({super.key, required this.allowHttp, required this.service, required this.onSetUp});

  final bool allowHttp;

  /// The service of this build: values for another service are refused.
  final ServiceConfig? service;
  final Future<void> Function(SetupPayload payload) onSetUp;

  @override
  State<ManualSetupScreen> createState() => _ManualSetupScreenState();
}

class _ManualSetupScreenState extends State<ManualSetupScreen> {
  final _supabaseUrl = TextEditingController();
  final _supabaseKey = TextEditingController();
  final _traccarUrl = TextEditingController();
  final _operatorId = TextEditingController();
  SetupException? _error;

  @override
  void dispose() {
    for (final c in [_supabaseUrl, _supabaseKey, _traccarUrl, _operatorId]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    try {
      final p = SetupPayload.validated(
        supabaseUrl: _supabaseUrl.text,
        supabaseKey: _supabaseKey.text,
        traccarUrl: _traccarUrl.text,
        operatorId: _operatorId.text,
        allowHttp: widget.allowHttp,
      );
      checkSetupForService(p, widget.service);
      setState(() => _error = null);
      final nav = Navigator.of(context);
      await confirmSetup(context, p, (p) async {
        await widget.onSetUp(p);
        if (nav.mounted && nav.canPop()) nav.pop();
      }, showAddresses: widget.service == null);
    } on SetupException catch (e) {
      setState(() => _error = e);
    }
  }

  String? _errorFor(String field) {
    final e = _error;
    if (e == null || e.field != field) return null;
    // A typed address, not a code.
    return e.error == SetupError.otherService ? context.l10n.setupErrOtherAddress : setupErrorText(context.l10n, e.error);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    Widget field(TextEditingController c, String label, String key, {String? hint}) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: c,
        autocorrect: false,
        keyboardType: TextInputType.url,
        decoration: InputDecoration(labelText: label, hintText: hint, errorText: _errorFor(key), errorMaxLines: 3),
      ),
    );
    return Scaffold(
      appBar: AppBar(title: Text(l.setupManualTitle)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          Text(l.setupManualIntro, style: Theme.of(context).textTheme.bodyLarge),
          const SizedBox(height: 20),
          field(_supabaseUrl, l.setupSupabaseUrl, 'supabaseUrl', hint: 'https://xxxx.supabase.co'),
          field(_supabaseKey, l.setupSupabaseKey, 'supabaseKey', hint: 'sb_publishable_…'),
          field(_traccarUrl, l.setupTraccarUrl, 'traccarUrl', hint: 'https://engine.example.org/v1/positions'),
          field(_operatorId, l.setupOperatorId, 'operatorId'),
          FilledButton(onPressed: _save, child: Text(l.saveButton)),
        ],
      ),
    );
  }
}

/// The hosts a setup connects to, one per line: the Supabase project's,
/// then the engine's when it is another one (with the port when it is not
/// the usual one).
String setupHosts(SetupPayload payload) {
  String host(String url) {
    final o = originOf(url);
    return o.substring(o.indexOf('://') + 3);
  }

  final hosts = {host(payload.supabaseUrl), host(payload.traccarUrl)};
  return hosts.join('\n');
}
