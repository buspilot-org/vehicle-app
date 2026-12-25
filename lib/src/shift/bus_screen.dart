import 'dart:async';

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';
import 'bus_screen_api.dart';
import 'shift_api.dart';
import 'shift_controller.dart';
import 'shift_flows.dart' show showError;
import 'shift_texts.dart';

/// "Use as the bus screen" (vehicle-app#154): the code from Office's
/// vehicle page. [connect] redeems it and throws [BusScreenCodeException].
class BusScreenCodeScreen extends StatefulWidget {
  const BusScreenCodeScreen({super.key, required this.connect});

  final Future<void> Function(String code) connect;

  @override
  State<BusScreenCodeScreen> createState() => _BusScreenCodeScreenState();
}

class _BusScreenCodeScreenState extends State<BusScreenCodeScreen> {
  final _code = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _connect() async {
    final l = context.l10n;
    final code = normalizeBusScreenCode(_code.text);
    if (code == null) {
      setState(() => _error = l.busScreenCodeInvalid);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.connect(code);
      if (mounted) Navigator.of(context).pop(true);
    } on BusScreenCodeException catch (e) {
      if (!mounted) return;
      setState(
        () => _error = switch (e.error) {
          BusScreenCodeError.invalidCode => l.busScreenCodeInvalid,
          BusScreenCodeError.network => l.busScreenCodeOffline,
          BusScreenCodeError.failed => l.busScreenCodeFailed,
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
    return Scaffold(
      appBar: AppBar(title: Text(l.busScreenSetupTitle)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          Text(l.busScreenSetupBody, style: theme.textTheme.bodyLarge),
          const SizedBox(height: 20),
          TextField(
            key: const Key('bus-screen-code'),
            controller: _code,
            enabled: !_busy,
            autofocus: true,
            textCapitalization: TextCapitalization.characters,
            autocorrect: false,
            enableSuggestions: false,
            style: theme.textTheme.headlineSmall?.copyWith(letterSpacing: 2),
            decoration: InputDecoration(labelText: l.busScreenCodeLabel, hintText: 'ABCD-EF23-4567', errorText: _error, errorMaxLines: 3),
            onSubmitted: (_) => _connect(),
          ),
          const SizedBox(height: 20),
          FilledButton(
            key: const Key('bus-screen-connect'),
            onPressed: _busy ? null : _connect,
            child: Text(_busy ? l.busScreenConnecting : l.busScreenConnectButton),
          ),
        ],
      ),
    );
  }
}

/// The bus screen while nobody is picked: the bus's name and today's crew
/// as large name buttons. A tap starts the usual check-in for that person.
class BusCrewScreen extends StatefulWidget {
  const BusCrewScreen({
    super.key,
    required this.api,
    required this.controller,
    required this.vehicleName,
    required this.menu,
    this.notOnList = false,
    this.onSetUpAgain,
  });

  final BusScreenShiftApi api;
  final ShiftController controller;

  /// The bus's name from the setup, until the status is read.
  final String vehicleName;
  final List<Widget> menu;

  /// The person picked is not on today's list (any more).
  final bool notOnList;
  final VoidCallback? onSetUpAgain;

  @override
  State<BusCrewScreen> createState() => _BusCrewScreenState();
}

class _BusCrewScreenState extends State<BusCrewScreen> with WidgetsBindingObserver {
  BusScreenStatus? _status;
  ShiftApiException? _error;
  bool _loading = false;
  bool _picking = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _status = widget.api.status;
    unawaited(_load());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Read again when the screen comes back (no timer: the list changes a
  /// few times a day, and the screen may stand all day).
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_load());
  }

  Future<void> _load() async {
    if (_loading) return;
    setState(() => _loading = true);
    try {
      final s = await widget.api.loadStatus();
      if (!mounted) return;
      setState(() {
        _status = s;
        _error = null;
      });
      // The shift this screen sends for is open (the app restarted
      // meanwhile): back to it, for its driver.
      final driver = await widget.api.ownShiftDriver(await widget.controller.deviceId());
      if (driver != null && mounted && widget.api.userId == null) await _pick(driver);
    } on ShiftApiException catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _pick(String userId) async {
    if (_picking) return;
    setState(() => _picking = true);
    try {
      try {
        if (await widget.api.isAssistantOnOpenShift(userId)) {
          if (mounted) showError(context, context.l10n.busScreenAssistantOwnPhone);
          return;
        }
      } on ShiftApiException catch (e) {
        // No connection: the check-in says what works without it.
        if (!e.unreachable) rethrow;
      }
      widget.api.pick(userId);
      await widget.controller.personPicked();
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final lang = Localizations.localeOf(context).languageCode;
    final s = _status;
    final name = s?.vehicle.name ?? widget.vehicleName;
    final err = _error;
    // The bus's sign-in is gone: Office disconnected this screen.
    final disconnected = !widget.api.busSignedIn || err?.error == ShiftApiError.signedOut || err?.error == ShiftApiError.notAllowed;
    final time = DateFormat.Hm(lang);
    return Scaffold(
      appBar: AppBar(title: BrandTitle(l.appTitle), actions: widget.menu),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: pagePadding,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
              child: Semantics(
                header: true,
                child: Text(name, key: const Key('bus-screen-vehicle'), style: theme.textTheme.headlineMedium),
              ),
            ),
            if (disconnected) ...[
              Notice(
                text: l.busScreenDisconnected,
                tone: NoticeTone.attention,
                action: widget.onSetUpAgain == null ? null : l.setUpAgainMenu,
                onAction: widget.onSetUpAgain,
              ),
            ] else ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                child: Text(l.busScreenPickName, style: theme.textTheme.titleMedium?.copyWith(color: context.brand.textMuted)),
              ),
              if (widget.notOnList) Notice(text: l.busScreenNotOnList, tone: NoticeTone.attention),
              if (err != null)
                Notice(text: apiErrorText(l, err), tone: NoticeTone.attention, action: l.retryButton, onAction: _loading ? null : _load),
              if (s != null && s.openShiftId != null)
                Notice(text: s.openShiftDriverName == null ? l.busScreenShiftOpenNoName : l.busScreenShiftOpen(s.openShiftDriverName!)),
              if (s != null && !s.vehicleActive) Notice(text: l.busScreenInactive, tone: NoticeTone.attention),
              if (s != null && s.crew.isEmpty && err == null) Notice(text: l.busScreenNoCrew),
              for (final m in s?.crew ?? const <BusCrewMember>[])
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  child: FilledButton.tonal(
                    key: Key('bus-crew-${m.userId}'),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(72),
                      alignment: AlignmentDirectional.centerStart,
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                    ),
                    onPressed: _picking ? null : () => _pick(m.userId),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(m.name ?? l.busScreenNoName, style: theme.textTheme.titleLarge),
                        if (m.startsAt != null && m.endsAt != null)
                          Text(l.busScreenPlanned(time.format(m.startsAt!), time.format(m.endsAt!)), style: theme.textTheme.bodyMedium),
                      ],
                    ),
                  ),
                ),
              if (s == null && err == null)
                Padding(
                  padding: const EdgeInsets.all(20),
                  child: Text(l.loadingText, style: TextStyle(color: context.brand.textMuted)),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
