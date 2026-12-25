import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../setup/qr_scan_screen.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';
import 'shift_api.dart';
import 'shift_controller.dart';
import 'shift_flows.dart';
import 'shift_models.dart';
import 'shift_texts.dart';

/// "Join a driver" (buspilot-org/server#35): an assistant picks the bus they
/// ride on, without the driver's phone. The code on the driver's phone stays
/// as the second way: for someone the driver took off the shift, and to read
/// the shift's notes.
///
/// The list is read when the page opens, when it is pulled down, when the
/// app comes back to the front and after a refused join; no timer.
class JoinShiftScreen extends StatefulWidget {
  const JoinShiftScreen({super.key, required this.controller, this.scan});

  final ShiftController controller;

  /// Opens the scanner; replaced in tests.
  final Future<String?> Function(BuildContext context)? scan;

  @override
  State<JoinShiftScreen> createState() => _JoinShiftScreenState();
}

class _JoinShiftScreenState extends State<JoinShiftScreen> with WidgetsBindingObserver {
  List<JoinableShift>? _shifts;
  ShiftApiException? _error;

  /// The newest read; an older answer that comes late is dropped.
  int _read = 0;
  bool _closing = false;

  ShiftController get _c => widget.controller;
  late final String? _user;

  @override
  void initState() {
    super.initState();
    _user = _c.api.userId;
    _c.addListener(_check);
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _c.removeListener(_check);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _load();
  }

  /// Joined, signed out (a shared phone), or another person: the page and
  /// what it opened close.
  void _check() {
    if (_closing || (_c.phase == ShiftPhase.checkIn && _c.api.userId == _user)) return;
    _closing = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final route = ModalRoute.of(context);
      if (route == null || !route.isActive) return;
      Navigator.of(context)
        ..popUntil((r) => r == route)
        ..pop();
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  Future<void> _load() async {
    final read = ++_read;
    try {
      final shifts = await _c.shiftsToJoin();
      if (!mounted || read != _read) return;
      setState(() {
        _shifts = shifts;
        _error = null;
      });
    } on ShiftApiException catch (e) {
      if (mounted && read == _read) setState(() => _error = e);
    }
  }

  /// One join at a time; a shared phone does not sign out in the middle
  /// ([ShiftController.startInProgress]).
  Future<void> _joining(Future<void> Function() f) async {
    if (_c.startInProgress || _c.busy) return;
    _c.startInProgress = true;
    try {
      await f();
    } finally {
      _c.startInProgress = false;
    }
  }

  Future<void> _choose(JoinableShift s) async {
    var again = false;
    await _joining(() async => again = await _confirmAndJoin(s));
    // Only now: a slow read must not hold up another choice.
    if (again && mounted) await _load();
  }

  /// True when the server refused, so that the list is out of date.
  Future<bool> _confirmAndJoin(JoinableShift s) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        scrollable: true,
        title: Text(c.l10n.joinConfirmTitle(s.vehicleName)),
        content: Text(c.l10n.joinConfirmBody),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(c.l10n.cancelButton)),
          FilledButton(key: const Key('join-confirm'), onPressed: () => Navigator.pop(c, true), child: Text(c.l10n.joinConfirmButton)),
        ],
      ),
    );
    if (yes != true || !mounted) return false;
    try {
      await _c.join(s.shiftId);
      return false;
    } on ShiftApiException catch (e) {
      if (!mounted) return false;
      final l = context.l10n;
      showError(context, switch (e.error) {
        ShiftApiError.refused => l.joinShiftEnded,
        ShiftApiError.notAllowed => l.joinNeedsCode,
        _ => apiErrorText(l, e),
      });
      return true;
    }
  }

  Future<void> _scan() => _joining(() async {
    final text = await (widget.scan ?? _openScanner)(context);
    if (text == null || !mounted) return;
    final code = JoinCode.tryParse(text);
    if (code == null) {
      showError(context, context.l10n.joinNotJoinCode);
      return;
    }
    try {
      await _c.join(code.shiftId, code: code.code);
    } on ShiftApiException catch (e) {
      // Refused: the shift has ended, or the driver's phone shows a newer
      // code now.
      if (mounted) showError(context, e.error == ShiftApiError.refused ? context.l10n.joinCodeOld : apiErrorText(context.l10n, e));
    }
  });

  static Future<String?> _openScanner(BuildContext context) => Navigator.of(context).push<String>(
    MaterialPageRoute(builder: (c) => QrScanScreen(title: c.l10n.joinScanTitle, hint: c.l10n.joinScanHint)),
  );

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final shifts = _shifts;
    return Scaffold(
      appBar: AppBar(title: Text(l.joinButton)),
      body: ListenableBuilder(
        listenable: _c,
        builder: (context, _) => RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: pagePadding,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
                child: Text(l.joinPickBody, style: theme.textTheme.bodyLarge),
              ),
              if (_error != null)
                Notice(
                  text: apiErrorText(l, _error!),
                  tone: NoticeTone.attention,
                  icon: Icons.cloud_off,
                  action: l.retryButton,
                  onAction: _load,
                )
              else if (shifts == null)
                const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
              else if (shifts.isEmpty)
                Notice(key: const Key('join-none'), text: l.joinNone),
              if (shifts != null && shifts.isNotEmpty)
                Card(
                  child: Column(
                    children: [
                      for (final s in shifts)
                        ListTile(
                          key: Key('join-${s.shiftId}'),
                          leading: const VehicleAvatar(),
                          title: Text(s.vehicleName),
                          subtitle: s.driverName == null ? null : Text(l.joinDriver(l.personName(s.driverName!))),
                          trailing: const Icon(Icons.chevron_right),
                          enabled: !_c.busy,
                          onTap: () => _choose(s),
                        ),
                    ],
                  ),
                ),
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Text(l.joinMissing, style: theme.textTheme.bodyMedium?.copyWith(color: context.brand.textMuted)),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.qr_code_scanner),
                  label: Text(l.joinScanTitle),
                  onPressed: _c.busy ? null : _scan,
                ),
              ),
              if (_c.busy) const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator())),
            ],
          ),
        ),
      ),
    );
  }
}
