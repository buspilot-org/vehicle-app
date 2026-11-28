import 'dart:ui' show Locale, PlatformDispatcher;

import 'package:material_ui/material_ui.dart'
    show BuildContext, GlobalMaterialLocalizations, LocalizationsDelegate;

import 'app_localizations.dart';

export 'app_localizations.dart';

/// Texts for widgets, in the language MaterialApp resolved (the phone's
/// language if supported, otherwise English; see [resolveAppLocale]).
extension L10nContext on BuildContext {
  AppLocalizations get l10n => AppLocalizations.of(this);
}

/// For MaterialApp. Not AppLocalizations.localizationsDelegates: the
/// generated list uses the Material and Cupertino localizations of
/// flutter_localizations, which material_ui does not read (as in the rider
/// app). material_ui's list brings its Material, Cupertino and Widgets
/// localizations.
const appLocalizationsDelegates = <LocalizationsDelegate<dynamic>>[
  AppLocalizations.delegate,
  ...GlobalMaterialLocalizations.delegates,
];

/// The supported locale for [locale]: same language, else English.
Locale resolveAppLocale(Locale? locale) {
  for (final s in AppLocalizations.supportedLocales) {
    if (s.languageCode == locale?.languageCode) return s;
  }
  return const Locale('en');
}

/// The app's language for the phone's preferred [locales]: the first one
/// with texts, else English. Used by MaterialApp and by [appL10n], so the UI
/// and the texts made without a BuildContext always agree (for example
/// [fr, ja] gives Japanese in both).
Locale resolveAppLocales(List<Locale>? locales) {
  for (final l in locales ?? const <Locale>[]) {
    final resolved = resolveAppLocale(l);
    if (resolved.languageCode == l.languageCode) return resolved;
  }
  return const Locale('en');
}

/// Texts for code without a [BuildContext]: the tracking controller, the
/// device health monitor and warnings, the event uploader, the background
/// service isolate and the Android notification.
///
/// Why a lookup and not error codes mapped in the UI: most of these texts
/// are made in the background service isolate (flutter_foreground_task runs
/// it in a Flutter engine of its own, also after a reboot without any UI)
/// and reach the UI as plain strings in a `CompanionStatus` message, or go
/// straight to Android (notification text, channel name). Both isolates get
/// the phone's locales from the platform through [PlatformDispatcher], so
/// looking the texts up there gives the same language as the UI, which also
/// follows the phone, without changing the isolate message format.
///
/// A text made before the phone's language changed stays in the old language
/// until it is made again (for example the notification until tracking is
/// restarted). Technical details from Android or the network inside these
/// texts stay as they come, usually English.
AppLocalizations appL10n([PlatformDispatcher? dispatcher]) =>
    lookupAppLocalizations(resolveAppLocales((dispatcher ?? PlatformDispatcher.instance).locales));
