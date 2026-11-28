import 'package:buspilot_vehicle/src/l10n/l10n.dart';
import 'package:material_ui/material_ui.dart';

/// A MaterialApp with the app's localizations, in English unless [locale]
/// is given.
Widget localizedApp(Widget home, {Locale locale = const Locale('en')}) =>
    MaterialApp(
      locale: locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: appLocalizationsDelegates,
      home: home,
    );
