import 'package:buspilot_vehicle/main.dart';
import 'package:buspilot_vehicle/src/app_home.dart';
import 'package:buspilot_vehicle/src/onboarding/onboarding.dart';
import 'package:buspilot_vehicle/src/tracking/tracking_controller.dart';
import 'package:buspilot_vehicle/src/ui/splash.dart';
import 'package:buspilot_vehicle/src/ui/theme_choice.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../helpers/localized_app.dart';

final _splash = find.byKey(const Key('splash'));

/// The symbol the splash draws now.
SplashSymbol _symbol(WidgetTester tester) => tester.widget(find.descendant(of: _splash, matching: find.byType(SplashSymbol)));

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
    expect(find.bySemanticsLabel('Buspilot'), findsOneWidget);
    expect(find.text('Start shift'), findsOneWidget, reason: 'the screen is built underneath');
    expect(find.semantics.byLabel('Start shift'), findsNothing, reason: 'but not reachable by a screen reader');

    await tester.tap(find.text('Start shift'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(_splash, findsNothing);
    expect(tester.state<_HostState>(find.byType(_Host)).taps, 0, reason: 'the tap only ended the splash');
    expect(find.semantics.byLabel('Start shift'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('ends on its own after the animation, within 0.8 s', (tester) async {
    await _pump(tester);

    await _frames(tester, 650);
    expect(_splash, findsOneWidget, reason: 'a short wait, then the animation (about 0.4 s), then the fade');
    expect(_symbol(tester).arc, 1);
    expect(_symbol(tester).dotScale, closeTo(1, 0.001), reason: 'the dot has settled');

    // Then the short fade into the app, done within 0.8 s.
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

  test('delay, animation and fade fit in the cap with frames to spare', () {
    // Four frames: the ticker starts on the vsync after the timer, and the end
    // is seen on a frame, so about one is used up by that.
    expect(splashStartDelay + splashAnimation + splashFade + const Duration(milliseconds: 64), lessThanOrEqualTo(splashMax));
  });

  testWidgets('loaded just after the animation: fades out, still within 0.8 s', (tester) async {
    final ready = await _pump(tester, ready: false);
    // The animation is done at about 640 ms, the cap fires at 700 ms.
    await _frames(tester, 672);
    expect(_splash, findsOneWidget, reason: 'animation done, still loading');
    expect(_symbol(tester).arc, 1);
    ready.value = true;
    // The fade starts on the next frames and takes 100 ms: gone by 0.8 s
    // plus a frame of rounding.
    await _frames(tester, 144);
    expect(_splash, findsNothing);
    expect(find.text('Start shift'), findsOneWidget);
  });

  testWidgets('holds no longer than 0.8 s while loading takes longer', (tester) async {
    await _pump(tester, ready: false);

    await _frames(tester, 640);
    expect(_splash, findsOneWidget);
    await _frames(tester, 170);
    expect(_splash, findsNothing, reason: 'gone after 0.8 s, fade included');
    // The loading screen underneath: the same still symbol.
    final still = tester.widget<SplashSymbol>(find.byType(SplashSymbol));
    expect((still.arc, still.dotScale), (1, 1));
  });

  for (final (name, features) in [
    ('Android animator scale off', const FakeAccessibilityFeatures(disableAnimations: true)),
    ('Reduce motion', const FakeAccessibilityFeatures(reduceMotion: true)),
  ]) {
    testWidgets('$name: the still symbol, no animation, gone once loaded', (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue = features;
      addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);

      final ready = await _pump(tester, ready: false);
      expect((_symbol(tester).arc, _symbol(tester).dotScale), (1, 1), reason: 'complete from the first frame');
      await tester.pump(const Duration(milliseconds: 300));
      expect((_symbol(tester).arc, _symbol(tester).dotScale), (1, 1));

      // Loaded: gone at once, no fade.
      ready.value = true;
      await tester.pump();
      await tester.pump();
      expect(_splash, findsNothing);
    });
  }

  testWidgets('the first load shows the still symbol, then tells the splash once', (tester) async {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    var loaded = 0;
    await tester.pumpWidget(localizedApp(AppHome(trackingController: TrackingController(), onLoaded: () => loaded++), branded: true));
    expect(find.byType(LoadingSymbol), findsOneWidget, reason: 'the same symbol as the launch screen');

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
    await tester.pumpWidget(BuspilotVehicleApp(trackingController: TrackingController(), theme: theme, splash: true));
    // The splash's timers start here, on the test clock (not in runAsync).
    await tester.pump();
    for (var i = 0; i < 50 && find.byType(WelcomeFlow).evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump();
    }
    expect(find.byType(WelcomeFlow), findsOneWidget, reason: 'loaded underneath');
    expect(_splash, findsOneWidget);
    final welcome = find.semantics.byPredicate((n) => n.label.isNotEmpty && n.label != 'Buspilot');
    expect(welcome, findsNothing, reason: 'screen readers see only the splash');

    // Loaded: ends after the short animation, within 0.8 s.
    await _frames(tester, 800);
    expect(_splash, findsNothing);
    expect(welcome, findsWidgets);
    semantics.dispose();
  });
}
