// Screen colours: Auto / Light / Dark (vehicle-app#55).
import 'dart:math' as math;

import 'package:buspilot_vehicle/src/config/settings_screen.dart';
import 'package:buspilot_vehicle/src/config/tracking_config.dart';
import 'package:buspilot_vehicle/src/ui/theme.dart';
import 'package:buspilot_vehicle/src/ui/theme_choice.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../helpers/localized_app.dart';
import '../helpers/ja_text.dart';

Color _background(WidgetTester tester) =>
    Theme.of(tester.element(find.byType(Scaffold).first)).scaffoldBackgroundColor;

double _contrast(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

/// Storage that fails on every call.
class _BrokenPrefs implements SharedPreferencesAsync {
  @override
  dynamic noSuchMethod(Invocation invocation) => Future<Never>.error(Exception('storage broken'));
}

void main() {
  setUp(() => SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty());

  Future<ThemeController> pumpSettings(WidgetTester tester, {Locale locale = const Locale('en')}) async {
    final theme = ThemeController();
    await tester.runAsync(theme.load);
    await tester.pumpWidget(localizedApp(
      SettingsScreen(initial: const TrackingConfig(serverUrl: '', deviceId: ''), onSave: (_) async {}, allowHttp: false),
      locale: locale,
      branded: true,
      theme: theme,
    ));
    await tester.pumpAndSettle();
    return theme;
  }

  testWidgets('Auto by default: follows the phone', (tester) async {
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    final theme = await pumpSettings(tester);

    expect(theme.mode, ThemeMode.system);
    expect(_background(tester), BuspilotColors.dark.background);
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    await tester.pumpAndSettle();
    expect(_background(tester), BuspilotColors.light.background);
  });

  testWidgets('settings: Dark, Light and Auto apply at once and are remembered', (tester) async {
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    final theme = await pumpSettings(tester);
    final prefs = SharedPreferencesAsync();

    for (final label in ['Screen colours', 'Auto', 'Light', 'Dark']) {
      expect(findText(label), findsOneWidget, reason: label);
    }

    await tester.tap(find.byKey(const Key('theme-dark')));
    await tester.pumpAndSettle();
    expect(_background(tester), BuspilotColors.dark.background);
    expect(await tester.runAsync(() => prefs.getString('ui.theme')), 'dark');
    // Not part of the form: nothing to save, leaving does not ask.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(findText('Save the changes?'), findsNothing);

    await tester.tap(find.byKey(const Key('theme-light')));
    await tester.pumpAndSettle();
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    await tester.pumpAndSettle();
    expect(_background(tester), BuspilotColors.light.background, reason: 'Light stays light on a dark phone');
    expect(await tester.runAsync(() => prefs.getString('ui.theme')), 'light');

    await tester.tap(find.byKey(const Key('theme-system')));
    await tester.pumpAndSettle();
    expect(_background(tester), BuspilotColors.dark.background);
    expect(await tester.runAsync(() => prefs.getString('ui.theme')), isNull, reason: 'Auto stores nothing');
    expect(theme.mode, ThemeMode.system);

    // A new start reads the stored choice.
    await tester.tap(find.byKey(const Key('theme-dark')));
    await tester.pumpAndSettle();
    final again = ThemeController();
    await tester.runAsync(again.load);
    expect(again.mode, ThemeMode.dark);
  });

  testWidgets('Japanese labels', (tester) async {
    await pumpSettings(tester, locale: const Locale('ja'));
    for (final label in ['画面の色', '自動', 'ライト', 'ダーク']) {
      expect(findText(label), findsOneWidget, reason: label);
    }
  });

  test('an unknown stored value counts as Auto', () async {
    await SharedPreferencesAsync().setString('ui.theme', 'sepia');
    final theme = ThemeController();
    await theme.load();
    expect(theme.mode, ThemeMode.system);
  });

  testWidgets('broken storage: the app starts on Auto and the choice still applies', (tester) async {
    final theme = ThemeController(_BrokenPrefs());
    await tester.runAsync(theme.load);
    expect(theme.mode, ThemeMode.system);
    await tester.runAsync(() => theme.set(ThemeMode.dark));
    expect(theme.mode, ThemeMode.dark);
  });

  group('status colours are readable in both themes (WCAG AA, 4.5:1)', () {
    for (final (name, c) in [('light', BuspilotColors.light), ('dark', BuspilotColors.dark)]) {
      test(name, () {
        final pairs = {
          'text on background': (c.text, c.background),
          'muted text on background': (c.textMuted, c.background),
          'primary on surface': (c.primary, c.surface),
          // Also the selected segment of the theme choice.
          'on primary': (c.onPrimary, c.primary),
          'on accent (arriving fill)': (c.onAccent, c.accent),
          for (final (s, text, tint, fill) in [
            ('on time', c.onTimeText, c.onTimeTint, c.onTime),
            ('delayed', c.delayedText, c.delayedTint, c.delayed),
            ('arriving', c.arrivingText, c.arrivingTint, c.arriving),
            ('unknown', c.unknownText, c.unknownTint, c.unknown),
            ('error', c.errorText, c.errorTint, c.error),
          ]) ...{
            '$s text on its tint': (text, tint),
            '$s text on surface': (text, c.surface),
            // Yamabuki takes dark text (onAccent), not onStatus.
            if (s != 'arriving' || name == 'dark') 'on status on $s': (c.onStatus, fill),
          },
        };
        for (final MapEntry(key: what, value: (fg, bg)) in pairs.entries) {
          expect(_contrast(fg, bg), greaterThanOrEqualTo(4.5), reason: '$name: $what');
        }
      });
    }
  });
}
