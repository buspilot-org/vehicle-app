import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../ui/widgets.dart';
import 'update_gate.dart';

/// "A new version is available" (vehicle-app#103): a calm line on the
/// screen before a shift, with a link to the store. Shows only when
/// [UpdateAvailable] above says so (below the newest build, not below the
/// minimum, no shift running); otherwise nothing. No pop-up, nothing to
/// hurry: the driver updates when it suits them.
class UpdateAvailableNotice extends StatefulWidget {
  const UpdateAvailableNotice({super.key});

  @override
  State<UpdateAvailableNotice> createState() => _UpdateAvailableNoticeState();
}

class _UpdateAvailableNoticeState extends State<UpdateAvailableNotice> {
  bool _notOpened = false;

  Future<void> _open(UpdateAvailable update) async {
    final ok = await update.openStore();
    if (mounted) setState(() => _notOpened = !ok);
  }

  @override
  Widget build(BuildContext context) {
    final update = UpdateAvailable.maybeOf(context);
    if (update == null || !update.available) return const SizedBox.shrink();
    final l = context.l10n;
    return Notice(
      key: const Key('update-available'),
      // Plain wording and the store's message in one line; the info tone, not
      // attention: nothing is wrong.
      text: _notOpened ? '${l.updateAvailableBody}\n${l.updateStoreNotOpened}' : l.updateAvailableBody,
      icon: Icons.system_update_outlined,
      action: l.updateAvailableButton,
      onAction: () => _open(update),
    );
  }
}
