import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../car/car_route.dart';
import '../car/car_screen.dart';
import '../car/car_tracking.dart';
import '../check/practice_check_page.dart';
import '../check/system_check.dart';
import '../l10n/l10n.dart';
import '../map/road_map_layer.dart';
import '../messages/my_shifts_page.dart';
import '../messages/notices_page.dart';
import '../messages/push_service.dart' show PushNews;
import '../messages/while_standing.dart';
import '../onboarding/onboarding.dart';
import '../road/followed_trip.dart' show PhoneFix;
import '../road/kept_trip.dart';
import '../road/on_road_screen.dart';
import '../road/road_api.dart';
import '../road/road_controller.dart';
import '../road/road_trip.dart' show RingMode;
import '../setup/setup_payload.dart';
import '../tracking/tracking_permissions.dart';
import '../ui/crew_menu.dart';
import '../ui/theme.dart' show BuspilotTheme;
import '../ui/widgets.dart';
import '../update/update_gate.dart';
import '../update/whats_new.dart';
import 'change_pin_screen.dart';
import 'check_in_screen.dart';
import 'end_trip_flow.dart';
import 'name_dialog.dart';
import 'shift_api.dart';
import 'shift_flows.dart' show openPhoneCheck, showError;
import 'shift_texts.dart';
import 'shift_controller.dart';
import 'shift_models.dart' show CrewRole;
import 'shift_screen.dart';
import 'review_sign_in_screen.dart';
import 'sign_in_screen.dart';
import 'staff_card.dart' show StaffCardApi;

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
    this.cardApi,
    this.scanCard,
    this.checkApi,
    this.phoneChecks,
    this.roadApi,
    this.keptTrips,
    this.carRoute,
    this.keepScreenOn,
    this.countPositions,
    this.unsentFixes,
    this.dimScreen,
    this.charging,
    this.roadMap,
    this.intro = false,
    this.reviewSignIn = false,
    this.onReady,
    this.openPage = openWebPage,
    this.busCrew,
  });

  final ShiftController controller;
  final SystemCheckApi? checkApi;
  final PhoneChecks? phoneChecks;

  /// The engine calls of the on-the-road screen (vehicle-app#19); null: not
  /// shown (no engine address).
  final RoadApi? roadApi;

  /// Keeps the trip on the phone for a start without connection
  /// (vehicle-app#187); null: nothing kept (tests).
  final KeptTrips? keptTrips;

  /// Makes the trip handover to the driver's screen on a car screen; tests
  /// give a fake one (vehicle-app#152).
  final CarRouteHandover Function(RoadController road)? carRoute;

  /// Keeps the phone's screen on from the on-the-road screen ([OnRoadScreen.keepsAwake]).
  final Future<void> Function(bool on)? keepScreenOn;

  /// See [RoadController.countPositions].
  final Future<int?> Function()? countPositions;

  /// See [RoadController.unsentFixes]; asked only while this phone sends the
  /// bus's positions.
  final Future<List<PhoneFix>?> Function(DateTime after)? unsentFixes;

  /// See [OnRoadScreen.dimScreen].
  final Future<void> Function(bool dim)? dimScreen;

  /// See [OnRoadScreen.charging].
  final Future<bool> Function()? charging;

  /// Draws the on-the-road map view (vehicle-app#127); null: none.
  final RoadMapBuilder? roadMap;
  final VoidCallback? onSettings;
  final VoidCallback? onDeviceStatus;
  final VoidCallback? onSetUpAgain;
  final Future<void> Function(PhoneKind kind)? onPhoneKind;
  final TrackingPermissions permissions;
  final Future<String?> Function(BuildContext context)? scan;

  /// The staff card sign-in on a registered shared phone (vehicle-app#204);
  /// null: the email sign-in alone.
  final StaffCardApi? cardApi;

  /// Scans a staff card; replaced in tests.
  final Future<String?> Function(BuildContext context)? scanCard;

  /// Shows the intro (vehicle-app#28) after a person's first sign-in on
  /// this phone: greeting, missing permissions, a normal morning. Off in
  /// tests of the other screens.
  final bool intro;

  /// The phone is set up with the app review setup (server#64): the sign-in
  /// screen's menu offers "Sign in for app review".
  final bool reviewSignIn;

  /// Called once when the first screen with content is shown (not the
  /// spinner while loading): the cold-start splash loops until then.
  final VoidCallback? onReady;

  /// Opens a web page (the "What's new" page); false if it did not open.
  final Future<bool> Function(Uri uri) openPage;

  /// A bus screen (vehicle-app#154): today's crew to pick from, in place of
  /// the sign-in screen (and of "not staff": the person picked is no longer
  /// on the list).
  final Widget Function(BuildContext context, List<Widget> menu, {required bool notOnList})? busCrew;

  @override
  State<ShiftHome> createState() => _ShiftHomeState();
}

enum _Menu { notices, myShifts, howItWorks, whatsNew, settings, deviceStatus, shelf, myName, changePin, setUpAgain, signOut, appReview, licences }

class _ShiftHomeState extends State<ShiftHome> with WidgetsBindingObserver {
  ShiftController get _c => widget.controller;
  bool _signingOut = false;
  bool _readyTold = false;

  /// Whether this phone is registered for staff cards (vehicle-app#203).
  bool _registered = false;

  Future<void> _readRegistered() async {
    final registered = await _c.store.phoneSecret() != null;
    if (mounted && registered != _registered) setState(() => _registered = registered);
  }

  /// Follows the trip of the shift's vehicle while a shift is shown.
  RoadController? _road;

  /// Hands the trip to the driver's screen on a car screen (vehicle-app#152).
  CarRouteHandover? _carRoute;

  /// The trip for which the driver opened the shift details: the
  /// on-the-road screen comes back by itself with the next trip.
  String? _detailsFor;

  /// The driver opened the on-the-road screen for a trip that would not
  /// show it by itself (due, the bus not at the first stop yet).
  bool _roadOpened = false;

  /// The person tapped the notification: what it is about opens, once it is
  /// known who is signed in. Not while the bus drives: then the dot is there at
  /// the next stop.
  void _messagesChanged() {
    if (_c.phase != ShiftPhase.checkIn && _c.phase != ShiftPhase.inShift) return;
    final news = _c.messages?.takeOpen();
    if (news == null || heldWhileDriving(_c, _road) || drivingUnknown(_c, _road)) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final (route, show) = news == PushNews.notice ? (noticesRoute, openNotices) : (myShiftsRoute, openMyShifts);
      var open = false;
      Navigator.of(context).popUntil((r) {
        if (r.settings.name == route) open = true;
        return true;
      });
      // A shift that is still ahead today has its card, with the start
      // button, on this screen.
      if (news == PushNews.reminder && !open && _c.phase == ShiftPhase.checkIn && (ModalRoute.of(context)?.isCurrent ?? true) &&
          _c.plans.any((p) => DateUtils.isSameDay(p.startsAt, _c.now) && p.endsAt.isAfter(_c.now))) {
        return;
      }
      if (!open) unawaited(show(context, _c, road: _road));
    });
  }

  /// The app is behind another one, or the screen is off.
  bool _behind = false;

  /// A drive that records a route's line must be followed here too: when it
  /// starts the positions come more often, and when it ends no longer
  /// (vehicle-app#228).
  bool get _followsBehind => _c.recording?.follows ?? false;

  void _followBehind() {
    final road = _road;
    if (road == null) return;
    if (!road.polling) road.start();
    road.followBehind();
  }

  void _syncRoad() {
    _messagesChanged();
    _closeAfterIdleSignOut();
    _sync(rebuild: true);
    // Its start was answered after the app went behind another one.
    if (_behind && _followsBehind && !(_road?.polling ?? true)) _followBehind();
  }

  /// A shared phone signed out by itself (vehicle-app#204): what that person
  /// had open (a dialog, their settings) closes too.
  void _closeAfterIdleSignOut() {
    if (_idleSignOuts == _c.idleSignOuts) return;
    _idleSignOuts = _c.idleSignOuts;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
    });
  }

  late int _idleSignOuts = _c.idleSignOuts;

  void _sync({required bool rebuild}) {
    final api = widget.roadApi;
    final vehicleId = _c.phase == ShiftPhase.inShift ? _c.shift?.vehicleId : null;
    final shiftId = vehicleId == null ? null : _c.shift?.id;
    if (_road?.vehicleId == vehicleId && _road?.shiftId == shiftId && _road?.api == api) return;
    final wasShift = _road?.shiftId;
    final wasVehicle = _road?.vehicleId;
    unawaited(_carRoute?.dispose());
    _carRoute = null;
    _road?.removeListener(_roadChanged);
    _road?.dispose();
    _road = null;
    _c.messages?.showTrip(null);
    _toldRefusals = 0;
    _detailsFor = null;
    _roadOpened = false;
    if (api != null && vehicleId != null) {
      // Another bus in the same shift: positions from before are not its own.
      final since = shiftId == wasShift && vehicleId != wasVehicle ? _c.now : _c.shift?.startedAt;
      final tracking = _c.tracking;
      _road = RoadController(api: api, vehicleId: vehicleId, clock: () => _c.now, kept: widget.keptTrips, shiftId: shiftId, countPositions: widget.countPositions, unsentFixes: _unsentFixes(since), signInNeeded: () => _c.signInNeeded, positionSent: tracking is CarScreenTracking ? tracking.sent : null)
        ..addListener(_roadChanged);
      if (carScreen) _carRoute = (widget.carRoute ?? CarRouteHandover.new)(_road!);
      // Not in the background (a shift check may notify there).
      final state = WidgetsBinding.instance.lifecycleState;
      if (carScreen || state == null || state == AppLifecycleState.resumed) _road!.start();
    }
    // The builder listens to the new controller from the next build on.
    if (rebuild && mounted) setState(() {});
  }

  /// This phone's own positions, as long as they are the bus's: from [since]
  /// on (the queue may still hold ones from another bus).
  Future<List<PhoneFix>?> Function(DateTime)? _unsentFixes(DateTime? since) {
    final read = widget.unsentFixes;
    if (read == null) return null;
    return (after) async => _c.tracksShift ? await read(since != null && since.isAfter(after) ? since : after) : null;
  }

  /// The engine check last passed on to the shift (each answer once), and
  /// the refusals counted so far.
  EngineCheck? _toldCheck;
  int _toldRefusals = 0;

  void _roadChanged() {
    final road = _road;
    final recording = _c.recording;
    if (road != null && recording != null) {
      final view = road.view;
      unawaited(
        recording
            .tripSeen(
              road.trip,
              known: !road.offline && road.check != null && road.keptAt == null,
              atLastStop: view?.ring == RingMode.lastStop,
            )
            .then((_) {
              if (_behind && !_followsBehind) _road?.pause();
            }),
      );
    }
    _c.messages?.showTrip(road?.trip?.id);
    final check = road?.check;
    if (check != null && !identical(check, _toldCheck)) {
      _toldCheck = check;
      if (check.shiftKnown) _c.engineSawShift(check.openShiftId);
    }
    if (road != null && road.checkRefusals != _toldRefusals) {
      _toldRefusals = road.checkRefusals;
      _c.engineCannotVouch();
    }
    if (_road?.trip == null && (_detailsFor != null || _roadOpened)) {
      _detailsFor = null;
      _roadOpened = false;
    }
  }

  bool get _showRoad {
    final r = _road;
    if (r == null || r.trip == null) return false;
    return (r.autoShow || _roadOpened) && _detailsFor != r.tripId;
  }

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
    _c.addListener(_syncRoad);
    _c.messages?.addListener(_messagesChanged);
    _sync(rebuild: false);
    _readRegistered();
    _c.init();
  }

  @override
  void didUpdateWidget(ShiftHome old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      old.controller.removeListener(_syncRoad);
      widget.controller.addListener(_syncRoad);
      old.controller.messages?.removeListener(_messagesChanged);
      widget.controller.messages?.addListener(_messagesChanged);
      _idleSignOuts = widget.controller.idleSignOuts;
      _readRegistered();
    }
    if (old.controller != widget.controller || old.roadApi != widget.roadApi) _syncRoad();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _c.removeListener(_syncRoad);
    _c.messages?.removeListener(_messagesChanged);
    unawaited(_carRoute?.dispose());
    _road?.removeListener(_roadChanged);
    _road?.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _behind = false;
      _c.resume();
      _road?.start();
    }
    if (state == AppLifecycleState.paused) {
      _c.pause();
      // A car screen keeps following the trip behind another app: the
      // driver's screen shows it (vehicle-app#152), and the car has power.
      if (carScreen) return;
      _behind = true;
      _followsBehind ? _followBehind() : _road?.pause();
    }
  }

  List<Widget> _menu(BuildContext context) {
    final l = context.l10n;
    final phase = _c.phase;
    // Also at a sign-in during the shift (vehicle-app#186).
    final onShift = phase == ShiftPhase.inShift || _c.shift != null;
    // The dot only below the newest build and with no shift running
    // (UpdateAvailable says so only then; vehicle-app#104).
    final newer = !shiftMayBeRunning(_c) && (UpdateAvailable.maybeOf(context)?.available ?? false);
    return [
      PopupMenuButton<_Menu>(
        tooltip: l.menuTooltip,
        // A small dot on ⋮, no number: the entry inside says what it is.
        icon: newer
            ? const Stack(
                clipBehavior: Clip.none,
                children: [
                  Icon(Icons.more_vert),
                  Positioned(top: 0, right: 0, child: MenuDot(key: Key('menu-dot'))),
                ],
              )
            : null,
        onSelected: (m) async {
          switch (m) {
            case _Menu.notices:
              await openNotices(context, _c, road: _road);
            case _Menu.myShifts:
              await openMyShifts(context, _c, road: _road);
            case _Menu.howItWorks:
              await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const HowItWorksScreen()));
            case _Menu.whatsNew:
              // A shift may have started while the menu was open.
              if (shiftMayBeRunning(_c)) return;
              final ok = await widget.openPage(whatsNewUri(Localizations.localeOf(context)));
              if (!ok && context.mounted) showError(context, l.whatsNewNotOpened);
            case _Menu.settings:
              widget.onSettings?.call();
            case _Menu.deviceStatus:
              widget.onDeviceStatus?.call();
            case _Menu.shelf:
              await widget.onPhoneKind?.call(_c.setup.phone == PhoneKind.shelf ? PhoneKind.personal : PhoneKind.shelf);
              await _readRegistered();
              if (mounted) setState(() {});
            case _Menu.myName:
              // A shift may have started while the menu was open.
              if (shiftMayBeRunning(_c)) return;
              await showNameDialog(context, controller: _c, ask: false);
            case _Menu.changePin:
              // A shift may have started while the menu was open.
              if (shiftMayBeRunning(_c)) return;
              await Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => ChangePinScreen(controller: _c, cardApi: widget.cardApi!, scanCard: widget.scanCard)),
              );
            case _Menu.setUpAgain:
              widget.onSetUpAgain?.call();
            case _Menu.signOut:
              await _signOut();
            case _Menu.appReview:
              await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ReviewSignInScreen(signIn: _c.signInWithPassword)));
            case _Menu.licences:
              if (context.mounted) showLicensePage(context: context, applicationName: l.appTitle);
          }
        },
        // Help first, then settings and status, then what changes
        // something; setting up again (it asks first) is last (vehicle-app#86).
        itemBuilder: (_) => crewMenuItems<_Menu>([
          [
            // During a shift they are on the shift screen.
            if (_c.messages?.user != null && phase == ShiftPhase.checkIn) ...[
              CrewMenuEntry(value: _Menu.myShifts, icon: Icons.calendar_month, label: l.myShiftsTitle),
              CrewMenuEntry(value: _Menu.notices, icon: Icons.mail_outline, label: l.noticesTitle),
            ],
            CrewMenuEntry(value: _Menu.howItWorks, icon: Icons.help_outline, label: l.howItWorksMenu),
            // Only when no shift may be running (the rule of the update
            // screen): out of the way while driving (vehicle-app#104).
            // Decided when the menu opens, since positions that still go out
            // do not rebuild this screen.
            if (!shiftMayBeRunning(_c))
              CrewMenuEntry(
                value: _Menu.whatsNew,
                icon: Icons.new_releases_outlined,
                label: l.whatsNewMenu,
                dot: newer ? l.whatsNewNewer : null,
              ),
            CrewMenuEntry(value: _Menu.licences, icon: Icons.info_outline, label: l.licencesTooltip),
          ],
          [
            // Not during a shift: the settings hold the phone's tracking ID.
            if (widget.onSettings != null && !onShift)
              CrewMenuEntry(value: _Menu.settings, icon: Icons.settings, label: l.settingsTitle),
            if (widget.onDeviceStatus != null)
              CrewMenuEntry(value: _Menu.deviceStatus, icon: Icons.battery_std, label: l.deviceStatusTitle),
            // An on/off entry lined up with the others (vehicle-app#80).
            if (widget.onPhoneKind != null && !onShift)
              CrewMenuEntry(
                value: _Menu.shelf,
                icon: Icons.people,
                label: l.phoneShelf,
                checked: _c.setup.phone == PhoneKind.shelf,
              ),
          ],
          [
            // One's own name (server#202), once the staff row is read; not
            // during a shift (no typing while driving).
            if (_c.staff != null && phase == ShiftPhase.checkIn && !_c.busScreen)
              CrewMenuEntry(value: _Menu.myName, icon: Icons.badge_outlined, label: l.myNameMenu),
            // The PIN of a staff card (vehicle-app#205), where cards work.
            if (_registered && _c.setup.phone == PhoneKind.shelf && widget.cardApi != null && phase == ShiftPhase.checkIn && !_c.busScreen)
              CrewMenuEntry(value: _Menu.changePin, icon: Icons.password, label: l.changePinMenu),
            if (widget.reviewSignIn && phase == ShiftPhase.signedOut)
              CrewMenuEntry(value: _Menu.appReview, icon: Icons.login, label: l.appReviewMenu),
            if (phase == ShiftPhase.checkIn || phase == ShiftPhase.notStaff)
              CrewMenuEntry(value: _Menu.signOut, icon: Icons.logout, label: _c.busScreen ? l.busScreenOtherPerson : l.signOutMenu),
            if (widget.onSetUpAgain != null && !onShift)
              CrewMenuEntry(value: _Menu.setUpAgain, icon: Icons.restart_alt, label: l.setUpAgainMenu),
          ],
        ]),
      ),
    ];
  }

  void _tellReady() {
    if (_readyTold) return;
    _readyTold = true;
    // Not during this build: the splash above ends then.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onReady?.call();
    });
  }

  /// The intro instead of the check-in screen while it is pending, or a
  /// short spinner while the store is read; null for the check-in screen.
  Widget? _intro(BuildContext context, List<Widget> menu) {
    final userId = _c.api.userId;
    if (!widget.intro || userId == null) return null;
    if (_introCheckedFor != userId) {
      _introPending = false;
      _checkIntro(userId);
      // A quick read of the phone's store: the page with its menu, no
      // spinner.
      return Scaffold(appBar: AppBar(title: BrandTitle(context.l10n.appTitle), actions: menu));
    }
    if (!_introPending) return null;
    return AfterSignInIntro(
      key: ValueKey('intro-$userId'),
      name: _c.staffName,
      permissions: widget.permissions,
      practice: _practice,
      showPrivacy: _introPrivacy,
      onDone: () => _introDone(userId),
    );
  }

  /// "Try it once" in the intro (vehicle-app#40): the phone check without a
  /// drive. Null (left out) where the phone check does not exist, or
  /// without a bus the person may drive to ask Buspilot about.
  PracticeStep? get _practice {
    final api = widget.checkApi;
    final phone = widget.phoneChecks;
    final vehicle = _c.vehicles.firstOrNull;
    if (api == null || phone == null || vehicle == null) return null;
    return (context, {required step, required steps, required next, required back}) => PracticeCheckPage(
      api: api,
      phone: phone,
      vehicleId: vehicle.id,
      permissions: widget.permissions,
      step: step,
      steps: steps,
      next: next,
      back: back,
    );
  }

  @override
  Widget build(BuildContext context) {
    _road?.language = Localizations.localeOf(context).languageCode;
    _c.messages?.setLanguage(Localizations.localeOf(context).languageCode, context.l10n.pushChannelName);
    return ListenableBuilder(
      listenable: Listenable.merge([_c, ?_road, ?_c.messages]),
      builder: (context, _) {
        final menu = _menu(context);
        final intro = _c.phase == ShiftPhase.checkIn ? _intro(context, menu) : null;
        if (_c.phase != ShiftPhase.loading && (intro == null || intro is AfterSignInIntro)) _tellReady();
        if (intro != null) return intro;
        return switch (_c.phase) {
          ShiftPhase.loading => Scaffold(
            appBar: AppBar(title: BrandTitle(context.l10n.appTitle), actions: menu),
            // A calm line instead of a spinner (vehicle-app#71); the menu
            // above stays usable.
            body: Center(
              child: Text(context.l10n.loadingText, style: TextStyle(color: context.brand.textMuted)),
            ),
          ),
          ShiftPhase.signedOut when widget.busCrew != null => widget.busCrew!(context, menu, notOnList: false),
          ShiftPhase.notStaff when widget.busCrew != null => widget.busCrew!(context, menu, notOnList: true),
          ShiftPhase.signedOut => SignInScreen(controller: _c, menu: menu, cardApi: widget.cardApi, scanCard: widget.scanCard),
          ShiftPhase.notStaff => Scaffold(
            appBar: AppBar(title: BrandTitle(context.l10n.appTitle), actions: menu),
            body: ListView(
              padding: pagePadding,
              children: [
                // No operator name: the person cannot read the operator's
                // record, and the one from the setup may be out of date.
                Notice(text: context.l10n.notStaffBodyNoName(_c.api.userEmail ?? '')),
                // The way out on the screen, not only in the menu.
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                  child: OutlinedButton(onPressed: _c.busy || _signingOut ? null : _signOut, child: Text(context.l10n.signOutMenu)),
                ),
              ],
            ),
          ),
          ShiftPhase.checkIn => CheckInScreen(controller: _c, menu: menu, permissions: widget.permissions, scan: widget.scan),
          ShiftPhase.inShift when _showRoad => OnRoadScreen(
            key: const Key('on-road'),
            controller: _road!,
            recording: _c.recording?.ofTrip(_road!.trip),
            onFinishRecording: _c.crewRole == CrewRole.driver ? () => endTripFlow(context, _c, _road!) : null,
            keepScreenOn: widget.keepScreenOn,
            dimScreen: widget.dimScreen,
            charging: widget.charging,
            map: widget.roadMap,
            // Directions for a trip where only the destination matters
            // (vehicle-app#182); Crew keeps sending positions meanwhile.
            // Not on a car screen: no Google Maps there, and the route goes
            // to the car's own navigation (CarRouteHandover).
            openMaps: carScreen ? null : openWebPage,
            newNotices: (_c.messages?.unread ?? 0) > 0 || (_c.messages?.shifts.changes ?? 0) > 0,
            // An assistant's phone does not drive: their menu opens while moving.
            holdWhileMoving: _c.crewRole != CrewRole.assistant,
            onPhoneCheck: widget.checkApi == null || widget.phoneChecks == null || _c.shift?.vehicleId == null
                ? null
                : () => openPhoneCheck(
                    context,
                    controller: _c,
                    api: widget.checkApi,
                    phone: widget.phoneChecks,
                    permissions: widget.permissions,
                    atStop: true,
                  ),
            onShiftDetails: () => setState(() {
              _detailsFor = _road?.tripId;
              _roadOpened = false;
            }),
          ),
          ShiftPhase.inShift => ShiftScreen(
            controller: _c,
            menu: menu,
            permissions: widget.permissions,
            checkApi: widget.checkApi,
            phoneChecks: widget.phoneChecks,
            road: _road,
            onOpenRoad: () => setState(() {
              _detailsFor = null;
              _roadOpened = true;
            }),
          ),
        };
      },
    );
  }
}
