import 'dart:io' show Platform;
import 'dart:ui' show Locale, PlatformDispatcher;

import 'package:flutter/foundation.dart' show SynchronousFuture, debugPrint, visibleForTesting;
import 'package:flutter/services.dart' show AssetBundle, rootBundle;
import 'package:material_ui/material_ui.dart'
    show BuildContext, GlobalMaterialLocalizations, LocalizationsDelegate;

import '../car/car_screen.dart' show carScreen;
import 'app_localizations.dart';
import 'app_localizations_ja_phrased.dart';
import 'ja_phrases.dart';

export 'app_localizations.dart';

/// Texts for widgets, in the language MaterialApp resolved (the phone's
/// language if supported, otherwise English; see [resolveAppLocale]).
extension L10nContext on BuildContext {
  AppLocalizations get l10n => AppLocalizations.of(this);
}

/// For MaterialApp. The app's texts come from [phrasedJa]: Japanese breaks
/// lines only between phrases (vehicle-app#25). Not
/// AppLocalizations.localizationsDelegates: the
/// generated list uses the Material and Cupertino localizations of
/// flutter_localizations, which material_ui does not read (as in the rider
/// app). material_ui's list brings its Material, Cupertino and Widgets
/// localizations.
const appLocalizationsDelegates = <LocalizationsDelegate<dynamic>>[
  phrasedJa,
  ...GlobalMaterialLocalizations.delegates,
];

/// AppLocalizations.delegate, but Japanese with [JaPhrases]: line breaks
/// only between phrases (「位置を／共有しています。」, not 「共有していま／す。」).
/// Loads at once (a SynchronousFuture, so no empty first frame) after
/// [loadJaPhrases].
const phrasedJa = _PhrasedJaDelegate();

/// Reads the phrase model for [phrasedJa]; main() waits for it before the
/// first frame, as do the tests (test/flutter_test_config.dart). If it
/// cannot be read, the Japanese texts stay plain (line breaks anywhere)
/// rather than the app not starting.
Future<void> loadJaPhrases([AssetBundle? bundle]) async {
  if (_jaPhrases != null || _jaPhrasesFailed) return;
  try {
    _jaPhrases = await JaPhrases.load(bundle ?? rootBundle);
  } catch (e) {
    _jaPhrasesFailed = true;
    debugPrint('Japanese line breaks off, phrase model not read: $e');
  }
}

bool _jaPhrasesFailed = false;

JaPhrases? _jaPhrases;

/// [text] from the server (checklist questions and help) with Japanese line
/// breaks only between phrases, as the app's own texts: no lonely 「ん」 at
/// the end of 「…お酒を飲んでいません」. Unchanged without Japanese
/// characters or before [loadJaPhrases].
String phrasedText(String text) => _japanese.hasMatch(text) ? (_jaPhrases?.call(text) ?? text) : text;

/// Hiragana, katakana and kanji.
final _japanese = RegExp(r'[\u3041-\u30FF\u3400-\u4DBF\u4E00-\u9FFF]');

class _PhrasedJaDelegate extends LocalizationsDelegate<AppLocalizations> {
  const _PhrasedJaDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    if (locale.languageCode != 'ja') return AppLocalizations.delegate.load(locale);
    if (_jaPhrases == null && !_jaPhrasesFailed) return loadJaPhrases().then((_) => _ja());
    return SynchronousFuture(_ja());
  }

  /// Phrased Japanese, or plain if the model could not be read.
  AppLocalizations _ja() {
    final phrases = _jaPhrases;
    return phrases == null ? lookupAppLocalizations(const Locale('ja')) : AppLocalizationsJaPhrased(phrases);
  }

  @override
  bool isSupported(Locale locale) => AppLocalizations.delegate.isSupported(locale);

  @override
  bool shouldReload(_PhrasedJaDelegate old) => false;
}

/// The supported locale for [locale]: same language, else English.
Locale resolveAppLocale(Locale? locale) {
  for (final s in AppLocalizations.supportedLocales) {
    if (s.languageCode == locale?.languageCode) return s;
  }
  return const Locale('en');
}

/// The languages the system asks for, read from [env] as glibc reads it
/// (vehicle-app#177): the locale is the first set of `LC_ALL`, `LC_MESSAGES`
/// and `LANG`; `LANGUAGE` (a list, `ja:en`) goes before it, but only with a
/// real locale. `C` and `POSIX` are no language. `ja_JP.UTF-8@x` gives
/// `ja_JP`.
List<Locale> systemLocales(Map<String, String> env) {
  String? first(List<String> names) {
    for (final n in names) {
      final v = env[n];
      if (v != null && v.isNotEmpty) return v;
    }
    return null;
  }

  Locale? parse(String value) {
    final name = value.split('@').first.split('.').first;
    if (name.isEmpty || name == 'C' || name == 'POSIX') return null;
    final parts = name.split('_');
    if (!RegExp(r'^[a-zA-Z]{2,3}$').hasMatch(parts.first)) return null;
    final country = parts.length > 1 && RegExp(r'^[a-zA-Z]{2}$|^[0-9]{3}$').hasMatch(parts[1]) ? parts[1] : null;
    return Locale(parts.first.toLowerCase(), country?.toUpperCase());
  }

  final locale = first(const ['LC_ALL', 'LC_MESSAGES', 'LANG']);
  final primary = locale == null ? null : parse(locale);
  if (primary == null) return const [];
  final result = <Locale>[];
  for (final l in [...?env['LANGUAGE']?.split(':').map(parse), primary]) {
    if (l != null && !result.contains(l)) result.add(l);
  }
  return result;
}

/// The locales Crew goes by, from those the platform [reported]. On a car
/// screen, ivi-homescreen reports only its built-in en-US, whatever the car's
/// language (vehicle-app#177); then the system's languages from [env] (the
/// process environment unless given) come first. A car really set to en-US
/// looks the same and gets en-US from the system too. Once the embedder
/// reports the real languages, they are used as they are.
List<Locale>? appLocales(List<Locale>? reported, {Map<String, String>? env}) {
  final embedderDefault = reported != null && reported.length == 1 && reported.first == const Locale('en', 'US');
  if (!carScreen || !embedderDefault) return reported;
  return [...systemLocales(env ?? systemEnvOverride ?? Platform.environment), ...reported];
}

/// Tests set this so the machine's own LANG never changes their texts; null:
/// the process environment.
@visibleForTesting
Map<String, String>? systemEnvOverride;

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
/// the phone's locales from the platform through [PlatformDispatcher] (on a
/// car screen with the system's languages, see [appLocales]), so
/// looking the texts up there gives the same language as the UI, which also
/// follows the phone, without changing the isolate message format.
///
/// A text made before the phone's language changed stays in the old language
/// until it is made again (for example the notification until tracking is
/// restarted). Technical details from Android or the network inside these
/// texts stay as they come, usually English.
AppLocalizations appL10n([PlatformDispatcher? dispatcher]) =>
    lookupAppLocalizations(resolveAppLocales(appLocales((dispatcher ?? PlatformDispatcher.instance).locales)));
