import 'package:buspilot_vehicle/src/l10n/l10n.dart';
import 'package:buspilot_vehicle/src/ui/theme.dart';
import 'package:material_ui/material_ui.dart';

/// A MaterialApp with the app's localizations, in English unless [locale]
/// is given. [branded] adds the app theme (needed by screens that use the
/// brand colours).
Widget localizedApp(Widget home, {Locale locale = const Locale('en'), bool branded = false}) =>
    MaterialApp(
      locale: locale,
      debugShowCheckedModeBanner: false,
      theme: branded ? buildTheme(Brightness.light) : null,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: appLocalizationsDelegates,
      home: home,
    );
