import 'dart:ui' show Locale, PlatformDispatcher;

import 'package:flutter/foundation.dart' show SynchronousFuture, debugPrint;
import 'package:flutter/services.dart' show AssetBundle, rootBundle;
import 'package:material_ui/material_ui.dart'
    show BuildContext, GlobalMaterialLocalizations, LocalizationsDelegate;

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
