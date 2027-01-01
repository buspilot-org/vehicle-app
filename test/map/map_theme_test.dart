import 'package:buspilot_vehicle/src/car_auto/car_trip.dart';
import 'package:buspilot_vehicle/src/l10n/l10n.dart';
import 'package:buspilot_vehicle/src/map/map_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

/// The look of the map, chosen on the phone (vehicle-app#266).
void main() {
  setUp(() => SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty());

  test('kept on the device; something unknown stored is the standard map', () async {
    final a = MapThemeController();
    await a.load();
    expect(a.value, MapTheme.standard);
    await a.choose(MapTheme.quiet);
    final b = MapThemeController();
    await b.load();
    expect(b.value, MapTheme.quiet);
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.withData({'ui.map-theme': 'neon'});
    final c = MapThemeController();
    await c.load();
    expect(c.value, MapTheme.standard);
  });

  test('a choice made while the stored one is still being read stays', () async {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.withData({'ui.map-theme': 'quiet'});
    final c = MapThemeController();
    final reading = c.load();
    await c.choose(MapTheme.goldenHour);
    await reading;
    expect(c.value, MapTheme.goldenHour);
  });

  for (final language in ['en', 'ja']) {
    testWidgets('a tap changes the map at once, also in large letters on a small phone ($language)', (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final controller = MapThemeController();
      addTearDown(controller.dispose);
      late MapTheme drawn;
      await tester.pumpWidget(
        MapThemeScope(
          controller: controller,
          child: MaterialApp(
            locale: Locale(language),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: appLocalizationsDelegates,
            home: MediaQuery.withClampedTextScaling(
              minScaleFactor: 1.5,
              child: Scaffold(
                body: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      const MapThemePicker(),
                      Builder(
                        builder: (context) {
                          drawn = MapThemeScope.of(context);
                          return const SizedBox();
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(drawn, MapTheme.standard);
      await tester.tap(find.text(tester.element(find.byType(MapThemePicker)).l10n.mapThemeGoldenHour));
      await tester.pumpAndSettle();
      expect(drawn, MapTheme.goldenHour);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets("the car's screen gets it at once", (tester) async {
    final sent = <Map<String, Object?>>[];
    final theme = MapThemeController();
    final s = CarTripShow(
      shown: ValueNotifier(true),
      theme: theme,
      send: (v) async => sent.add(v),
      positions: () => const Stream.empty(),
      texts: () => lookupAppLocalizations(const Locale('en')),
    );
    expect(sent.last['styleLight'], endsWith('/drive-en.json'));
    // The stored choice may be read only after the car shows Crew.
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.withData({'ui.map-theme': 'quiet'});
    await theme.load();
    expect(sent.last['styleLight'], endsWith('/buspilot-en.json'));
    await theme.choose(MapTheme.goldenHour);
    expect(sent.last['styleLight'], endsWith('/drive-golden-en.json'));
    expect(sent.last['styleDark'], endsWith('/drive-golden-en-dark.json'));
    s.dispose();
    theme.dispose();
  });
}
