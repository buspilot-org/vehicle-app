import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:material_ui/material_ui.dart';

import '../l10n/app_localizations.dart';
import 'brand/buspilot_tokens.dart';
import 'theme.dart' show brandFontFallback, brandFontFamily;

/// One cycle of the loop: the arc draws in and the dot settles at its end
/// (the bus arriving), a short hold, then the arc and dot fade back to the
/// faint ring, and it draws again. The draw is short (shorter than in the
/// rider app): crew open the app to start work, and once the app is ready
/// the splash ends after the current draw at most.
const splashDraw = Duration(milliseconds: 380);

/// The complete symbol stays this long before it clears and draws again.
const splashHold = Duration(milliseconds: 500);

/// The arc and dot fade back to the faint ring (no blinking). If the app is
/// ready while it fades, it turns back: the symbol is complete again sooner
/// than a whole new draw would take.
const splashClear = Duration(milliseconds: 320);

/// The wait before the first draw: the system launch screen (Android 12+) is
/// still fading out when Flutter reports its first frame, and the first
/// frames after start-up are often dropped. Measured on the emulator: with
/// 120 ms, half of the arc drew unseen.
const splashStartDelay = Duration(milliseconds: 250);

/// The fade into the app at the end (not after a tap: that ends it at once).
const splashFade = Duration(milliseconds: 100);

/// With reduce motion on, a calm 「読み込み中…」 line shows if loading takes
/// longer than this (without motion, nothing else says the app is working).
const splashLoadingTextAfter = Duration(seconds: 1);

/// With motion, the same line shows after this: a long load (a slow network)
/// then also says so in words, for screen readers too.
const splashLoadingTextAfterMotion = Duration(seconds: 3);

/// The splash ends after this (when the symbol is next complete) even if the
/// first screen has not loaded: a slow or stuck shift load, whose screen has
/// the menu (settings, set up again) and a calm loading line.
const splashGiveUp = Duration(seconds: 8);

/// Size of the symbol's tile, the same as the native launch screen (96 dp).
const splashSymbolSize = 96.0;

/// The splash background: the logo tile colour (asagi), in light and dark
/// mode, as the native launch screen.
const splashBackground = BuspilotColors.brandTile;

/// The wordmark under the symbol (see [CrewWordmark]).
const splashWordmarkAsset = 'assets/brand/wordmark-crew.png';

/// Whether the system asks for no motion: Android's animator scale set to
/// off (or the platform's reduce-motion flag).
bool reduceMotion(BuildContext context) =>
    MediaQuery.maybeDisableAnimationsOf(context) == true || View.of(context).platformDispatcher.accessibilityFeatures.reduceMotion;

/// The cold-start splash over the whole app: the brand symbol and the Crew
/// wordmark on the logo tile colour. The symbol loops while the app loads;
/// once it is ready the splash ends after the current draw (when the dot
/// has settled) and fades into the app. A tap ends it at once.
class SplashOverlay extends StatefulWidget {
  const SplashOverlay({super.key, required this.ready, required this.onDone});

  /// The app has loaded (what it shows next is ready).
  final bool ready;

  /// Called once when the splash is over; remove it then.
  final VoidCallback onDone;

  /// Completes once the first frame is on screen (widget tests never
  /// rasterize: they replace it).
  @visibleForTesting
  static Future<void> Function() firstFrameShown = () => WidgetsBinding.instance.waitUntilFirstFrameRasterized;

  @override
  State<SplashOverlay> createState() => _SplashOverlayState();
}

class _SplashOverlayState extends State<SplashOverlay> {
  // Times count from the first frame on screen, not from the first build: on
  // a slow phone the system launch screen stays up a while longer. (Not for
  // ever, should the engine never report it: a slow first frame on a cheap
  // phone can take over a second.)
  late final Future<void> _shown = SplashOverlay.firstFrameShown().timeout(const Duration(seconds: 2), onTimeout: () {});
  bool _fading = false;
  bool _done = false;
  Timer? _giveUp;

  /// Waited [splashGiveUp]: ends as if loaded (after the current draw).
  bool _givenUp = false;
  bool _precached = false;

  @override
  void initState() {
    super.initState();
    _shown.then((_) {
      if (mounted && !_done) {
        _giveUp = Timer(splashGiveUp, () {
          if (mounted && !_done) setState(() => _givenUp = true);
        });
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // With the real screen density (prepareSplash may run before it is known).
    if (!_precached) {
      _precached = true;
      precacheImage(const AssetImage(splashWordmarkAsset), context);
    }
  }

  @override
  void dispose() {
    _giveUp?.cancel();
    super.dispose();
  }

  void _settled() {
    if (_done || !mounted) return;
    // Without motion, no fade either.
    if (reduceMotion(context)) {
      _finish();
    } else if (!_fading) {
      setState(() => _fading = true);
    }
  }

  void _finish() {
    if (_done || !mounted) return;
    _done = true;
    _giveUp?.cancel();
    widget.onDone();
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: GestureDetector(
        key: const Key('splash'),
        behavior: HitTestBehavior.opaque,
        // A tap anywhere ends it at once (and goes no further).
        onTapDown: (_) => _finish(),
        // Screen readers: a double tap on the app's name ends it too
        // (SplashLockup.onTap).
        excludeFromSemantics: true,
        child: AnimatedOpacity(
            opacity: _fading ? 0 : 1,
            duration: splashFade,
            onEnd: () {
              if (_fading) _finish();
            },
            child: ColoredBox(
              color: splashBackground,
              child: SplashLockup(ready: widget.ready || _givenUp, start: _shown, onSettled: _settled, onTap: _finish, announce: true),
            ),
          ),
      ),
    );
  }
}

/// The app's screens with the splash over them while [splash] is true (the
/// MaterialApp builder). Screen readers see only the splash then.
class SplashFrame extends StatelessWidget {
  const SplashFrame({super.key, required this.splash, required this.ready, required this.onDone, this.child});

  final bool splash;
  final bool ready;
  final VoidCallback onDone;
  final Widget? child;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      // The screens stay first, so removing the splash does not rebuild them.
      // Their animations pause while hidden (the loading screen's loop).
      if (child != null)
        TickerMode(
          enabled: !splash,
          child: ExcludeSemantics(excluding: splash, child: child),
        ),
      if (splash) SplashOverlay(ready: ready, onDone: onDone),
    ],
  );
}

/// While the app loads (under the splash at first, alone if the splash was
/// tapped away or while setting up again): the same looping symbol and
/// wordmark as the splash, no spinner.
class LoadingSymbol extends StatelessWidget {
  const LoadingSymbol({super.key});

  @override
  Widget build(BuildContext context) => const AnnotatedRegion<SystemUiOverlayStyle>(
    value: SystemUiOverlayStyle.light,
    child: Scaffold(backgroundColor: splashBackground, body: SplashLockup()),
  );
}

enum _Phase { waiting, drawing, holding, clearing, returning, settled }

/// The symbol, looping while not [ready], and the Crew wordmark under it,
/// centred on the logo tile colour.
///
/// With [start] (the splash), the ring starts empty and the first draw
/// begins [splashStartDelay] after it completes; without it (the loading
/// screen) the symbol starts complete, as on the native launch screen, and
/// the loop goes on from the hold. Once [ready], the loop stops when the
/// symbol is complete next and calls [onSettled] once.
class SplashLockup extends StatefulWidget {
  const SplashLockup({super.key, this.ready = false, this.start, this.onSettled, this.onTap, this.announce = false});

  final bool ready;
  final Future<void>? start;
  final VoidCallback? onSettled;

  /// The screen reader's double tap on the app's name (the splash: ends it).
  final VoidCallback? onTap;

  /// The loading line is announced by screen readers (the splash; not the
  /// loading screen under it, else it is read twice when the splash ends).
  final bool announce;

  @override
  State<SplashLockup> createState() => _SplashLockupState();
}

class _SplashLockupState extends State<SplashLockup> with TickerProviderStateMixin {
  late final _draw = AnimationController(vsync: this, duration: splashDraw);
  late final _clear = AnimationController(vsync: this, duration: splashClear);
  late final _both = Listenable.merge([_draw, _clear]);
  _Phase _phase = _Phase.waiting;
  bool? _still;
  Timer? _timer;
  Timer? _textTimer;
  bool _showText = false;
  bool _settledCalled = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still = reduceMotion(context);
    if (_still != null) {
      // Motion turned off while loading: stop where it is, complete, and
      // the line after the shorter wait.
      if (still && _still == false) {
        _goStill();
        if (!_showText) _startTextTimer(splashLoadingTextAfter);
      }
      return;
    }
    _still = still;
    _startTextTimer(still ? splashLoadingTextAfter : splashLoadingTextAfterMotion);
    if (still) {
      _goStill();
      return;
    }
    final start = widget.start;
    if (start == null) {
      _draw.value = 1;
      _hold();
    } else {
      start.then((_) {
        if (!mounted || _still == true) return;
        _timer = Timer(splashStartDelay, _drawIn);
      });
    }
  }

  @override
  void didUpdateWidget(SplashLockup old) {
    super.didUpdateWidget(old);
    if (widget.ready && !old.ready) _onReady();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _textTimer?.cancel();
    _draw.dispose();
    _clear.dispose();
    super.dispose();
  }

  void _goStill() {
    _still = true;
    _timer?.cancel();
    _draw.stop();
    _clear.stop();
    _draw.value = 1;
    _clear.value = 0;
    _phase = _Phase.settled;
    if (widget.ready) _notifySettled();
  }

  void _startTextTimer(Duration after) {
    _textTimer?.cancel();
    _textTimer = Timer(after, () {
      if (mounted && !widget.ready) setState(() => _showText = true);
    });
  }

  void _drawIn() {
    if (!mounted || _still == true) return;
    _phase = _Phase.drawing;
    _clear.value = 0;
    _draw.forward(from: 0).whenCompleteOrCancel(() {
      if (!mounted || _phase != _Phase.drawing) return;
      widget.ready ? _settle() : _hold();
    });
  }

  void _hold() {
    _phase = _Phase.holding;
    _timer = Timer(splashHold, () {
      if (!mounted || _still == true || _phase != _Phase.holding) return;
      _phase = _Phase.clearing;
      _clear.forward(from: 0).whenCompleteOrCancel(() {
        if (!mounted || _phase != _Phase.clearing) return;
        _drawIn();
      });
    });
  }

  void _onReady() {
    switch (_phase) {
      case _Phase.holding:
        _timer?.cancel();
        _settle();
      case _Phase.clearing:
        // Turn back: the symbol is complete again sooner than a new draw.
        _phase = _Phase.returning;
        _clear.reverse().whenCompleteOrCancel(() {
          if (mounted && _phase == _Phase.returning) _settle();
        });
      case _Phase.settled:
        _textTimer?.cancel();
        if (_showText) setState(() => _showText = false);
        _notifySettled();
      case _Phase.waiting || _Phase.drawing || _Phase.returning:
        // The draw (or the turn back) ends with the dot settled, then it stops.
        break;
    }
  }

  void _settle() {
    _phase = _Phase.settled;
    _notifySettled();
  }

  void _notifySettled() {
    if (_settledCalled) return;
    _settledCalled = true;
    // Not during a build: ending the splash removes it from its parent.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onSettled?.call();
    });
  }

  @override
  Widget build(BuildContext context) {
    final text = Localizations.of<AppLocalizations>(context, AppLocalizations);
    // The symbol exactly in the middle of the screen, where the system
    // launch screen has it, so it does not move at the handover; the
    // wordmark and the line hang below it.
    return LayoutBuilder(
      builder: (context, box) => Stack(
        fit: StackFit.expand,
        children: [
          Center(
            // A single image for screen readers: the app's name; a double
            // tap on it ends the splash.
            child: Semantics(
              container: true,
              image: true,
              label: text?.appTitle ?? 'Buspilot Crew',
              onTap: widget.onTap,
              child: AnimatedBuilder(
                animation: _both,
                builder: (context, _) => SplashSymbol.at(_draw.value, fade: 1 - _clear.value),
              ),
            ),
          ),
          // Below the symbol, unbounded: on a low landscape screen the line
          // may run off the bottom, but nothing overflows.
          Positioned(
            top: box.maxHeight / 2 + splashSymbolSize / 2 + CrewWordmark.gap,
            left: 16,
            right: 16,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const ExcludeSemantics(child: CrewWordmark()),
                if (_showText)
                  Padding(
                    padding: const EdgeInsets.only(top: 20),
                    child: Semantics(
                      container: true,
                      liveRegion: widget.announce,
                      child: Text(
                        text?.loadingText ?? 'Loading…',
                        textAlign: TextAlign.center,
                        // Its own full style: the splash is above the navigator, where
                        // there is no Material text style (else the debug underline).
                        style: const TextStyle(
                          fontFamily: brandFontFamily,
                          fontFamilyFallback: brandFontFallback,
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                          color: Color(0xFFFFFFFF),
                          decoration: TextDecoration.none,
                          height: 1.7,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Starts decoding the wordmark before the first frame (call before
/// runApp): otherwise, on a slow phone at start-up, it shows well after the
/// symbol. Keeps it in the image cache for the splash.
void prepareSplash() {
  final view = WidgetsBinding.instance.platformDispatcher.implicitView;
  // Not before the screen's density is known: the wrong variant would be
  // decoded (the splash precaches it again then, see SplashOverlay).
  if (view == null || view.physicalSize.isEmpty) return;
  final stream = const AssetImage(splashWordmarkAsset).resolve(ImageConfiguration(devicePixelRatio: view.devicePixelRatio));
  late final ImageStreamListener listener;
  listener = ImageStreamListener(
    (_, _) => stream.removeListener(listener),
    onError: (_, _) => stream.removeListener(listener),
  );
  stream.addListener(listener);
}

/// The Crew wordmark in white for the logo tile colour (brand
/// logo/wordmark-crew-on-asagi.svg, buspilot-org/brand#22): "Buspilot Crew"
/// over バスパイロット クルー, "Crew" on a small yamabuki tile. A PNG made
/// from the outlined SVG (1×, 2×, 3×), so it needs no SVG package and looks
/// the same as the brand files; logos do not grow with the text size setting.
class CrewWordmark extends StatelessWidget {
  const CrewWordmark({super.key});

  /// The brand README's placement under a symbol of size S: 2.52 S wide,
  /// 0.19 S below it.
  static const width = 2.52 * splashSymbolSize;
  static const gap = 0.19 * splashSymbolSize;

  /// The SVG's aspect ratio (221.37 × 53.58).
  static const height = width * 53.58 / 221.37;

  @override
  Widget build(BuildContext context) => Image.asset(
    splashWordmarkAsset,
    width: width,
    height: height,
    excludeFromSemantics: true,
    filterQuality: FilterQuality.medium,
    // The image decodes a frame or two after the symbol shows (cold
    // start): it fades in then, instead of popping up (at once without
    // motion).
    frameBuilder: (context, child, frame, sync) => sync
        ? child
        : AnimatedOpacity(
            opacity: frame == null ? 0 : 1,
            duration: reduceMotion(context) ? Duration.zero : const Duration(milliseconds: 150),
            child: child,
          ),
  );
}

/// The brand symbol for the logo tile colour (brand logo/symbol-outline.svg:
/// the tile with a white outline, as on the native launch screen), drawn at
/// a point of the splash animation.
class SplashSymbol extends StatelessWidget {
  const SplashSymbol({super.key, this.arc = 1, this.dotScale = 1, this.fade = 1, this.size = splashSymbolSize});

  /// The symbol at [t] (0 to 1) of the draw, with the arc and dot at
  /// [fade] (1: fully drawn, 0: cleared back to the faint ring).
  factory SplashSymbol.at(double t, {Key? key, double fade = 1}) {
    // The arc draws in over the first 70 %; the dot pops up at its start
    // and rides its head, then settles with a small swell.
    final arc = Curves.easeInOutCubic.transform(const Interval(0, 0.7).transform(t));
    final pop = Curves.easeOut.transform(const Interval(0, 0.15).transform(t));
    final settle = const Interval(0.7, 1).transform(t);
    final swell = 0.18 * math.sin(math.pi * settle);
    return SplashSymbol(key: key, arc: arc, dotScale: pop * (1 + swell), fade: fade);
  }

  /// The share of the arc drawn (0 to 1); the dot sits at its head.
  final double arc;

  /// The yellow dot's scale (1: its size in the logo).
  final double dotScale;

  /// The arc's and dot's opacity (0 to 1): how far they have cleared.
  final double fade;

  final double size;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(size),
    painter: SymbolPainter(arc: arc, dotScale: dotScale, fade: fade),
  );
}

/// Paints logo/symbol-outline.svg (a 48-unit square); the tile itself in the
/// background colour, so only its outline shows.
class SymbolPainter extends CustomPainter {
  const SymbolPainter({required this.arc, required this.dotScale, this.fade = 1});

  final double arc;
  final double dotScale;
  final double fade;

  static const _centre = Offset(24, 24);
  static const _radius = 15.0;
  static const _stroke = 5.0;

  // The arc path in the SVG: from (9.9, 29.13) clockwise to (31.5, 11.01).
  static final _start = math.atan2(29.13 - 24, 9.9 - 24);
  static final _sweep = math.atan2(11.01 - 24, 31.5 - 24) + 2 * math.pi - _start;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 48, size.height / 48);
    const white = Color(0xFFFFFFFF);
    canvas.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTWH(1, 1, 46, 46), const Radius.circular(11)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = white,
    );
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = _stroke;
    // The faint track, the whole ring.
    canvas.drawCircle(_centre, _radius, ring..color = white.withValues(alpha: 0.28));
    final sweep = _sweep * arc;
    if (arc > 0 && fade > 0) {
      canvas.drawArc(
        Rect.fromCircle(center: _centre, radius: _radius),
        _start,
        sweep,
        false,
        ring
          ..color = white.withValues(alpha: fade)
          ..strokeCap = StrokeCap.round,
      );
    }
    if (dotScale > 0 && fade > 0) {
      final angle = _start + sweep;
      final dot = _centre + Offset(math.cos(angle), math.sin(angle)) * _radius;
      final r = 5.5 * dotScale;
      // The dot fades and shrinks a little as it clears.
      canvas.drawCircle(dot, r * (0.6 + 0.4 * fade), Paint()..color = BuspilotColors.light.accent.withValues(alpha: fade));
      canvas.drawCircle(
        dot,
        r * (0.6 + 0.4 * fade),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2 * dotScale
          ..color = splashBackground.withValues(alpha: fade),
      );
    }
    canvas.drawCircle(_centre, 5, Paint()..color = white);
  }

  @override
  bool shouldRepaint(SymbolPainter old) => old.arc != arc || old.dotScale != dotScale || old.fade != fade;
}
