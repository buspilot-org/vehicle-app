import 'dart:async';

import 'package:buspilot_vehicle/src/app_session.dart';
import 'package:buspilot_vehicle/main.dart';
import 'package:buspilot_vehicle/src/app_home.dart';
import 'package:buspilot_vehicle/src/onboarding/onboarding.dart';
import 'package:buspilot_vehicle/src/tracking/tracking_controller.dart';
import 'package:buspilot_vehicle/src/ui/splash.dart';
import 'package:buspilot_vehicle/src/ui/theme_choice.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../helpers/localized_app.dart';

final _splash = find.byKey(const Key('splash'));

/// The symbol the splash draws now.
SplashSymbol _symbol(WidgetTester tester) => tester.widget(find.descendant(of: _splash, matching: find.byType(SplashSymbol)));

int _ms(Duration d) => d.inMilliseconds;

/// When the first draw is done (the dot settled), from the first frame.
final _drawn = splashStartDelay + splashDraw;

/// One cycle of the loop: draw, hold, clear.
final _cycle = splashDraw + splashHold + splashClear;

/// Pumps frames as a phone would (every 16 ms) for [ms] milliseconds.
Future<void> _frames(WidgetTester tester, int ms) async {
  for (var t = 0; t < ms; t += 16) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

/// The app's frame as in main.dart (SplashFrame): the screen underneath, the
/// splash on top until it is done. [ready] says whether the first screen has loaded.
class _Host extends StatefulWidget {
  const _Host({required this.ready});

  final ValueNotifier<bool> ready;

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  bool _splash = true;
  int taps = 0;

  @override
  Widget build(BuildContext context) => MaterialApp(
    builder: (context, child) => ValueListenableBuilder(
      valueListenable: widget.ready,
      builder: (_, ready, _) => SplashFrame(splash: _splash, ready: ready, onDone: () => setState(() => _splash = false), child: child),
    ),
    home: ValueListenableBuilder(
      valueListenable: widget.ready,
      builder: (_, ready, _) => ready
          ? Scaffold(
              body: Center(
                child: FilledButton(onPressed: () => taps++, child: const Text('Start shift')),
              ),
            )
          : const LoadingSymbol(),
    ),
  );
}

Future<ValueNotifier<bool>> _pump(WidgetTester tester, {bool ready = true}) async {
  final notifier = ValueNotifier(ready);
  addTearDown(notifier.dispose);
  await tester.pumpWidget(_Host(ready: notifier));
  await tester.pump();
  return notifier;
}

AppSession loadedSession() {
  final session = AppSession(trackingController: TrackingController());
  addTearDown(session.dispose);
  unawaited(session.load());
  return session;
}

void main() {
  setUp(() {
    final shown = SplashOverlay.firstFrameShown;
    SplashOverlay.firstFrameShown = () async {};
    addTearDown(() => SplashOverlay.firstFrameShown = shown);
  });

  testWidgets('the arc draws in, a tap anywhere ends it at once', (tester) async {
    await _pump(tester);
    expect(_splash, findsOneWidget);

    await _frames(tester, 350);
    final drawing = _symbol(tester);
    expect(drawing.arc, inExclusiveRange(0, 1));
    expect(drawing.dotScale, greaterThan(0));

    // A tap in a corner, far from the symbol: gone in the next frame, no fade.
    await tester.tapAt(const Offset(20, 580));
    await tester.pump();
    expect(_splash, findsNothing);
    expect(find.text('Start shift'), findsOneWidget);
  });

  testWidgets('the tap goes no further, and screen readers see only the splash', (tester) async {
    final semantics = tester.ensureSemantics();
    await _pump(tester);
    expect(find.bySemanticsLabel('Buspilot Crew'), findsOneWidget, reason: 'symbol and wordmark are one image');
    expect(find.text('Start shift'), findsOneWidget, reason: 'the screen is built underneath');
    expect(find.semantics.byLabel('Start shift'), findsNothing, reason: 'but not reachable by a screen reader');

    await tester.tap(find.text('Start shift'), warnIfMissed: false);
    await _frames(tester, 200);
    expect(_splash, findsNothing);
    expect(tester.state<_HostState>(find.byType(_Host)).taps, 0, reason: 'the tap only ended the splash');
    expect(find.semantics.byLabel('Start shift'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('the wordmark with Crew under the symbol, no spinner', (tester) async {
    await _pump(tester, ready: false);
    final wordmark = find.descendant(of: _splash, matching: find.byType(CrewWordmark));
    expect(wordmark, findsOneWidget);
    expect(find.descendant(of: wordmark, matching: find.image(const AssetImage(splashWordmarkAsset))), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing, reason: 'neither on the splash nor on the loading screen');
  });

  testWidgets('the symbol in the middle of the screen, as on the launch screen', (tester) async {
    await _pump(tester, ready: false);
    final screen = tester.getRect(_splash);
    expect(tester.getCenter(find.descendant(of: _splash, matching: find.byType(SplashSymbol))), screen.center);
    // The brand README's placement: 0.19 S under the symbol, 2.52 S wide, centred.
    final wordmark = tester.getRect(find.descendant(of: _splash, matching: find.byType(CrewWordmark)));
    expect(wordmark.top, closeTo(screen.center.dy + splashSymbolSize / 2 + 0.19 * splashSymbolSize, 0.01));
    expect(wordmark.width, closeTo(2.52 * splashSymbolSize, 0.01));
    expect(wordmark.center.dx, screen.center.dx);
  });

  testWidgets('loaded from the start: one draw, then the fade, within 0.8 s', (tester) async {
    await _pump(tester);

    await _frames(tester, _ms(_drawn) + 20);
    expect(_splash, findsOneWidget, reason: 'a short wait, then the draw (about 0.4 s), then the fade');
    expect(_symbol(tester).arc, 1);
    expect(_symbol(tester).dotScale, closeTo(1, 0.001), reason: 'the dot has settled');

    await _frames(tester, 144);
    expect(_splash, findsNothing);
    expect(find.text('Start shift'), findsOneWidget);
  });

  testWidgets('nothing moves before the system splash has faded', (tester) async {
    await _pump(tester);
    // The system splash fades over about the first 250 ms (measured): the
    // empty ring on every frame until then.
    for (var t = 16; t <= 256; t += 16) {
      await tester.pump(const Duration(milliseconds: 16));
      expect((_symbol(tester).arc, _symbol(tester).dotScale), (0, 0), reason: 'still at $t ms, under the fading system splash');
    }
    await _frames(tester, 64);
    expect(_symbol(tester).arc, greaterThan(0));
  });

  testWidgets('loops while loading: draws, holds, clears, draws again', (tester) async {
    await _pump(tester, ready: false);
    await _frames(tester, _ms(_drawn) + 50);
    expect((_symbol(tester).arc, _symbol(tester).fade), (1, 1), reason: 'drawn, held');
    // Then it clears back to the faint ring, without blinking...
    await _frames(tester, _ms(splashHold) + _ms(splashClear) ~/ 2 - 50);
    expect(_symbol(tester).fade, inExclusiveRange(0, 1));
    // ... and draws again.
    await _frames(tester, _ms(splashClear) ~/ 2 + _ms(splashDraw) ~/ 2);
    expect(_symbol(tester).arc, inExclusiveRange(0, 1));
    expect(_symbol(tester).fade, 1);

    // Still there during a long load, still moving.
    await _frames(tester, 4000);
    expect(_splash, findsOneWidget);
    final a = _symbol(tester);
    // Longer than the hold, so not both in a hold.
    await _frames(tester, _ms(splashHold) + 100);
    final b = _symbol(tester);
    expect((a.arc, a.fade) == (b.arc, b.fade), isFalse, reason: 'the loop goes on');
  });

  testWidgets('a long load: a calm line after 3 s, and the splash gives way after 8 s', (tester) async {
    await _pump(tester, ready: false);
    await _frames(tester, _ms(splashLoadingTextAfterMotion) - 100);
    expect(find.text('Loading…'), findsNothing);
    await _frames(tester, 200);
    expect(find.descendant(of: _splash, matching: find.text('Loading…')), findsOneWidget, reason: 'with motion too, after a while');

    await _frames(tester, _ms(splashGiveUp) - _ms(splashLoadingTextAfterMotion) - 200);
    expect(_splash, findsOneWidget, reason: 'still waiting at almost 8 s');
    // Then it ends as if loaded: when the symbol is next complete (at most
    // the rest of a clear turned back, or of a draw), then the fade.
    await _frames(tester, 100 + _ms(splashDraw) + _ms(splashFade) + 64);
    expect(_splash, findsNothing);
    expect(find.byType(LoadingSymbol), findsOneWidget, reason: 'the loading screen underneath, still loading');
  });

  testWidgets('ready while held: the fade starts at once', (tester) async {
    final ready = await _pump(tester, ready: false);
    await _frames(tester, _ms(_drawn + _cycle) + _ms(splashHold) ~/ 2); // the second hold
    expect((_symbol(tester).arc, _symbol(tester).fade), (1, 1));
    ready.value = true;
    await _frames(tester, _ms(splashFade) + 48);
    expect(_splash, findsNothing);
  });

  testWidgets('ready while it clears: turns back, then fades', (tester) async {
    final ready = await _pump(tester, ready: false);
    await _frames(tester, _ms(_drawn + splashHold) + _ms(splashClear) ~/ 2); // the first clear
    final clearing = _symbol(tester).fade;
    expect(clearing, inExclusiveRange(0, 1));
    ready.value = true;
    await _frames(tester, 48);
    expect(_symbol(tester).fade, greaterThan(clearing), reason: 'turning back, not drawing anew');
    // Back within the time it had cleared, then the fade.
    await _frames(tester, _ms(splashClear) ~/ 2 + _ms(splashFade) + 64);
    expect(_splash, findsNothing);
  });

  testWidgets('ready while it draws: ends once the dot has settled', (tester) async {
    final ready = await _pump(tester, ready: false);
    await _frames(tester, _ms(_drawn + splashHold + splashClear) + _ms(splashDraw) ~/ 2); // the second draw
    expect(_symbol(tester).arc, inExclusiveRange(0, 1));
    ready.value = true;
    await _frames(tester, 32);
    expect(_splash, findsOneWidget, reason: 'the draw finishes first');
    await _frames(tester, _ms(splashDraw) ~/ 2 + _ms(splashFade) + 64);
    expect(_splash, findsNothing);
    expect(find.text('Start shift'), findsOneWidget);
  });

  testWidgets('ready during the start delay: the one draw, then the fade', (tester) async {
    final ready = await _pump(tester, ready: false);
    await _frames(tester, 100);
    ready.value = true;
    await _frames(tester, _ms(_drawn) - 100);
    expect(_splash, findsOneWidget);
    expect(_symbol(tester).arc, 1);
    expect(_symbol(tester).dotScale, closeTo(1, 0.001));
    await _frames(tester, _ms(splashFade) + 48);
    expect(_splash, findsNothing);
  });

  testWidgets('screen readers: a double tap on the app name ends it', (tester) async {
    final semantics = tester.ensureSemantics();
    await _pump(tester, ready: false);
    tester.semantics.tap(find.semantics.byLabel('Buspilot Crew'));
    await tester.pump();
    expect(_splash, findsNothing);
    semantics.dispose();
  });

  testWidgets('screen readers: the name and the loading line are two nodes', (tester) async {
    final semantics = tester.ensureSemantics();
    await _pump(tester, ready: false);
    await _frames(tester, _ms(splashLoadingTextAfterMotion) + 100);
    expect(find.semantics.byLabel('Buspilot Crew'), findsOne);
    final line = tester.getSemantics(find.descendant(of: _splash, matching: find.text('Loading…')));
    expect(line.label, 'Loading…');
    expect(line.flagsCollection.isLiveRegion, isTrue);
    semantics.dispose();
  });

  testWidgets('motion turned off before the first frame: still, no flashing', (tester) async {
    final shown = Completer<void>();
    SplashOverlay.firstFrameShown = () => shown.future;
    await _pump(tester, ready: false);
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pump();
    shown.complete();
    for (var t = 0; t < 1200; t += 100) {
      await _frames(tester, 100);
      expect((_symbol(tester).arc, _symbol(tester).fade), (1, 1), reason: 'still at $t ms');
    }
    expect(find.descendant(of: _splash, matching: find.text('Loading…')), findsOneWidget, reason: 'the line after the shorter wait');
    for (var t = 0; t < 2000; t += 100) {
      await _frames(tester, 100);
      expect((_symbol(tester).arc, _symbol(tester).fade), (1, 1), reason: 'still at ${1200 + t} ms');
    }
  });

  testWidgets('motion turned off while loading: stops, complete, no flashing', (tester) async {
    await _pump(tester, ready: false);
    await _frames(tester, _ms(splashStartDelay) + 100); // drawing
    expect(_symbol(tester).arc, inExclusiveRange(0, 1));
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    for (var t = 0; t < 1500; t += 100) {
      await _frames(tester, 100);
      expect((_symbol(tester).arc, _symbol(tester).fade), (1, 1), reason: 'still at $t ms');
    }
  });

  testWidgets('a low landscape screen: the line fits, nothing overflows', (tester) async {
    tester.view.physicalSize = const Size(800, 360);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(reduceMotion: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await _pump(tester, ready: false);
    await tester.pump(const Duration(milliseconds: 1100));
    expect(tester.takeException(), isNull);
    expect(tester.getBottomLeft(find.descendant(of: _splash, matching: find.text('Loading…'))).dy, lessThanOrEqualTo(360));
  });

  testWidgets('the loading screen under the splash loops too', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: LoadingSymbol()));
    SplashSymbol symbol() => tester.widget(find.byType(SplashSymbol));
    expect((symbol().arc, symbol().fade), (1, 1), reason: 'starts complete, as the launch screen');
    await _frames(tester, 700);
    expect(symbol().fade, lessThan(1), reason: 'clears and draws again');
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  for (final (name, features) in [
    ('Android animator scale off', const FakeAccessibilityFeatures(disableAnimations: true)),
    ('Reduce motion', const FakeAccessibilityFeatures(reduceMotion: true)),
  ]) {
    testWidgets('$name: the still symbol, a calm line after a second, gone once loaded', (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue = features;
      addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);

      final ready = await _pump(tester, ready: false);
      expect((_symbol(tester).arc, _symbol(tester).dotScale, _symbol(tester).fade), (1, 1, 1), reason: 'complete from the first frame');
      await tester.pump(const Duration(milliseconds: 900));
      expect((_symbol(tester).arc, _symbol(tester).fade), (1, 1));
      expect(find.text('Loading…'), findsNothing, reason: 'nothing more within the first second');
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.descendant(of: _splash, matching: find.text('Loading…')), findsOneWidget);
      final line = tester.renderObject<RenderParagraph>(find.descendant(of: _splash, matching: find.text('Loading…')));
      expect(line.text.style?.decoration, TextDecoration.none, reason: 'no debug underline above the navigator');
      await tester.pump(const Duration(seconds: 3));
      expect((_symbol(tester).arc, _symbol(tester).fade), (1, 1), reason: 'no loop');

      // Loaded: gone at once, no fade.
      ready.value = true;
      await tester.pump();
      await tester.pump();
      expect(_splash, findsNothing);
    });
  }

  testWidgets('reduce motion, loaded at once: gone without the line', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(reduceMotion: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await _pump(tester);
    await tester.pump();
    expect(_splash, findsNothing);
    expect(find.text('Loading…'), findsNothing);
  });

  testWidgets('the first load shows the loading symbol, then tells the splash once', (tester) async {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    var loaded = 0;
    final session = AppSession(trackingController: TrackingController());
    addTearDown(session.dispose);
    await tester.pumpWidget(localizedApp(AppHome(session: session, onLoaded: () => loaded++), branded: true));
    expect(find.byType(LoadingSymbol), findsOneWidget, reason: 'the same symbol as the launch screen');
    unawaited(session.load());

    // A new phone: loading ends on the welcome pages.
    for (var i = 0; i < 50 && find.byType(WelcomeFlow).evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump();
    }
    expect(loaded, 1);
    expect(find.byType(LoadingSymbol), findsNothing);
    expect(find.byType(WelcomeFlow), findsOneWidget);
  });

  testWidgets('the app: splash over the first screen, then the screen, reachable', (tester) async {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    final semantics = tester.ensureSemantics();
    final theme = ThemeController();
    await tester.runAsync(theme.load);
    await tester.pumpWidget(BuspilotVehicleApp(session: loadedSession(), theme: theme, splash: true));
    // The splash's timers start here, on the test clock (not in runAsync).
    await tester.pump();
    for (var i = 0; i < 50 && find.byType(WelcomeFlow).evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump();
    }
    expect(find.byType(WelcomeFlow), findsOneWidget, reason: 'loaded underneath');
    expect(_splash, findsOneWidget);
    final welcome = find.semantics.byPredicate((n) => n.label.isNotEmpty && n.label != 'Buspilot Crew');
    expect(welcome, findsNothing, reason: 'screen readers see only the splash');

    // Loaded: ends after the first draw, within 0.8 s.
    await _frames(tester, 800);
    expect(_splash, findsNothing);
    expect(welcome, findsWidgets);
    semantics.dispose();
  });
}
