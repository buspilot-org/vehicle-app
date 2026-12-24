import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../ui/widgets.dart';
import 'shift_controller.dart';
import 'sign_in_screen.dart' show scanStaffCard;
import 'staff_card.dart' show StaffCardApi;
import 'staff_card_sign_in.dart';
import 'staff_card_view.dart';

/// "Change your PIN" in the menu of a registered shared phone
/// (vehicle-app#205), for the driver signed in, before a drive.
class ChangePinScreen extends StatefulWidget {
  const ChangePinScreen({super.key, required this.controller, required this.cardApi, this.scanCard});

  final ShiftController controller;
  final StaffCardApi cardApi;

  /// Scans a card; replaced in tests.
  final Future<String?> Function(BuildContext context)? scanCard;

  @override
  State<ChangePinScreen> createState() => _ChangePinScreenState();
}

class _ChangePinScreenState extends State<ChangePinScreen> with WidgetsBindingObserver {
  bool _scanning = false;

  late final StaffCardPinChange _change = StaffCardPinChange(
    api: widget.cardApi,
    phoneSecret: widget.controller.store.phoneSecret,
    sessionToken: widget.controller.api.renewedToken,
    clock: () => widget.controller.now,
  )..addListener(_changed);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.controller.addListener(_shiftChanged);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.controller.removeListener(_shiftChanged);
    _change.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _change.check();
  }

  void _changed() {
    if (!mounted) return;
    setState(() {});
    _shiftChanged();
  }

  /// The person is signed out, or a shift runs (started on another phone):
  /// no typing here any more.
  /// Not while it is only being looked up (after a rest of the app).
  bool get _over => widget.controller.phase == ShiftPhase.signedOut || widget.controller.phase == ShiftPhase.inShift || widget.controller.shift != null;
  bool _closing = false;

  /// Closes the page, but not while the change is on its way, nor before the
  /// driver has read what became of it.
  void _shiftChanged() {
    final c = _change;
    if (_closing || !_over || c.changed || c.note != null || (c.step != CardStep.start && !c.canCancel)) return;
    _closing = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
    });
  }

  Future<void> _scan() async {
    if (_scanning) return;
    _change.clearNote();
    if (_over) return _shiftChanged();
    _scanning = true;
    final String? text;
    try {
      final scan = widget.scanCard;
      text = scan != null ? await scan(context) : await scanStaffCard(context, title: context.l10n.changePinMenu);
    } finally {
      _scanning = false;
    }
    if (mounted && text != null) await _change.scanned(text);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final c = _change;
    final atStart = c.step == CardStep.start;
    final large = FilledButton.styleFrom(minimumSize: const Size.fromHeight(96), textStyle: Theme.of(context).textTheme.titleLarge);
    return PopScope(
      // From the keys back to the start of this page; not while the change is
      // on its way.
      canPop: atStart,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) c.cancel();
      },
      child: Scaffold(
        appBar: AppBar(title: Text(l.changePinMenu)),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
          children: [
            if (!atStart)
              StaffCardSteps(signIn: c)
            else if (c.changed) ...[
              Semantics(liveRegion: true, child: Notice(key: const Key('pin-changed'), text: l.pinChangeDone, margin: EdgeInsets.zero)),
              const SizedBox(height: 24),
              FilledButton(key: const Key('pin-close'), style: large, onPressed: () => Navigator.of(context).pop(), child: Text(l.closeButton)),
            ] else ...[
              if (c.note != null) ...[CardNoteView(c), const SizedBox(height: 16)],
              Text(l.pinChangeIntro, style: Theme.of(context).textTheme.bodyLarge),
              const SizedBox(height: 24),
              FilledButton.icon(
                key: const Key('pin-scan'),
                style: large,
                onPressed: _scan,
                icon: const Icon(Icons.badge_outlined, size: 32),
                label: Text(l.pinChangeScan),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
