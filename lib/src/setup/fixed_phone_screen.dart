import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../shift/shift_texts.dart';
import '../ui/theme.dart';
import 'fixed_phone_payload.dart';
import 'qr_scan_screen.dart';
import 'service_config.dart';
import 'setup_payload.dart';

/// Opens the scanner and pops with the text; replaced in tests.
typedef ScanCode = Future<String?> Function(BuildContext context);

/// How a scan for a phone that stays in one bus ended.
sealed class FixedPhoneChoice {
  const FixedPhoneChoice();
}

/// The bus's code: set the phone up with it.
class FixedPhoneScanned extends FixedPhoneChoice {
  const FixedPhoneScanned(this.payload);
  final FixedPhonePayload payload;
}

/// The operator's setup code, and the person chose to use the phone with
/// sign-in instead.
class FixedPhoneUseSignIn extends FixedPhoneChoice {
  const FixedPhoneUseSignIn(this.payload);
  final SetupPayload payload;
}

/// "Advanced": the Buspilot team types the address and ID in the settings.
class FixedPhoneManual extends FixedPhoneChoice {
  const FixedPhoneManual();
}

Future<String?> openFixedPhoneScanner(BuildContext context) => Navigator.of(context).push<String>(
  MaterialPageRoute(
    builder: (c) => QrScanScreen(title: c.l10n.fixedScanTitle, hint: c.l10n.fixedScanHint),
  ),
);

/// Scans the code of a phone that stays in one bus. Null when cancelled or
/// when the code was refused (the reason is shown). The operator's setup
/// code gets a friendly hint; with [offerSignIn] it can be used instead.
/// With the [service] of the build, codes for another service are refused
/// (vehicle-app#161).
Future<FixedPhoneChoice?> scanFixedPhoneCode(
  BuildContext context, {
  required bool allowHttp,
  required ServiceConfig? service,
  ScanCode? scan,
  bool offerSignIn = false,
}) async {
  final text = await (scan ?? openFixedPhoneScanner)(context);
  if (text == null || !context.mounted) return null;
  final l = context.l10n;
  try {
    final payload = FixedPhonePayload.parse(text, allowHttp: allowHttp);
    checkPositionsForService(payload.positionsUrl, service);
    return FixedPhoneScanned(payload);
  } on SetupException catch (e) {
    if (e.error != SetupError.shiftCode) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(setupErrorText(l, e.error))));
      return null;
    }
  }
  // A setup code for another service is refused here, before it is offered.
  final SetupPayload setup;
  try {
    setup = SetupPayload.parse(text, allowHttp: allowHttp);
    checkSetupForService(setup, service);
  } on SetupException catch (e) {
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(setupErrorText(l, e.error))));
    return null;
  }
  if (!context.mounted) return null;
  final useSignIn = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(c.l10n.fixedShiftCodeTitle),
      content: Text(c.l10n.fixedShiftCodeBody),
      actions: [
        if (offerSignIn) TextButton(onPressed: () => Navigator.pop(c, true), child: Text(c.l10n.fixedShiftCodeUseSignIn)),
        FilledButton(onPressed: () => Navigator.pop(c, false), child: Text(c.l10n.closeButton)),
      ],
    ),
  );
  if (useSignIn != true || !context.mounted) return null;
  return FixedPhoneUseSignIn(setup);
}

/// "Use without sign-in": scan the bus's code from Office. Typing the
/// address and ID is under "Advanced", for the Buspilot team. Pops with a
/// [FixedPhoneChoice], or null (back).
class FixedPhoneSetupScreen extends StatelessWidget {
  const FixedPhoneSetupScreen({super.key, required this.allowHttp, required this.service, this.scan});

  final bool allowHttp;

  /// The service of this build: codes for another one are refused.
  final ServiceConfig? service;
  final ScanCode? scan;

  Future<void> _scan(BuildContext context) async {
    final choice = await scanFixedPhoneCode(context, allowHttp: allowHttp, service: service, scan: scan, offerSignIn: true);
    if (choice != null && context.mounted) Navigator.of(context).pop(choice);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l.fixedTitle)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          Text(l.fixedIntro, style: theme.textTheme.bodyLarge),
          const SizedBox(height: 12),
          Text(l.fixedHowTo, style: theme.textTheme.bodyMedium?.copyWith(color: context.brand.textMuted)),
          const SizedBox(height: 24),
          FilledButton.icon(
            key: const Key('fixed-scan'),
            icon: const Icon(Icons.qr_code_scanner),
            label: Text(l.fixedScanButton),
            onPressed: () => _scan(context),
          ),
          const SizedBox(height: 32),
          ExpansionTile(
            key: const Key('fixed-advanced'),
            tilePadding: EdgeInsets.zero,
            childrenPadding: const EdgeInsets.only(bottom: 8),
            expandedCrossAxisAlignment: CrossAxisAlignment.start,
            title: Text(l.fixedAdvancedTitle),
            children: [
              Text(l.fixedAdvancedBody, style: theme.textTheme.bodyMedium?.copyWith(color: context.brand.textMuted)),
              const SizedBox(height: 8),
              OutlinedButton(
                key: const Key('fixed-manual'),
                onPressed: () => Navigator.of(context).pop(const FixedPhoneManual()),
                child: Text(l.fixedManualButton),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// "This phone is now the phone of 2号車", after the code was scanned.
/// [sending]: tracking already runs (it took the new settings), so there is
/// no start button to press.
Future<void> showFixedPhoneDone(BuildContext context, FixedPhonePayload payload, {bool sending = false}) => showDialog<void>(
  context: context,
  builder: (c) {
    final l = c.l10n;
    final name = payload.vehicleName;
    return AlertDialog(
      key: const Key('fixed-done'),
      icon: Icon(Icons.check_circle, color: c.brand.onTime, size: 40),
      title: Text(l.fixedDoneTitle),
      content: Text('${name == null ? l.fixedDoneBodyNoName : l.fixedDoneBody(name)}\n\n${sending ? l.fixedDoneSending : l.fixedDoneNext}'),
      actions: [FilledButton(onPressed: () => Navigator.pop(c), child: Text(l.okButton))],
    );
  },
);
