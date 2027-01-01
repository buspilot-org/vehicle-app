import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ValueListenable, listEquals;
import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../map/road_map_layer.dart';
import '../recording/recording_api.dart' show RouteRecording;
import '../recording/recording_texts.dart';
import '../shift/shift_models.dart' show i18nText;
import '../ui/crew_menu.dart' show MenuDot;
import '../ui/theme.dart';
import '../ui/widgets.dart';
import 'maps_link.dart';
import 'road_controller.dart';
import 'road_map_view.dart';
import 'road_trip.dart';
import 'stop_list_view.dart';

/// What the driver sees while a trip runs (vehicle-app#19): a ring for the
/// next stop and a strip of the trip's stops with the bus on it. Display
/// only, readable at a glance, and calm: no red, no blinking, no countdown
/// against a late bus, no push to hurry.
///
/// A swipe shows all stops (vehicle-app#126), another one the map
/// (vehicle-app#127); the driving view comes back by itself after
/// [listShownFor], and when the bus nears or reaches a stop, so the
/// next-stop cue is never hidden when it matters. While the car's screen
/// shows the trip on its map, the stop list takes the driving view's place
/// (vehicle-app#264).
///
/// On tablets the views stand side by side instead (vehicle-app#128, see
/// [roadColumns]); nothing is swiped there, so nothing comes back.
class OnRoadScreen extends StatefulWidget {
  const OnRoadScreen({
    super.key,
    required this.controller,
    this.onShiftDetails,
    this.onPhoneCheck,
    this.keepScreenOn,
    this.dimScreen,
    this.carInFront,
    this.charging,
    this.holdWhileMoving = true,
    this.map,
    this.openMaps,
    this.newNotices = false,
    this.recording,
    this.onFinishRecording,
    this.test = false,
  });

  final RoadController controller;

  /// A test drive (vehicle-app#259): the screen says nothing about
  /// riders or the connection.
  final bool test;

  /// The trip records a route's line (vehicle-app#228): the screen names the
  /// route, and says nothing about riders.
  final RouteRecording? recording;

  /// Ends the recording; offered at its last stop.
  final VoidCallback? onFinishRecording;

  /// Opens a Google Maps link (vehicle-app#182); null: no button. Answers
  /// false when nothing opened.
  final Future<bool> Function(Uri uri)? openMaps;

  /// New notices from the office (vehicle-app#213): a small dot on the
  /// shift details, only while the bus stands.
  final bool newNotices;

  /// Draws the map view; null: no map view (a build without maps, tests).
  final RoadMapBuilder? map;

  /// Opens the shift screen (checklists, join code, ending a trip, end of
  /// shift). The button is always there (vehicle-app#125).
  final VoidCallback? onShiftDetails;

  /// While the bus moves, the button only says "available when the bus has
  /// stopped" (ながら運転). False for an assistant: their phone does not drive.
  final bool holdWhileMoving;

  /// Opens the phone check from the status dash (only while stopped);
  /// null: the dash only shows.
  final Future<void> Function()? onPhoneCheck;

  /// Keeps the screen on while this screen is shown and [keepsAwake] says
  /// so; null in tests.
  final Future<void> Function(bool on)? keepScreenOn;

  /// Whether the phone is on external power; null: treated as not charging.
  final Future<bool> Function()? charging;

  /// Dims the phone's screen (true) or gives it its own brightness back;
  /// null: never dimmed (a car screen, tests).
  final Future<void> Function(bool dim)? dimScreen;

  /// Whether the car's screen shows the trip on its map (Android Auto,
  /// vehicle-app#264): the phone's starts with the stop list then, and goes
  /// back to it instead of to the driving view. Null: never.
  final ValueListenable<bool>? carInFront;

  /// While the bus waits, the screen is dim until this long before the
  /// planned departure (vehicle-app#133).
  static const brightBeforeDeparture = Duration(minutes: 5);

  /// The screen stays bright this long after a touch, and after the person
  /// opens this screen or comes back to it.
  static const brightAfterTouch = Duration(seconds: 30);

  /// How often the screen redraws, so that the ring moves with the time.
  static const redrawEvery = Duration(seconds: 15);

  /// Whether the screen stays on: while there is a trip, and on external
  /// power. During a wait it dims instead of turning off: Android would not
  /// light it again before the departure, and the driver would leave with a
  /// locked phone.
  static bool keepsAwake(RoadView? view, {required bool charging}) => charging || (view != null && !view.trip.over);

  /// Whether the bus waits at a stop for a later departure: the screen is
  /// dim then, unless on external power. It uses the most battery of all.
  static bool dims(RoadView? view, {required bool charging, required DateTime now}) {
    final departsAt = view?.departsAt;
    return !charging &&
        view != null &&
        !view.trip.over &&
        view.ring == RingMode.wait &&
        departsAt != null &&
        now.isBefore(departsAt.subtract(brightBeforeDeparture));
  }

  /// How long the stop list stays without being scrolled.
  static const listShownFor = Duration(seconds: 20);

  /// How long it stays when the bus nears the next stop.
  static const listShownNearStop = Duration(seconds: 5);

  @override
  State<OnRoadScreen> createState() => _OnRoadScreenState();
}

class _OnRoadScreenState extends State<OnRoadScreen> with WidgetsBindingObserver {
  /// Redraws now and then so that the ring moves with the time; only
  /// while this screen is shown.
  Timer? _tick;

  late PageController _pages = PageController(initialPage: _home);

  /// The view shown: 0 driving, 1 the stop list, 2 the map.
  late int _page = _home;

  /// The view to come back to: driving, or the stop list while the car shows
  /// the trip itself.
  int get _home => _inCar ? 1 : 0;
  bool get _inCar => widget.carInFront?.value ?? false;

  /// Brings [_home] back after a while on another view.
  Timer? _back;

  /// Which stop the next-stop cue is about and whether the bus stands
  /// there (see [_cueOf]); a change brings the driving view back.
  String? _cue;

  /// The bus nears the next stop: the driving view comes back, and the
  /// list stays only briefly.
  bool _near = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _touchedAt = widget.controller.now;
    _tick = Timer.periodic(OnRoadScreen.redrawEvery, (_) {
      _checkCue();
      _readCharging();
      setState(() {});
    });
    widget.controller.addListener(_checkCue);
    widget.carInFront?.addListener(_goHome);
    _checkCue();
    _readCharging();
  }

  /// The car's screen came or went.
  void _goHome() {
    _back?.cancel();
    _back = null;
    // Also when it is still the page shown: one before may be on its way
    // out, and stays so while the phone is locked.
    _showPage(_home);
  }

  /// Whether this screen keeps the phone's screen on now.
  bool _awake = false;

  /// Null until the battery was read: not dimmed before that.
  bool? _charging;

  /// Something is open above this screen (the phone check, a note).
  bool _covered = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final covered = ModalRoute.of(context)?.isCurrent == false;
    if (_covered && !covered) _touchedAt = widget.controller.now;
    _covered = covered;
    // A screen reader's taps do not count as touches: never dim then.
    _screenReader = MediaQuery.accessibleNavigationOf(context);
    _updateAwake();
  }

  bool _screenReader = false;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Back from another app or the lock screen.
    if (state == AppLifecycleState.resumed) _onTouch();
  }

  void _setAwake(bool on) {
    if (on == _awake) return;
    _awake = on;
    widget.keepScreenOn?.call(on).catchError((_) {});
  }

  bool _dim = false;
  DateTime? _touchedAt;

  void _setDim(bool dim) {
    if (dim == _dim) return;
    setState(() => _dim = dim);
    widget.dimScreen?.call(dim).catchError((_) {});
  }

  void _updateAwake() {
    final view = widget.controller.view;
    final now = widget.controller.now;
    final charging = _charging ?? widget.charging != null;
    _setAwake(OnRoadScreen.keepsAwake(view, charging: _charging ?? false));
    final touched = _touchedAt;
    _setDim(
      !_covered &&
          !_screenReader &&
          // Without connection the bus may have left already.
          !widget.controller.offline &&
          (touched == null || now.difference(touched) >= OnRoadScreen.brightAfterTouch) &&
          OnRoadScreen.dims(view, charging: charging, now: now),
    );
  }

  void _onTouch() {
    _touchedAt = widget.controller.now;
    _setDim(false);
    // The cue is in the car: another page stays while it is touched.
    if (_inCar && _page != _home) _onPage(_page);
  }

  Future<void> _readCharging() async {
    final read = widget.charging;
    if (read == null) return;
    bool charging;
    try {
      charging = await read();
    } on Object {
      charging = false;
    }
    if (!mounted) return;
    _charging = charging;
    _updateAwake();
  }

  @override
  void didUpdateWidget(OnRoadScreen old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      old.controller.removeListener(_checkCue);
      widget.controller.addListener(_checkCue);
      _cue = null;
      _checkCue();
    }
    if (old.carInFront != widget.carInFront) {
      old.carInFront?.removeListener(_goHome);
      widget.carInFront?.addListener(_goHome);
    }
  }

  @override
  void dispose() {
    _tick?.cancel();
    _back?.cancel();
    widget.controller.removeListener(_checkCue);
    widget.carInFront?.removeListener(_goHome);
    _pages.dispose();
    WidgetsBinding.instance.removeObserver(this);
    _setAwake(false);
    if (_dim) widget.dimScreen?.call(false).catchError((_) {});
    super.dispose();
  }

  /// The next-stop cue, as far as it matters for the view shown: which
  /// stop, and whether the bus stands or drives. Waiting and "go when
  /// ready" count the same: the clock alone does not pull the list away.
  static String? _cueOf(RoadView? v) {
    if (v == null) return null;
    final standing = !v.onTheWay && v.ring != RingMode.toFirstStop;
    return '${v.ringStop?.sequence} $standing';
  }

  static bool _nearOf(RoadView? v) => v != null && v.ring == RingMode.driving && (v.ringStop?.state == StopState.approaching || v.fill >= 0.85);

  void _checkCue() {
    _updateAwake();
    _closeMapsWhenMoving();
    final view = widget.controller.view;
    if (view == null) {
      // The pages go away; they come back on the first view.
      _page = _home;
      _back?.cancel();
      _back = null;
    }
    final cue = _cueOf(view);
    final near = _nearOf(view);
    final changed = (_cue != null && cue != _cue) || (near && !_near);
    _cue = cue;
    _near = near;
    // With the map in the car, the cue is there.
    if (changed && !_inCar && _page != 0) _showPage(0);
  }

  /// Pages that come (back) on the screen start with [_home].
  void _openPages() {
    if (_pages.hasClients) return;
    _page = _home;
    if (_pages.initialPage == _home) return;
    final old = _pages;
    _pages = PageController(initialPage: _home);
    WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
  }

  void _showPage(int page) {
    if (!_pages.hasClients) return;
    _pages.animateToPage(page, duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
  }

  void _onPage(int page) {
    setState(() => _page = page);
    _back?.cancel();
    // Near a stop, the list stays only a moment: the cue matters now.
    final shownFor = _near && !_inCar ? OnRoadScreen.listShownNearStop : OnRoadScreen.listShownFor;
    _back = page == _home ? null : Timer(shownFor, () => _showPage(_home));
  }

  /// Scrolling the list: it stays a while longer.
  void _stillLooking() {
    if (_page != 0) _onPage(_page);
  }

  /// No buttons while the bus moves (ながら運転): the shift details are
  /// offered at stops, and whenever the screen cannot tell (position
  /// missing, off route, no connection).
  bool get _stopped => !widget.controller.moving;

  /// The shift details: at stops, and whenever the screen cannot tell;
  /// while the bus moves, a calm line instead (the way out stays visible).
  VoidCallback? get _onDetails {
    final open = widget.onShiftDetails;
    if (open == null) return null;
    if (_stopped || !widget.holdWhileMoving) return open;
    return _whenStopped;
  }

  /// Directions to the trip's destination in Google Maps (vehicle-app#182):
  /// at stops only, like the shift details, and after a short note that
  /// Crew keeps sending positions and that Google plans for cars.
  ///
  /// The note closes by itself when the bus starts moving (nothing to read
  /// while driving), and nothing opens when the trip changed meanwhile.
  VoidCallback? _onMaps(String tripId, int sequence, String destination) {
    final open = widget.openMaps;
    if (open == null) return null;
    if (!_stopped && widget.holdWhileMoving) return _whenStopped;
    return () async {
      final go = await showDialog<bool>(
        context: context,
        builder: (c) {
          _mapsDialog = c;
          return AlertDialog(
            title: Text(c.l10n.roadMapsTitle),
            content: Text(c.l10n.roadMapsBody(destination)),
            actions: [
              TextButton(onPressed: () => Navigator.pop(c, false), child: Text(c.l10n.cancelButton)),
              FilledButton(key: const Key('road-maps-open'), onPressed: () => Navigator.pop(c, true), child: Text(c.l10n.roadMapsOpen)),
            ],
          );
        },
      );
      _mapsDialog = null;
      if (go != true || !mounted) return;
      final trip = widget.controller.trip;
      final uri = trip?.id == tripId && mapsDestination(trip!)?.sequence == sequence ? googleMapsDirections(trip) : null;
      if (uri == null || (!_stopped && widget.holdWhileMoving)) return;
      final opened = await open(uri);
      if (opened || !mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(SnackBar(content: Text(context.l10n.roadMapsFailed)));
    };
  }

  /// The Google Maps note while it is shown.
  BuildContext? _mapsDialog;

  /// The bus started moving: the note goes away (nothing to read while
  /// driving).
  void _closeMapsWhenMoving() {
    final dialog = _mapsDialog;
    if (dialog == null || _stopped || !widget.holdWhileMoving || !dialog.mounted) return;
    _mapsDialog = null;
    Navigator.pop(dialog, false);
  }

  /// While the bus moves: a calm line that the button works at stops.
  void _whenStopped() {
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(SnackBar(key: const Key('road-when-stopped'), content: Text(context.l10n.roadMenuWhenStopped)));
  }

  /// One phone check at a time (a quick double tap pushes it once).
  bool _checkOpen = false;

  VoidCallback? get _onDash {
    final open = widget.onPhoneCheck;
    if (open == null || !_stopped) return null;
    return () async {
      if (_checkOpen) return;
      _checkOpen = true;
      try {
        await open();
      } finally {
        if (mounted) _checkOpen = false;
      }
    };
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) => Listener(
        onPointerDown: (_) => _onTouch(),
        child: Stack(
          children: [
            Scaffold(
              appBar: AppBar(
                title: BrandTitle(l.roadTitle),
                actions: [
                  // A dashboard clock, 24 h: the time of day only, nothing counted.
                  // At most twice the size, so that it leaves room for the title
                  // at the largest text sizes (vehicle-app#142).
                  Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: MediaQuery.withClampedTextScaling(
                        maxScaleFactor: 2,
                        child: Text(
                          planTime(widget.controller.now),
                          key: const Key('road-clock'),
                          style: Theme.of(context).textTheme.titleMedium?.copyWith(color: context.brand.textMuted),
                        ),
                      ),
                    ),
                  ),
                  ?_mapsButton(context),
                  if (widget.onShiftDetails != null)
                    IconButton(
                      key: const Key('road-shift-details'),
                      tooltip: l.roadShiftDetails,
                      icon: widget.newNotices && (_stopped || !widget.holdWhileMoving)
                          ? Stack(
                              clipBehavior: Clip.none,
                              children: [
                                const Icon(Icons.badge_outlined),
                                Positioned(top: 0, right: 0, child: MenuDot(key: const Key('road-notices-dot'), label: l.noticeNew)),
                              ],
                            )
                          : const Icon(Icons.badge_outlined),
                      onPressed: _onDetails,
                    ),
                ],
              ),
              body: SafeArea(
                child: Builder(
                  builder: (context) {
                    final view = widget.controller.view;
                    if (view == null) return const Center(child: CircularProgressIndicator());
                    final columns = roadColumns(MediaQuery.sizeOf(context), map: widget.map != null);
                    if (columns > 1) return _side(view, columns);
                    _openPages();
                    return Column(
                      children: [
                        Expanded(
                          child: PageView(
                            key: const Key('road-pages'),
                            controller: _pages,
                            onPageChanged: _onPage,
                            // Each page keeps its own screen reader items, as
                            // before the swipe (a page would merge them into one).
                            children: [
                              Semantics(
                                explicitChildNodes: true,
                                child: _RoadBody(view: view, controller: widget.controller, onDash: _onDash, recording: widget.recording, onFinishRecording: widget.onFinishRecording, test: widget.test),
                              ),
                              Semantics(
                                explicitChildNodes: true,
                                child: StopListView(view: view, onDetails: _onDetails, onScroll: _stillLooking),
                              ),
                              if (widget.map != null)
                                Semantics(
                                  explicitChildNodes: true,
                                  child: RoadMapView(view: view, controller: widget.controller, map: widget.map!),
                                ),
                            ],
                          ),
                        ),
                        PageDots(
                          page: _page,
                          labels: [context.l10n.roadViewDriving, context.l10n.roadViewStops, if (widget.map != null) context.l10n.roadViewMap],
                          onTap: _showPage,
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
            // The touch that wakes a dim screen presses nothing below it.
            if (_dim) const Positioned.fill(child: Listener(key: Key('road-dim'), behavior: HitTestBehavior.opaque)),
          ],
        ),
      ),
    );
  }

  Widget? _mapsButton(BuildContext context) {
    final trip = widget.controller.trip;
    if (widget.openMaps == null || trip == null) return null;
    if (googleMapsDirections(trip) == null) return null;
    final name = mapsDestination(trip)!.label(Localizations.localeOf(context).languageCode);
    final destination = name.trim().isNotEmpty
        ? name
        : trip.openFrom == null
        ? context.l10n.roadMapsLastStop
        : stopName(context, mapsDestination(trip)!, trip.openFrom! - 1);
    return IconButton(
      key: const Key('road-open-maps'),
      tooltip: context.l10n.roadOpenMaps,
      icon: const Icon(Icons.directions_outlined),
      onPressed: _onMaps(trip.id, mapsDestination(trip)!.sequence, destination),
    );
  }

  /// The views side by side on a tablet (vehicle-app#128): the driving view
  /// first, then the map (or the stop list without a map), and with three
  /// columns the stop list last. Nothing to swipe and nothing hidden, so
  /// the timers that bring the driving view back have nothing to do.
  Widget _side(RoadView view, int columns) {
    // Turned from a phone-sized layout on another page: back to the start,
    // so that a narrower window later opens on the driving view. (The
    // PageView keeps no page of its own: it has no PageStorageKey.)
    if (_page != 0) {
      _page = 0;
      _back?.cancel();
      _back = null;
    }
    final driving = _RoadBody(view: view, controller: widget.controller, onDash: _onDash, recording: widget.recording, onFinishRecording: widget.onFinishRecording, test: widget.test);
    final stops = StopListView(view: view, onDetails: _onDetails);
    final map = widget.map;
    final views = <(int, Widget)>[
      (5, driving),
      if (map != null) (6, RoadMapView(view: view, controller: widget.controller, map: map)),
      if (map == null || columns > 2) (4, stops),
    ];
    final line = context.brand.border;
    return Row(
      key: const Key('road-side'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, (flex, child)) in views.indexed) ...[
          if (i > 0) VerticalDivider(width: 1, thickness: 1, color: line),
          Expanded(
            flex: flex,
            child: Semantics(explicitChildNodes: true, child: child),
          ),
        ],
      ],
    );
  }
}

/// How many on-the-road views stand side by side at this screen size
/// (vehicle-app#128): one on phones (they swipe, also in landscape), two on
/// tablets, three on large tablets in landscape when there is a map.
int roadColumns(Size size, {required bool map}) {
  // A wide, low car screen (1920 × 720 at 1.5, 1280 × 480 dp) is no phone.
  final wide = size.width >= roadThreeColumns && size.width > size.height;
  if (!wide && (size.shortestSide < roadTabletShortest || size.width < roadTwoColumns)) return 1;
  if (map && size.width >= roadThreeColumns && size.width > size.height) return 3;
  return 2;
}

/// The shortest side of a tablet, in dp; phones stay below it also in
/// landscape.
const double roadTabletShortest = 600;

/// The width from which two views stand side by side, in dp (a 10-inch
/// tablet in portrait, about 800).
const double roadTwoColumns = 720;

/// The width from which the stop list gets a third column, in dp (a
/// 10-inch tablet in landscape, about 1280; a car's centre screen).
const double roadThreeColumns = 1100;

class _RoadBody extends StatefulWidget {
  const _RoadBody({required this.view, required this.controller, this.onDash, this.recording, this.onFinishRecording, this.test = false});

  final bool test;

  final RouteRecording? recording;
  final VoidCallback? onFinishRecording;

  final RoadView view;
  final RoadController controller;
  final VoidCallback? onDash;

  @override
  State<_RoadBody> createState() => _RoadBodyState();
}

class _RoadBodyState extends State<_RoadBody> {
  /// The view is taller than the screen (large text on a small phone,
  /// vehicle-app#139): the notice moves up under the heading, so that it is
  /// never hidden below the part the driver sees.
  bool _tall = false;

  bool _onMetrics(ScrollMetricsNotification n) {
    final tall = n.metrics.maxScrollExtent > 0;
    if (tall != _tall) setState(() => _tall = tall);
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final view = widget.view;
    final controller = widget.controller;
    final onDash = widget.onDash;
    final l = context.l10n;
    final lang = Localizations.localeOf(context).languageCode;
    final theme = Theme.of(context);
    final bp = context.brand;
    final trip = view.trip;
    // Which stop is the last one is open while their order is.
    final lastName = trip.stops.isEmpty || trip.openFrom != null ? '' : stopName(context, trip.stops.last, trip.stops.length - 1);
    final recording = widget.recording;
    final heading = recording != null
        ? recordingHeading(l, recording, lang)
        : lastName.isNotEmpty ? l.roadTo(lastName) : i18nText(trip.name, lang);

    // One calm notice at a time, the most useful first.
    final String? said = trip.stale
        ? l.roadPositionMissing
        : trip.offRoute
        ? l.roadOffRoute
        : controller.signedOut
        ? l.roadSignedOut
        : controller.offline
        ? (controller.followsPhone
              ? l.roadOfflineFollowing
              : controller.keptAt != null ? l.roadOfflineKept(planTime(controller.keptAt!)) : l.roadOffline)
        : null;
    // With it, how many positions wait on the phone (vehicle-app#186).
    final kept = positionsKeptText(l, controller);
    final notice = kept == null ? said : [?said, kept].join('\n');

    final top = <Widget>[
      if (heading.isNotEmpty)
        Text(
          heading,
          style: theme.textTheme.titleMedium?.copyWith(color: bp.textMuted),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
    ];
    final bottom = <Widget>[
      StopStrip(view: view),
      const SizedBox(height: 4),
      Text(
        l.roadStopsLeft(view.stopsLeft),
        style: theme.textTheme.titleMedium?.copyWith(color: bp.textMuted),
        textAlign: TextAlign.center,
      ),
      if (recording != null && widget.onFinishRecording != null && trip.active && view.ring == RingMode.lastStop)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: FilledButton(key: const Key('road-finish-recording'), onPressed: widget.onFinishRecording, child: Text(l.recordEnd)),
        ),
    ];
    final dash = StatusDash(status: RoadStatus.of(controller), onTap: onDash, showRiders: recording == null && !widget.test, showConnection: !widget.test);
    final noticeBox = notice == null ? null : Notice(text: notice, tone: NoticeTone.attention, margin: EdgeInsets.only(top: _tall ? 4 : 12, bottom: _tall ? 8 : 0));
    final noticeTop = _tall ? noticeBox : null;
    final noticeEnd = _tall ? null : noticeBox;

    return NotificationListener<ScrollMetricsNotification>(
      onNotification: _onMetrics,
      child: LayoutBuilder(
      builder: (context, box) {
        final landscape = box.maxWidth > box.maxHeight;
        if (landscape) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: Row(
              children: [
                // The dash under the ring, so that the right side keeps room
                // for a notice.
                Expanded(
                  child: Column(
                    children: [
                      Expanded(child: Center(child: NextStopRing(view: view))),
                      const SizedBox(height: 8),
                      dash,
                    ],
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [...top, ?noticeTop, const SizedBox(height: 12), ...bottom, ?noticeEnd],
                    ),
                  ),
                ),
              ],
            ),
          );
        }
        // The ring takes the room left. When large text leaves less than
        // [NextStopRing.minSize] (vehicle-app#139), the view scrolls instead
        // of cutting off the dash or a notice.
        return CustomScrollView(
          key: const Key('road-driving-scroll'),
          physics: const ClampingScrollPhysics(),
          slivers: [
            SliverFillRemaining(
              hasScrollBody: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ...top,
                    ?noticeTop,
                    Expanded(
                      // The height counts only when measuring the column;
                      // laid out, the ring gets all the room left.
                      child: SizedBox(
                        height: NextStopRing.minSize,
                        child: Center(child: NextStopRing(view: view)),
                      ),
                    ),
                    ...bottom,
                    const SizedBox(height: 8),
                    dash,
                    ?noticeEnd,
                  ],
                ),
              ),
            ),
          ],
        );
      },
      ),
    );
  }
}

/// Small dots under the views, so drivers find the swipe; a tap shows the
/// view too.
class PageDots extends StatelessWidget {
  const PageDots({super.key, required this.page, required this.labels, required this.onTap});

  final int page;
  final List<String> labels;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    final bp = context.brand;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var i = 0; i < labels.length; i++)
          Semantics(
            button: true,
            selected: i == page,
            label: labels[i],
            onTap: () => onTap(i),
            excludeSemantics: true,
            child: InkWell(
              key: Key('road-page-dot-$i'),
              onTap: () => onTap(i),
              customBorder: const CircleBorder(),
              child: SizedBox(
                // A wide target around a small dot; low, as phones in
                // landscape have little height to spare.
                width: 48,
                height: 24,
                child: Center(
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    width: i == page ? 22 : 8,
                    height: 8,
                    decoration: BoxDecoration(color: i == page ? bp.primary : bp.border, borderRadius: BorderRadius.circular(4)),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// "124 positions kept, sent when there is signal" while the last call
/// failed (vehicle-app#186); null: nothing to say.
String? positionsKeptText(AppLocalizations l, RoadController? road) {
  final n = road?.keptPositions ?? 0;
  return road != null && road.offline && !road.signedOut && n > 0 ? l.positionsKept(n) : null;
}

/// A time of day as on a dashboard clock or a timetable: 24 h, `08:35`.
String planTime(DateTime t) => DateFormat('HH:mm').format(t.toLocal());

/// The stop's name, or "Stop 3" when the viewer may not see it.
String stopName(BuildContext context, RoadStop stop, int index) {
  final name = stop.label(Localizations.localeOf(context).languageCode);
  return name.isNotEmpty ? name : context.l10n.roadStopNumber(index + 1);
}

/// The names of the stops whose order is open, in one line.
String openStopNames(BuildContext context, RoadTrip trip) {
  final from = trip.openFrom ?? trip.stops.length;
  final names = [for (var i = from; i < trip.stops.length; i++) stopName(context, trip.stops[i], i)];
  return names.join(Localizations.localeOf(context).languageCode == 'ja' ? '・' : ', ');
}

/// What the status dash shows, from what the screen already has (the last
/// engine check and whether the last call went through).
class RoadStatus {
  const RoadStatus({required this.location, required this.connection, required this.riders, this.ridersKnown = true});

  factory RoadStatus.of(RoadController c) {
    final check = c.check;
    final trip = c.trip;
    final connection = check != null && !c.offline;
    return RoadStatus(
      connection: connection,
      // Only what the engine said just now: not while the position is
      // missing or the last call failed.
      location: connection && check.positionStatus == 'received' && trip?.stale != true,
      riders: connection && check.ridersStatus == 'visible' && trip?.stale != true,
      ridersKnown: connection && check.ridersStatus != 'unknown',
    );
  }

  /// The engine receives this bus's position.
  final bool location;

  /// The last call to Buspilot went through.
  final bool connection;

  /// Riders can see the bus.
  final bool riders;

  /// The engine could tell whether riders see the bus (else "checking").
  final bool ridersKnown;
}

/// Three large icons instead of text: location, connection, and whether
/// riders can see the bus. Fine is a filled teal circle; waiting is an
/// outlined grey circle with a small pause mark, so that the state shows
/// by shape as well as colour. Never red. The words are for screen
/// readers only. [onTap] (the phone check) is null while the bus moves.
class StatusDash extends StatelessWidget {
  const StatusDash({super.key, required this.status, this.onTap, this.showRiders = true, this.showConnection = true});

  /// False for a test drive, which needs none.
  final bool showConnection;

  /// False for a drive riders never see.
  final bool showRiders;

  final RoadStatus status;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final items = [
      (
        const Key('dash-location'),
        status.location,
        Icons.location_on,
        Icons.location_on_outlined,
        null,
        status.location ? l.roadDashLocationOk : l.roadDashLocationWaiting,
      ),
      if (showConnection) (
        const Key('dash-connection'),
        status.connection,
        Icons.signal_cellular_alt,
        Icons.signal_cellular_alt,
        null,
        status.connection ? l.roadDashConnectionOk : l.roadDashConnectionWaiting,
      ),
      if (showRiders) (
        const Key('dash-riders'),
        status.riders,
        Icons.directions_bus,
        Icons.directions_bus_outlined,
        Icons.visibility,
        status.riders ? l.roadRiders : (status.ridersKnown ? l.roadDashRidersWaiting : l.roadDashRidersUnknown),
      ),
    ];
    final row = Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (final (key, ok, filled, outlined, mark, label) in items)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Semantics(
              container: true,
              label: label,
              child: _DashIcon(key: key, ok: ok, icon: ok ? filled : outlined, mark: mark),
            ),
          ),
      ],
    );
    if (onTap == null) return row;
    return Semantics(
      button: true,
      onTapHint: l.roadDashOpenCheck,
      child: InkWell(
        key: const Key('dash-open-check'),
        borderRadius: BorderRadius.circular(cardRadius),
        onTap: onTap,
        child: Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: row),
      ),
    );
  }
}

class _DashIcon extends StatelessWidget {
  const _DashIcon({super.key, required this.ok, required this.icon, this.mark});

  final bool ok;
  final IconData icon;

  /// A small sign on the icon (the "visible" eye on the riders' bus).
  final IconData? mark;

  static const double size = 52;

  @override
  Widget build(BuildContext context) {
    final bp = context.brand;
    final fg = ok ? bp.onPrimary : bp.unknown;
    return SizedBox.square(
      dimension: size + 8,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: 4,
            top: 4,
            child: Container(
              width: size,
              height: size,
              decoration: BoxDecoration(
                color: ok ? bp.primary : bp.surface,
                shape: BoxShape.circle,
                border: ok ? null : Border.all(color: bp.unknown, width: 2),
              ),
              child: Icon(icon, color: fg, size: 28),
            ),
          ),
          if (mark != null)
            Positioned(
              right: 0,
              top: 0,
              child: _Badge(icon: mark!, filled: ok, bp: bp),
            ),
          // Waiting: a small pause mark, the shape tells it without colour.
          if (!ok)
            Positioned(
              key: const Key('dash-waiting-mark'),
              right: 0,
              bottom: 0,
              child: _Badge(icon: Icons.pause, filled: false, bp: bp),
            ),
        ],
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.icon, required this.filled, required this.bp});

  final IconData icon;
  final bool filled;
  final BuspilotColors bp;

  @override
  Widget build(BuildContext context) => Container(
    width: 22,
    height: 22,
    decoration: BoxDecoration(
      color: filled ? bp.primaryStrong : bp.surface,
      shape: BoxShape.circle,
      border: Border.all(color: filled ? bp.surface : bp.unknown, width: 1.5),
    ),
    child: Icon(icon, size: 14, color: filled ? bp.onPrimary : bp.unknown),
  );
}

/// The ring for the next stop: it fills on the way there, and while the bus
/// waits at a stop until its departure time. Full means "go when ready";
/// it never counts down against the driver.
class NextStopRing extends StatelessWidget {
  const NextStopRing({super.key, required this.view, this.maxSize = 300});

  final RoadView view;
  final double maxSize;

  /// The smallest ring the driving view keeps; below it, the view scrolls.
  static const double minSize = 220;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final bp = context.brand;
    final theme = Theme.of(context);
    final stop = view.ringStop;
    final index = stop == null ? 0 : view.trip.stops.indexOf(stop);
    final name = stop == null ? '' : stopName(context, stop, index);
    // Planned times only, as the timetable says; never compared with now.
    final departs = view.departsAt == null ? null : l.roadDeparts(planTime(view.departsAt!));
    final arrival = stop == null || !view.trip.asPlanned(index) ? null : stop.scheduledArrival ?? stop.scheduledDeparture;
    final (String small, String big, String? below, Color color) = switch (view.ring) {
      RingMode.driving => (l.roadNextStop, name, arrival == null ? null : l.roadPlannedArrival(planTime(arrival)), bp.primary),
      // Any of the open stops, none before the others.
      RingMode.anyOrder => (l.roadNextStops, l.roadAnyOrder, openStopNames(context, view.trip), bp.primary),
      RingMode.toFirstStop => (l.roadToFirstStop, name, departs, bp.unknown),
      RingMode.wait => (name, l.roadWait, departs, bp.primary),
      RingMode.go => (name, l.roadGo, departs, bp.onTime),
      RingMode.lastStop => (name, l.roadLastStop, null, bp.onTime),
    };
    return LayoutBuilder(
      builder: (context, box) {
        final size = math.min(maxSize, math.min(box.maxWidth, box.maxHeight.isFinite ? box.maxHeight : maxSize));
        final stroke = (size * 0.07).clamp(10.0, 22.0);
        final bigSize = (size * 0.11).clamp(20.0, 34.0);
        final inset = stroke + size * 0.08;
        return Semantics(
          key: Key('ring-${view.ring.name}'),
          label: [small, big, ?below].where((t) => t.isNotEmpty).join(', '),
          excludeSemantics: true,
          child: SizedBox.square(
            dimension: size,
            child: CustomPaint(
              painter: _RingPainter(fill: view.fill, color: color, track: bp.border, stroke: stroke),
              child: Padding(
                padding: EdgeInsets.all(inset),
                // Large text shrinks to fit inside the ring (vehicle-app#139).
                // Laid out up to 1.5 times wider first, so that most labels
                // are shrunk whole instead of cut off with "…".
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: SizedBox(
                    width: math.max(0, size - 2 * inset) * (MediaQuery.textScalerOf(context).scale(16) / 16).clamp(1.0, 1.5),
                    child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (small.isNotEmpty)
                      Text(
                        small,
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium?.copyWith(color: bp.textMuted),
                      ),
                    Text(
                      big,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.displaySmall?.copyWith(fontSize: bigSize, height: 1.25, color: bp.text),
                    ),
                    if (below != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          below,
                          textAlign: TextAlign.center,
                          maxLines: view.ring == RingMode.anyOrder ? 2 : null,
                          overflow: view.ring == RingMode.anyOrder ? TextOverflow.ellipsis : null,
                          style: theme.textTheme.titleMedium?.copyWith(color: bp.textMuted),
                        ),
                      ),
                  ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({required this.fill, required this.color, required this.track, required this.stroke});

  final double fill;
  final Color color;
  final Color track;
  final double stroke;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(stroke / 2);
    final base = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..color = track;
    canvas.drawArc(rect, 0, 2 * math.pi, false, base);
    if (fill <= 0) return;
    final arc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = fill >= 1 ? StrokeCap.butt : StrokeCap.round
      ..color = color;
    canvas.drawArc(rect, -math.pi / 2, 2 * math.pi * fill.clamp(0.0, 1.0), false, arc);
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.fill != fill || old.color != color || old.track != track || old.stroke != stroke;
}

/// The trip's stops on a line with the bus where it is. Long routes show a
/// moving window ([StripLayout]): the done stops as one filled segment, the
/// next stop (marked) and the three after it, a gap, and the final stop.
class StopStrip extends StatelessWidget {
  const StopStrip({super.key, required this.view});

  final RoadView view;

  static const double height = 64;
  static const double dotRadius = 9;
  static const double _bus = 40;

  /// Below the bus, so that the bus never hides a stop's dot.
  static const double _lineFromBottom = 14;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final bp = context.brand;
    final stops = view.trip.stops;
    final layout = StripLayout.of(view);
    final slots = layout.slots;
    // The screen reader counts every stop reached (the one the bus stands at
    // too); the "12 done" label counts the stops before the current one, as
    // the current stop has its own dot.
    final passed = stops.where((s) => s.reached).length;
    final theme = Theme.of(context);
    final labelStyle = theme.textTheme.bodyMedium?.copyWith(color: bp.textMuted);
    final done = layout.doneCount;
    final left = done > 0 ? l.roadStopsDone(done) : (stops.isEmpty ? '' : stopName(context, stops.first, 0));
    // One stop after the next one has its place.
    final right = (view.trip.openFrom ?? stops.length) < stops.length - 1 ? l.roadAnyOrder : stops.length < 2 ? '' : stopName(context, stops.last, stops.length - 1);
    return Semantics(
      label: l.roadStripLabel(passed, stops.length),
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: height,
            child: LayoutBuilder(
              builder: (context, box) {
                const pad = _bus / 2;
                final xs = _positions(slots, box.maxWidth, pad);
                double at(double slot) {
                  if (xs.isEmpty) return box.maxWidth / 2;
                  final s = slot.clamp(0.0, xs.length - 1.0);
                  final i = s.floor();
                  return i >= xs.length - 1 ? xs.last : xs[i] + (xs[i + 1] - xs[i]) * (s - i);
                }

                final busX = at(layout.busSlot);
                // The gap chip fits between its neighbours' dots on narrow
                // phones; its text shrinks to fit at large text sizes.
                final step = xs.length > 1 ? xs.last - xs[xs.length - 2] : 56.0;
                final chipW = (2 * step - 2 * dotRadius - 6).clamp(30.0, 56.0);
                final lineY = height - _lineFromBottom;
                return Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned.fill(
                      child: CustomPaint(
                        painter: _StripPainter(
                          kinds: [for (final s in slots) s.kind],
                          reached: [for (final s in slots) s.index != null && stops[s.index!].reached],
                          xs: xs,
                          next: layout.nextSlot,
                          busX: busX,
                          pad: pad,
                          lineY: lineY,
                          done: bp.primary,
                          ahead: bp.border,
                          dotAhead: bp.unknown,
                          surface: bp.surface,
                        ),
                      ),
                    ),
                    for (var i = 0; i < slots.length; i++)
                      if (slots[i].kind == StripSlotKind.gap)
                        Positioned(
                          key: const Key('strip-gap'),
                          left: xs[i] - chipW / 2,
                          width: chipW,
                          top: lineY - 14,
                          height: 28,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: bp.background,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: bp.border, width: 1.5),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 4),
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(l.roadMoreStops(slots[i].count), style: theme.textTheme.labelLarge?.copyWith(color: bp.textMuted), maxLines: 1),
                              ),
                            ),
                          ),
                        ),
                    Positioned(
                      key: const Key('strip-bus'),
                      left: busX - _bus / 2,
                      top: 0,
                      width: _bus,
                      height: _bus,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: bp.primary,
                          shape: BoxShape.circle,
                          border: Border.all(color: bp.surface, width: 3),
                        ),
                        child: Icon(Icons.directions_bus, color: bp.onPrimary, size: 22),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
          Row(
            children: [
              Expanded(
                child: Text(left, key: const Key('strip-left'), style: labelStyle, maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(right, key: const Key('strip-right'), style: labelStyle, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.end),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// The x of each slot. The done segment takes a fixed share at the left;
  /// the other slots are spread evenly after it.
  static List<double> _positions(List<StripSlot> slots, double width, double pad) {
    final n = slots.length;
    if (n == 0) return const [];
    final w = width - 2 * pad;
    if (n == 1) return [pad + w / 2];
    if (slots.first.kind != StripSlotKind.done) {
      final step = w / (n - 1);
      return [for (var i = 0; i < n; i++) pad + i * step];
    }
    final doneEnd = pad + math.max(40.0, w * 0.18);
    final step = (width - pad - doneEnd) / (n - 1);
    return [for (var i = 0; i < n; i++) doneEnd + i * step];
  }
}

class _StripPainter extends CustomPainter {
  _StripPainter({
    required this.kinds,
    required this.reached,
    required this.xs,
    required this.next,
    required this.busX,
    required this.pad,
    required this.lineY,
    required this.done,
    required this.ahead,
    required this.dotAhead,
    required this.surface,
  });

  final List<StripSlotKind> kinds;
  final List<bool> reached;
  final List<double> xs;
  final int next;
  final double busX;
  final double pad;
  final double lineY;
  final Color done;
  final Color ahead;
  final Color dotAhead;
  final Color surface;

  @override
  void paint(Canvas canvas, Size size) {
    if (xs.isEmpty) return;
    final y = lineY;
    final hasDone = kinds.first == StripSlotKind.done;
    final start = hasDone ? pad : xs.first;
    final line = Paint()
      ..strokeWidth = 8
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(start, y), Offset(xs.last, y), line..color = ahead);
    if (busX > start) canvas.drawLine(Offset(start, y), Offset(busX, y), line..color = done);
    // The done stops: one wide filled segment.
    if (hasDone) {
      canvas.drawRRect(RRect.fromLTRBR(pad - 4, y - 8, xs.first, y + 8, const Radius.circular(8)), Paint()..color = done);
    }
    // A small pointer from the bus down to the line.
    canvas.drawCircle(Offset(busX, y), 7, Paint()..color = done);
    const r = StopStrip.dotRadius;
    for (var i = 0; i < xs.length; i++) {
      if (kinds[i] != StripSlotKind.stop && kinds[i] != StripSlotKind.finalStop) continue;
      final c = Offset(xs[i], y);
      if (reached[i]) {
        canvas.drawCircle(c, r, Paint()..color = done);
      } else {
        canvas.drawCircle(c, r, Paint()..color = surface);
        canvas.drawCircle(
          c,
          r,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = i == next ? 4 : 2.5
            ..color = i == next ? done : dotAhead,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_StripPainter old) =>
      old.next != next ||
      old.busX != busX ||
      old.pad != pad ||
      old.lineY != lineY ||
      old.done != done ||
      old.ahead != ahead ||
      old.dotAhead != dotAhead ||
      old.surface != surface ||
      !listEquals(old.kinds, kinds) ||
      !listEquals(old.reached, reached) ||
      !listEquals(old.xs, xs);
}
