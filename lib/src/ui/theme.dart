import 'package:material_ui/material_ui.dart';

import 'brand/buspilot_tokens.dart';

export 'brand/buspilot_tokens.dart' show BuspilotColors;

/// The brand font, bundled in assets/fonts/ (SIL OFL 1.1). Never loaded from
/// the network.
const brandFontFamily = 'M PLUS Rounded 1c';

/// For a character the bundled subset does not have (rare kanji in a stop
/// or operator name, vehicle-app#48): the phone's own font. iOS has the
/// rounded Hiragino; on Android 'sans-serif' and then the system's Japanese
/// font (Noto Sans CJK) draw it.
const brandFontFallback = ['Hiragino Maru Gothic ProN', 'BIZ UDPGothic', 'sans-serif'];

/// Buspilot app chrome from the brand tokens (asagi), so the app looks the
/// same as the rider app and the admin console.
ThemeData buildTheme(Brightness brightness) {
  final bp = brightness == Brightness.dark ? BuspilotColors.dark : BuspilotColors.light;
  final scheme = ColorScheme.fromSeed(seedColor: bp.primary, brightness: brightness).copyWith(
    primary: bp.primary,
    onPrimary: bp.onPrimary,
    primaryContainer: bp.primaryTint,
    onPrimaryContainer: bp.onPrimaryTint,
    secondary: bp.primaryStrong,
    onSecondary: bp.onPrimary,
    secondaryContainer: bp.primaryTint,
    onSecondaryContainer: bp.onPrimaryTint,
    tertiary: bp.accent,
    onTertiary: bp.onAccent,
    surface: bp.surface,
    onSurface: bp.text,
    onSurfaceVariant: bp.textMuted,
    outlineVariant: bp.border,
    // The brand's calm crimson instead of Material red (brand#4 D1).
    error: bp.error,
    onError: bp.onStatus,
    errorContainer: bp.errorTint,
    onErrorContainer: bp.errorText,
  );
  final base = ThemeData(colorScheme: scheme, useMaterial3: true, fontFamily: brandFontFamily, fontFamilyFallback: brandFontFallback);
  final text = _brandText(base.textTheme);
  return base.copyWith(
    scaffoldBackgroundColor: bp.background,
    textTheme: text,
    appBarTheme: AppBarTheme(
      backgroundColor: bp.background,
      foregroundColor: bp.text,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: text.titleLarge?.copyWith(color: bp.text),
      // Gloves: the menu and back buttons get a bigger hit area.
      actionsIconTheme: IconThemeData(color: bp.text, size: 28),
      iconTheme: IconThemeData(color: bp.text, size: 28),
    ),
    // Flat cards on the page colour, with a hairline, like the rider app.
    cardTheme: CardThemeData(
      color: bp.surface,
      elevation: 0,
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(cardRadius), side: BorderSide(color: bp.border)),
    ),
    filledButtonTheme: FilledButtonThemeData(style: _button(text, bp, filled: true)),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: _button(text, bp).copyWith(
        foregroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.disabled) ? bp.textMuted : bp.primaryStrong),
        side: WidgetStateProperty.resolveWith((s) => BorderSide(color: s.contains(WidgetState.disabled) ? bp.border : bp.primary, width: 1.5)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: _button(text, bp).copyWith(
        minimumSize: const WidgetStatePropertyAll(Size(64, 48)),
        foregroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.disabled) ? bp.textMuted : bp.primaryStrong),
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        minimumSize: const WidgetStatePropertyAll(Size(64, tapTarget)),
        // SegmentedButton sizes its segments from the density, not from
        // minimumSize: the maximum density gives 56 dp.
        visualDensity: const VisualDensity(vertical: VisualDensity.maximumDensity),
        textStyle: WidgetStatePropertyAll(text.titleMedium),
        backgroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? bp.primary : bp.surface),
        foregroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? bp.onPrimary : bp.text),
        side: WidgetStatePropertyAll(BorderSide(color: bp.primary, width: 1.5)),
        shape: const WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(controlRadius)))),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: bp.surface,
      selectedColor: bp.primary,
      checkmarkColor: bp.onPrimary,
      labelStyle: text.bodyLarge?.copyWith(fontWeight: FontWeight.w700),
      secondaryLabelStyle: text.bodyLarge?.copyWith(fontWeight: FontWeight.w700, color: bp.onPrimary),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      side: BorderSide(color: bp.primary, width: 1.5),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(controlRadius))),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: bp.surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
      labelStyle: text.bodyLarge?.copyWith(color: bp.textMuted),
      hintStyle: text.bodyLarge?.copyWith(color: bp.textMuted),
      // Calm: a mistake in a field is shown in the dark amber text colour of
      // attention (yamabuki itself is a fill only), not in red.
      errorStyle: text.bodyMedium?.copyWith(color: bp.arrivingText),
      // The outline of a field needs 3:1 against white (WCAG 1.4.11), so
      // that it is found in sunlight: the mid grey (the value of the
      // `unknown` status token, about 4.8:1; theme_test checks 3:1), not the
      // hairline.
      border: _field(bp.unknown),
      enabledBorder: _field(bp.unknown),
      focusedBorder: _field(bp.primary, 2),
      errorBorder: _field(bp.arrivingText, 2),
      focusedErrorBorder: _field(bp.arrivingText, 2),
    ),
    listTileTheme: ListTileThemeData(
      minTileHeight: tapTarget,
      titleTextStyle: text.titleMedium?.copyWith(color: bp.text),
      subtitleTextStyle: text.bodyMedium?.copyWith(color: bp.textMuted),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: bp.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      titleTextStyle: text.titleLarge?.copyWith(color: bp.text),
      contentTextStyle: text.bodyLarge?.copyWith(color: bp.text),
      actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      // Keep the darker backdrop (material_ui 1.12 lowered the default to
      // 32 %), so a shift or drive question stands clearly apart from the
      // screen behind it.
      barrierColor: Colors.black54,
    ),
    bottomSheetTheme: const BottomSheetThemeData(modalBarrierColor: Colors.black54),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: bp.text,
      contentTextStyle: text.bodyLarge?.copyWith(color: bp.surface),
      actionTextColor: bp.primaryTint,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(controlRadius)),
    ),
    // The ⋮ menu (vehicle-app#86): a card of the page's surface with the
    // hairline and corners of the cards, entries in the list-tile size.
    popupMenuTheme: PopupMenuThemeData(
      color: bp.surface,
      surfaceTintColor: Colors.transparent,
      // A soft shadow lifts it off the page; the hairline draws the edge.
      elevation: 2,
      shadowColor: Colors.black.withValues(alpha: 0.12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(cardRadius), side: BorderSide(color: bp.border)),
      menuPadding: const EdgeInsets.symmetric(vertical: 8),
      labelTextStyle: WidgetStatePropertyAll(text.titleMedium?.copyWith(color: bp.text)),
    ),
    radioTheme: RadioThemeData(fillColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? bp.primary : bp.textMuted)),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: bp.primary),
    dividerTheme: DividerThemeData(color: bp.border, space: 1),
    extensions: [bp],
  );
}

/// Height of buttons and answer controls: large enough for gloves.
const double tapTarget = 56;

/// Corner radius of buttons, fields and chips.
const double controlRadius = 12;

/// Corner radius of cards and notices.
const double cardRadius = 16;

ButtonStyle _button(TextTheme text, BuspilotColors bp, {bool filled = false}) => ButtonStyle(
  minimumSize: const WidgetStatePropertyAll(Size(64, tapTarget)),
  padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 20, vertical: 12)),
  textStyle: WidgetStatePropertyAll(text.titleMedium),
  iconSize: const WidgetStatePropertyAll(24),
  shape: const WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(controlRadius)))),
  backgroundColor: filled
      ? WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.disabled) ? bp.border : bp.primary)
      : null,
  // Disabled text stays readable (textMuted on border meets AA), so a
  // greyed-out button still says what it will do.
  foregroundColor: filled
      ? WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.disabled) ? bp.textMuted : bp.onPrimary)
      : null,
);

OutlineInputBorder _field(Color color, [double width = 1.5]) => OutlineInputBorder(
  borderRadius: const BorderRadius.all(Radius.circular(controlRadius)),
  borderSide: BorderSide(color: color, width: width),
);

/// The brand type scale (brand tokens/typography.json, app sizes in sp):
/// display 32, title 22, subtitle 18, body 16, label 14, caption 12. Every
/// Material style maps to one of them; never smaller than 12.
TextTheme _brandText(TextTheme t) {
  TextStyle? s(TextStyle? x, double size, FontWeight w, double height) =>
      x?.copyWith(fontSize: size, fontWeight: w, height: height, letterSpacing: 0);
  return t.copyWith(
    displaySmall: s(t.displaySmall, 32, FontWeight.w800, 1.3),
    headlineSmall: s(t.headlineSmall, 22, FontWeight.w800, 1.4),
    titleLarge: s(t.titleLarge, 22, FontWeight.w800, 1.4),
    titleMedium: s(t.titleMedium, 18, FontWeight.w700, 1.5),
    titleSmall: s(t.titleSmall, 14, FontWeight.w700, 1.4),
    bodyLarge: s(t.bodyLarge, 16, FontWeight.w500, 1.7),
    bodyMedium: s(t.bodyMedium, 16, FontWeight.w500, 1.7),
    bodySmall: s(t.bodySmall, 12, FontWeight.w500, 1.5),
    labelLarge: s(t.labelLarge, 14, FontWeight.w700, 1.4),
    labelMedium: s(t.labelMedium, 14, FontWeight.w700, 1.4),
    labelSmall: s(t.labelSmall, 12, FontWeight.w500, 1.5),
  );
}

/// The brand colours of the current theme.
extension BuspilotTheme on BuildContext {
  BuspilotColors get brand {
    final colors = Theme.of(this).extension<BuspilotColors>();
    assert(colors != null, 'Theme built without buildTheme(): no BuspilotColors');
    return colors ?? BuspilotColors.light;
  }
}
