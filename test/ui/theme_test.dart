import 'package:buspilot_vehicle/src/ui/theme.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('buildTheme uses the brand colours, font and token extension', () {
    for (final b in Brightness.values) {
      final t = buildTheme(b);
      final bp = b == Brightness.dark ? BuspilotColors.dark : BuspilotColors.light;
      expect(t.extension<BuspilotColors>(), bp);
      expect(t.colorScheme.primary, bp.primary);
      expect(t.scaffoldBackgroundColor, bp.background);
      expect(t.textTheme.bodyLarge?.fontFamily, brandFontFamily);
      // Errors in the brand crimson, not Material red (brand#4 D1).
      expect(t.colorScheme.error, bp.error);
      expect(t.colorScheme.onError, bp.onStatus);
      expect(t.colorScheme.errorContainer, bp.errorTint);
      expect(t.colorScheme.onErrorContainer, bp.errorText);
    }
  });

  test('every text style is on the brand scale (typography.json, app sizes)', () {
    final scale = {32.0: FontWeight.w800, 22.0: FontWeight.w800, 18.0: FontWeight.w700, 16.0: FontWeight.w500, 14.0: FontWeight.w700, 12.0: FontWeight.w500};
    final t = buildTheme(Brightness.light).textTheme;
    final styles = {
      'displaySmall': t.displaySmall, 'headlineSmall': t.headlineSmall, 'titleLarge': t.titleLarge,
      'titleMedium': t.titleMedium, 'titleSmall': t.titleSmall, 'bodyLarge': t.bodyLarge,
      'bodyMedium': t.bodyMedium, 'bodySmall': t.bodySmall, 'labelLarge': t.labelLarge,
      'labelMedium': t.labelMedium, 'labelSmall': t.labelSmall,
    };
    for (final MapEntry(:key, :value) in styles.entries) {
      expect(scale[value!.fontSize], value.fontWeight, reason: key);
    }
    // Body text: 16 with line height 1.7 (Japanese body text).
    expect(t.bodyMedium!.fontSize, 16);
    expect(t.bodyMedium!.height, 1.7);
  });

  test('crew controls are large enough for gloves and calm (no red)', () {
    final t = buildTheme(Brightness.light);
    final bp = t.extension<BuspilotColors>()!;
    for (final style in [t.filledButtonTheme.style!, t.outlinedButtonTheme.style!]) {
      expect(style.minimumSize!.resolve({})!.height, greaterThanOrEqualTo(56));
    }
    expect(t.textButtonTheme.style!.minimumSize!.resolve({})!.height, greaterThanOrEqualTo(48));
    expect(t.listTileTheme.minTileHeight, greaterThanOrEqualTo(56));
    // Field mistakes in dark amber, not in the error crimson.
    expect((t.inputDecorationTheme.errorBorder! as OutlineInputBorder).borderSide.color, bp.arrivingText);
    // Field outlines are found in sunlight: 3:1 against the white field (WCAG 1.4.11).
    final outline = (t.inputDecorationTheme.enabledBorder! as OutlineInputBorder).borderSide.color;
    final lo = outline.computeLuminance(), ls = bp.surface.computeLuminance();
    expect((ls + 0.05) / (lo + 0.05), greaterThanOrEqualTo(3));
    expect(t.inputDecorationTheme.errorStyle!.color, bp.arrivingText);
    // A disabled main button still says what it does (AA contrast).
    final filled = t.filledButtonTheme.style!;
    final bg = filled.backgroundColor!.resolve({WidgetState.disabled})!;
    final fg = filled.foregroundColor!.resolve({WidgetState.disabled})!;
    final la = bg.computeLuminance(), lb = fg.computeLuminance();
    expect((la + 0.05) / (lb + 0.05), greaterThanOrEqualTo(4.5));
  });

  test('the Arrival symbol is bundled for the app bar', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    for (final path in ['assets/brand/symbol.png', 'assets/brand/2.0x/symbol.png', 'assets/brand/3.0x/symbol.png']) {
      expect((await rootBundle.load(path)).lengthInBytes, greaterThan(0), reason: path);
    }
  });

  test('colour pairs from the theme meet WCAG AA', () {
    double contrast(Color a, Color b) {
      final la = a.computeLuminance(), lb = b.computeLuminance();
      return (la > lb ? la + 0.05 : lb + 0.05) / (la > lb ? lb + 0.05 : la + 0.05);
    }

    for (final b in Brightness.values) {
      final s = buildTheme(b).colorScheme;
      final bp = buildTheme(b).extension<BuspilotColors>()!;
      expect(contrast(s.primary, s.onPrimary), greaterThanOrEqualTo(4.5));
      expect(contrast(s.secondary, s.onSecondary), greaterThanOrEqualTo(4.5));
      expect(contrast(s.tertiary, s.onTertiary), greaterThanOrEqualTo(4.5));
      expect(contrast(s.primaryContainer, s.onPrimaryContainer), greaterThanOrEqualTo(4.5));
      expect(contrast(s.surface, s.onSurfaceVariant), greaterThanOrEqualTo(4.5));
      expect(contrast(s.errorContainer, s.onErrorContainer), greaterThanOrEqualTo(4.5));
      // Status icons on cards.
      expect(contrast(s.surface, bp.onTime), greaterThanOrEqualTo(3));
    }
  });
}
