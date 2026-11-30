import 'package:buspilot_vehicle/src/l10n/l10n.dart';
import 'package:buspilot_vehicle/src/ui/theme.dart';
import 'package:buspilot_vehicle/src/ui/theme_choice.dart';
import 'package:material_ui/material_ui.dart';

/// A MaterialApp with the app's localizations, in English unless [locale]
/// is given. [branded] adds the app theme (needed by screens that use the
/// brand colours), light unless [themeMode] says dark. [theme] gives the
/// screens the screen-colours choice, as the app does.
Widget localizedApp(
  Widget home, {
  Locale locale = const Locale('en'),
  bool branded = false,
  ThemeMode themeMode = ThemeMode.light,
  ThemeController? theme,
}) {
  Widget app() => MaterialApp(
    locale: locale,
    debugShowCheckedModeBanner: false,
    theme: branded ? buildTheme(Brightness.light) : null,
    darkTheme: branded ? buildTheme(Brightness.dark) : null,
    themeMode: theme?.mode ?? themeMode,
    supportedLocales: AppLocalizations.supportedLocales,
    localizationsDelegates: appLocalizationsDelegates,
    home: home,
  );
  if (theme == null) return app();
  return ThemeScope(controller: theme, child: ListenableBuilder(listenable: theme, builder: (_, _) => app()));
}
