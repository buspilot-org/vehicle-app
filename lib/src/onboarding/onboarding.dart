import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';

import '../l10n/l10n.dart';
import '../tracking/tracking_permissions.dart';
import '../ui/widgets.dart';
import 'intro_pages.dart';

// The guided first start (vehicle-app#28), in two parts:
//
// - the phone's part, before it is connected: welcome and privacy
//   ([WelcomeFlow]), then the setup screen (scan the office's code);
// - each person's part, after their first sign-in on this phone
//   ([AfterSignInIntro]): a short welcome with the privacy promise (not
//   for the first person on a phone that just showed it before setup),
//   what the phone still needs to allow (one thing per screen; once per
//   phone, skipped when everything is allowed), [practice] and how a
//   normal morning looks.
//
// A phone that stays in one bus is set up by the office and gets none of
// this. "How it works" in the menu shows the pages again ([HowItWorksScreen]).

/// Welcome and privacy, before the phone is connected.
class WelcomeFlow extends StatefulWidget {
  const WelcomeFlow({super.key, required this.onDone});

  final VoidCallback onDone;

  @override
  State<WelcomeFlow> createState() => _WelcomeFlowState();
}

class _WelcomeFlowState extends State<WelcomeFlow> {
  int _page = 0;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return PopScope(
      canPop: _page == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(() => _page = 0);
      },
      child: _page == 0
          ? welcomePage(l, action: l.introStart, onAction: () => setState(() => _page = 1), step: 0, steps: 2)
          : privacyPage(
              l,
              action: l.introNext,
              onAction: widget.onDone,
              step: 1,
              steps: 2,
              onBack: () => setState(() => _page = 0),
            ),
    );
  }
}

IntroPage welcomePage(AppLocalizations l, {required String action, required VoidCallback onAction, int? step, int? steps, VoidCallback? onBack}) =>
    IntroPage(
      key: const Key('intro-welcome'),
      picture: const BrandMark(size: 120),
      centered: true,
      title: l.introWelcomeTitle,
      body: l.introWelcomeBody,
      action: action,
      onAction: onAction,
      step: step,
      steps: steps,
      onBack: onBack,
    );

IntroPage privacyPage(AppLocalizations l, {required String action, required VoidCallback onAction, int? step, int? steps, VoidCallback? onBack, String? title}) =>
    IntroPage(
      key: const Key('intro-privacy'),
      icon: Icons.shield_outlined,
      title: title ?? l.introPrivacyTitle,
      content: [
        IntroPoint(Icons.directions_bus_outlined, l.introPrivacyOnlyDrive),
        IntroPoint(Icons.home_outlined, l.introPrivacyNotHome),
        IntroPoint(Icons.person_off_outlined, l.introPrivacyNotYou),
        introGap,
      ],
      action: action,
      onAction: onAction,
      step: step,
      steps: steps,
      onBack: onBack,
    );

IntroPage morningPage(AppLocalizations l, {required String action, required VoidCallback onAction, int? step, int? steps, VoidCallback? onBack}) =>
    IntroPage(
      key: const Key('intro-morning'),
      icon: Icons.wb_sunny_outlined,
      title: l.introMorningTitle,
      body: l.introMorningBody,
      content: [
        IntroPoint(Icons.phone_android, l.introMorningOpen, number: 1),
        IntroPoint(Icons.play_arrow_rounded, l.introMorningStart, number: 2),
        IntroPoint(Icons.checklist, l.introMorningCheck, number: 3),
        IntroPoint(Icons.flag_outlined, l.introMorningEnd, number: 4),
        introGap,
      ],
      action: action,
      onAction: onAction,
      step: step,
      steps: steps,
      onBack: onBack,
    );

/// "I don't have a code": what to ask the office.
Future<void> showNoCodeHelp(BuildContext context) => showModalBottomSheet<void>(
  context: context,
  showDragHandle: true,
  builder: (c) => SafeArea(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(c.l10n.introNoCodeBody, style: Theme.of(c).textTheme.bodyLarge),
          const SizedBox(height: 16),
          OutlinedButton(onPressed: () => Navigator.pop(c), child: Text(c.l10n.closeButton)),
        ],
      ),
    ),
  ),
);

/// The pages again, from the menu ("How it works").
class HowItWorksScreen extends StatefulWidget {
  const HowItWorksScreen({super.key});

  @override
  State<HowItWorksScreen> createState() => _HowItWorksScreenState();
}

class _HowItWorksScreenState extends State<HowItWorksScreen> {
  int _page = 0;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    void next() => setState(() => _page++);
    void back() => _page == 0 ? Navigator.of(context).pop() : setState(() => _page--);
    return PopScope(
      canPop: _page == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) back();
      },
      child: switch (_page) {
        0 => welcomePage(l, action: l.introNext, onAction: next, step: 0, steps: 3, onBack: back),
        1 => privacyPage(l, action: l.introNext, onAction: next, step: 1, steps: 3, onBack: back),
        _ => morningPage(l, action: l.closeButton, onAction: () => Navigator.of(context).pop(), step: 2, steps: 3, onBack: back),
      },
    );
  }
}

/// Builds the "Try it once" page of the intro: [step] of [steps] for the
/// dots ([StepDots] or [IntroPage]), [next] to go on, [back] to go back.
typedef PracticeStep = Widget Function(BuildContext context, {required int step, required int steps, required VoidCallback next, required VoidCallback back});

enum _Need { location, motion, notifications, background }

/// After a person's first sign-in on this phone: a short welcome with the
/// privacy promise (unless [showPrivacy] is false), the permissions still missing (one per screen), [practice] and a normal
/// morning. Everything can be left for later: starting a drive asks for
/// what is still missing.
class AfterSignInIntro extends StatefulWidget {
  const AfterSignInIntro({
    super.key,
    required this.name,
    required this.onDone,
    this.permissions = const TrackingPermissions(),
    this.practice,
    this.showPrivacy = true,
  });

  /// The person's name, for the greeting; null without one.
  final String? name;
  final VoidCallback onDone;
  final TrackingPermissions permissions;

  /// "Try it once": the phone check (vehicle-app#18) in practice mode
  /// (`PracticeCheckPage`); null leaves the step out.
  final PracticeStep? practice;

  /// False for the first sign-in shortly after the privacy page was shown
  /// before setup ([WelcomeFlow]): that person saw it minutes ago.
  final bool showPrivacy;

  @override
  State<AfterSignInIntro> createState() => _AfterSignInIntroState();
}

class _AfterSignInIntroState extends State<AfterSignInIntro> with WidgetsBindingObserver {
  PermissionState? _state;

  /// As it was when the intro started: no page appears or goes away while
  /// the person is reading.
  late final PracticeStep? _practice;

  /// The permissions this phone was missing when the intro started: their
  /// pages stay in the flow (showing "Done") once granted.
  List<_Need>? _needs;
  int _page = 0;
  bool _alwaysRequested = false;

  @override
  void initState() {
    super.initState();
    _practice = widget.practice;
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Back from Android's permission page or settings.
    if (state == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _refresh() async {
    PermissionState? s;
    try {
      s = await widget.permissions.check();
    } on Exception {
      s = null;
    }
    if (!mounted) return;
    setState(() {
      _state = s;
      _needs ??= s == null
          ? const []
          : [
              if (!s.locationEnough || !s.locationServiceOn) _Need.location,
              if (!s.activityGranted) _Need.motion,
              if (!s.notificationsGranted) _Need.notifications,
              if (!s.batteryOptimizationOff) _Need.background,
            ];
    });
  }

  bool _granted(_Need n) {
    final s = _state;
    if (s == null) return false;
    return switch (n) {
      _Need.location => s.locationEnough && s.locationServiceOn,
      _Need.motion => s.activityGranted,
      _Need.notifications => s.notificationsGranted,
      _Need.background => s.batteryOptimizationOff,
    };
  }

  Future<void> _ask(_Need n) async {
    final p = widget.permissions;
    final s = _state;
    if (s == null) return;
    switch (n) {
      case _Need.location:
        // An iPhone refuses every app while its main switch is off.
        if (!s.alwaysNeeded && !s.locationServiceOn) {
          await p.openLocationSettings();
        } else if (!s.locationWhileInUse) {
          await p.requestLocation();
        } else if (!s.locationEnough) {
          // Android asks for "all the time" once; after that only its
          // settings page can change it.
          if (_alwaysRequested) {
            await p.openSettings();
          } else {
            await p.requestLocationAlways();
            _alwaysRequested = true;
          }
        } else if (!s.locationServiceOn) {
          await p.openLocationSettings();
        }
      case _Need.motion:
        await p.requestActivityRecognition();
      case _Need.notifications:
        await p.requestNotifications();
      case _Need.background:
        await p.requestBatteryExemption();
    }
    await _refresh();
  }

  void _next() => setState(() => _page++);
  void _back() {
    if (_page > 0) setState(() => _page--);
  }

  @override
  Widget build(BuildContext context) {
    final needs = _needs;
    if (needs == null) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    final l = context.l10n;
    final pages = <Widget Function(int step, int steps)>[
      if (widget.showPrivacy)
        (step, steps) => privacyPage(
          l,
          title: widget.name == null ? l.introHelloNoName : l.introHello(widget.name!),
          action: l.introNext,
          onAction: _next,
          step: step,
          steps: steps,
        ),
      for (final n in needs) (step, steps) => _permissionPage(l, n, step, steps),
      if (_practice != null) (step, steps) => _practice(context, step: step, steps: steps, next: _next, back: _back),
      (step, steps) => morningPage(l, action: l.introGo, onAction: widget.onDone, step: step, steps: steps, onBack: step == 0 ? null : _back),
    ];
    final page = _page.clamp(0, pages.length - 1);
    return PopScope(
      // On the first page, back leaves the app as on any home screen.
      canPop: page == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && page > 0) _back();
      },
      child: pages[page](page, pages.length),
    );
  }

  Widget _permissionPage(AppLocalizations l, _Need n, int step, int steps) {
    final done = _granted(n);
    final s = _state;
    // Allowed, but the phone's location switch is off.
    final switchOff = n == _Need.location && s != null && (s.locationEnough || !s.alwaysNeeded) && !s.locationServiceOn;
    final (icon, title, why) = switch (n) {
      _Need.location when switchOff => (Icons.location_off_outlined, l.introLocationOnTitle, s.alwaysNeeded ? l.introLocationOnWhy : l.iphoneStepLocationOnText),
      _Need.location when !(s?.alwaysNeeded ?? true) => (Icons.location_on_outlined, l.stepLocationTitle, l.iphoneStepLocationText),
      _Need.location => (Icons.location_on_outlined, l.introLocationTitle, l.introLocationWhy),
      _Need.motion => (Icons.directions_walk, l.introMotionTitle, l.introMotionWhy),
      _Need.notifications => (Icons.notifications_none, l.introNotificationsTitle, l.introNotificationsWhy),
      _Need.background => (Icons.bedtime_outlined, l.introBackgroundTitle, l.introBackgroundWhy),
    };
    // Where Android will not ask again, the button opens its settings.
    final openSettings = s != null &&
        switch (n) {
          _Need.location => s.locationDeniedForever || _alwaysRequested || switchOff,
          _Need.motion => s.activityRecognition.isPermanentlyDenied,
          _Need.notifications => s.notifications.isPermanentlyDenied,
          _Need.background => false,
        };
    return IntroPage(
      key: ValueKey('intro-permission-${n.name}'),
      icon: icon,
      title: title,
      body: why,
      content: [
        if (done) Notice(tone: NoticeTone.ok, text: l.introAllowed, margin: const EdgeInsets.only(top: 20)),
        if (!done && n == _Need.location && _alwaysRequested)
          Notice(text: l.stepLocationAlwaysSettingsHint, margin: const EdgeInsets.only(top: 20)),
      ],
      action: done ? l.introNext : (openSettings ? l.openSettingsButton : l.allowButton),
      onAction: done ? _next : () => _ask(n),
      // Safe to leave: starting a drive asks again.
      secondary: done ? null : l.introLater,
      onSecondary: done ? null : _next,
      step: step,
      steps: steps,
      onBack: step == 0 ? null : _back,
    );
  }
}
