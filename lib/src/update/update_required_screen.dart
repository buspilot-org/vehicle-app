import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/l10n.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';

/// The app's listing in the Play Store.
const playListingId = 'org.buspilot.vehicle';

/// Opens the Play Store at this app (the Play app, else the web listing).
/// Returns false if neither opened.
Future<bool> openPlayListing() async {
  for (final url in ['market://details?id=$playListingId', 'https://play.google.com/store/apps/details?id=$playListingId']) {
    try {
      if (await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication)) return true;
    } catch (_) {
      // Try the next one.
    }
  }
  return false;
}

/// "Please update the app" (vehicle-app#101): this build is below the
/// server's minimum. Never shown during a running shift (AppHome waits until
/// the shift has ended).
class UpdateRequiredScreen extends StatefulWidget {
  const UpdateRequiredScreen({super.key, this.openStore = openPlayListing});

  /// Opens the store listing; false if it did not open.
  final Future<bool> Function() openStore;

  @override
  State<UpdateRequiredScreen> createState() => _UpdateRequiredScreenState();
}

class _UpdateRequiredScreenState extends State<UpdateRequiredScreen> {
  bool _notOpened = false;

  Future<void> _open() async {
    final ok = await widget.openStore();
    if (mounted) setState(() => _notOpened = !ok);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: BrandTitle(l10n.appTitle)),
      body: ListView(
        padding: pagePadding,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Text(l10n.updateRequiredTitle, style: text.headlineSmall),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text(l10n.updateRequiredBody, style: text.bodyLarge),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: FilledButton(onPressed: _open, child: Text(l10n.updateRequiredButton)),
          ),
          if (_notOpened) Notice(text: l10n.updateStoreNotOpened, tone: NoticeTone.attention),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: Text(l10n.updateRequiredHelp, style: text.bodyMedium?.copyWith(color: context.brand.textMuted)),
          ),
        ],
      ),
    );
  }
}
