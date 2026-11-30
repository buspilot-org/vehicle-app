import 'package:material_ui/material_ui.dart';

import '../check/system_check.dart';
import '../l10n/l10n.dart';
import '../onboarding/onboarding.dart';
import '../setup/setup_payload.dart';
import '../tracking/tracking_permissions.dart';
import '../ui/widgets.dart';
import 'check_in_screen.dart';
import 'shift_api.dart';
import 'shift_flows.dart' show showError;
import 'shift_texts.dart';
import 'shift_controller.dart';
import 'shift_screen.dart';
import 'sign_in_screen.dart';

/// Shows the screen for the controller's phase and keeps the shift state
/// fresh while the app is in front.
class ShiftHome extends StatefulWidget {
  const ShiftHome({
    super.key,
    required this.controller,
    this.onSettings,
    this.onDeviceStatus,
    this.onSetUpAgain,
    this.onPhoneKind,
    this.permissions = const TrackingPermissions(),
    this.scan,
    this.checkApi,
    this.phoneChecks,
    this.intro = false,
    this.practice,
  });

  final ShiftController controller;
  final SystemCheckApi? checkApi;
  final PhoneChecks? phoneChecks;
  final VoidCallback? onSettings;
  final VoidCallback? onDeviceStatus;
  final VoidCallback? onSetUpAgain;
  final Future<void> Function(PhoneKind kind)? onPhoneKind;
  final TrackingPermissions permissions;
  final Future<String?> Function(BuildContext context)? scan;

  /// Shows the intro (vehicle-app#28) after a person's first sign-in on
  /// this phone: greeting, missing permissions, a normal morning. Off in
  /// tests of the other screens.
  final bool intro;

  /// "Try it once" in the intro; see [AfterSignInIntro.practice].
  final PracticeStep? practice;

  @override
  State<ShiftHome> createState() => _ShiftHomeState();
}

enum _Menu { howItWorks, settings, deviceStatus, shelf, setUpAgain, signOut, licences }

class _ShiftHomeState extends State<ShiftHome> with WidgetsBindingObserver {
  ShiftController get _c => widget.controller;
  bool _signingOut = false;

  /// The account the intro was checked for, and whether to show it.
  String? _introCheckedFor;
  bool _introPending = false;

  /// Whether the intro starts with the privacy page; see
  /// [AfterSignInIntro.showPrivacy].
  bool _introPrivacy = true;

  Future<void> _checkIntro(String userId) async {
    _introCheckedFor = userId;
    var seen = true;
    var privacy = true;
    try {
      seen = await _c.store.introSeen(userId);
      // The person who went through the welcome pages and set up the phone
      // a few minutes ago saw the privacy page then. Once only: anyone
      // later (or after a long pause, e.g. a phone handed over) sees it.
      if (!seen && await _c.store.takePrivacyJustShown(_c.now)) privacy = false;
    } catch (_) {
      // Cannot read the store: no intro rather than a spinner forever.
    } finally {
      if (mounted && _introCheckedFor == userId) {
        setState(() {
          _introPending = !seen;
          _introPrivacy = privacy;
        });
      }
    }
  }

  void _introDone(String userId) {
    setState(() => _introPending = false);
    _c.store.setIntroSeen(userId).catchError((_) {});
  }

  /// Sign-out from the menu or the not-staff screen: once at a time, and a
  /// failure (offline) is said calmly instead of being lost.
  Future<void> _signOut() async {
    if (_signingOut) return;
    setState(() => _signingOut = true);
    try {
      await _c.signOut();
    } on ShiftApiException catch (e) {
      if (mounted) showError(context, apiErrorText(context.l10n, e));
    } finally {
      if (mounted) setState(() => _signingOut = false);
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _c.init();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _c.phase == ShiftPhase.inShift) _c.checkShift();
  }

  List<Widget> _menu(BuildContext context) {
    final l = context.l10n;
    final phase = _c.phase;
    return [
      PopupMenuButton<_Menu>(
        tooltip: l.menuTooltip,
        onSelected: (m) async {
          switch (m) {
            case _Menu.howItWorks:
              await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const HowItWorksScreen()));
            case _Menu.settings:
              widget.onSettings?.call();
            case _Menu.deviceStatus:
              widget.onDeviceStatus?.call();
            case _Menu.shelf:
              await widget.onPhoneKind?.call(_c.setup.phone == PhoneKind.shelf ? PhoneKind.personal : PhoneKind.shelf);
              if (mounted) setState(() {});
            case _Menu.setUpAgain:
              widget.onSetUpAgain?.call();
            case _Menu.signOut:
              await _signOut();
            case _Menu.licences:
              if (context.mounted) showLicensePage(context: context, applicationName: l.appTitle);
          }
        },
        itemBuilder: (_) => [
          PopupMenuItem(value: _Menu.howItWorks, child: Text(l.howItWorksMenu)),
          // Not during a shift: the settings hold the phone's tracking ID.
          if (widget.onSettings != null && phase != ShiftPhase.inShift) PopupMenuItem(value: _Menu.settings, child: Text(l.settingsTitle)),
          if (widget.onDeviceStatus != null) PopupMenuItem(value: _Menu.deviceStatus, child: Text(l.deviceStatusTitle)),
          if (widget.onPhoneKind != null && phase != ShiftPhase.inShift)
            CheckedPopupMenuItem(value: _Menu.shelf, checked: _c.setup.phone == PhoneKind.shelf, child: Text(l.phoneShelf)),
          if (widget.onSetUpAgain != null && phase != ShiftPhase.inShift)
            PopupMenuItem(value: _Menu.setUpAgain, child: Text(l.setUpAgainMenu)),
          if (phase == ShiftPhase.checkIn || phase == ShiftPhase.notStaff)
            PopupMenuItem(value: _Menu.signOut, child: Text(l.signOutMenu)),
          PopupMenuItem(value: _Menu.licences, child: Text(l.licencesTooltip)),
        ],
      ),
    ];
  }

  /// The intro instead of the check-in screen while it is pending, or a
  /// short spinner while the store is read; null for the check-in screen.
  Widget? _intro(BuildContext context) {
    final userId = _c.api.userId;
    if (!widget.intro || userId == null) return null;
    if (_introCheckedFor != userId) {
      _introPending = false;
      _checkIntro(userId);
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (!_introPending) return null;
    return AfterSignInIntro(
      key: ValueKey('intro-$userId'),
      name: _c.api.userDisplayName,
      permissions: widget.permissions,
      practice: widget.practice,
      showPrivacy: _introPrivacy,
      onDone: () => _introDone(userId),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _c,
      builder: (context, _) {
        final menu = _menu(context);
        final intro = _c.phase == ShiftPhase.checkIn ? _intro(context) : null;
        if (intro != null) return intro;
        return switch (_c.phase) {
          ShiftPhase.loading => Scaffold(
            appBar: AppBar(title: BrandTitle(context.l10n.appTitle), actions: menu),
            body: const Center(child: CircularProgressIndicator()),
          ),
          ShiftPhase.signedOut => SignInScreen(controller: _c, menu: menu),
          ShiftPhase.notStaff => Scaffold(
            appBar: AppBar(title: BrandTitle(context.l10n.appTitle), actions: menu),
            body: ListView(
              padding: pagePadding,
              children: [
                Notice(
                  text: _c.setup.operatorName == null
                      ? context.l10n.notStaffBodyNoName(_c.api.userEmail ?? '')
                      : context.l10n.notStaffBody(_c.api.userEmail ?? '', _c.setup.operatorName!),
                ),
                // The way out on the screen, not only in the menu.
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                  child: OutlinedButton(onPressed: _c.busy || _signingOut ? null : _signOut, child: Text(context.l10n.signOutMenu)),
                ),
              ],
            ),
          ),
          ShiftPhase.checkIn => CheckInScreen(controller: _c, menu: menu, permissions: widget.permissions, scan: widget.scan),
          ShiftPhase.inShift => ShiftScreen(
            controller: _c,
            menu: menu,
            permissions: widget.permissions,
            checkApi: widget.checkApi,
            phoneChecks: widget.phoneChecks,
          ),
        };
      },
    );
  }
}
