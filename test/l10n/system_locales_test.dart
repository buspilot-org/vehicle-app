// The car screen's language from the system (vehicle-app#177).
import 'dart:ui' show Locale;

import 'package:buspilot_vehicle/src/car/car_screen.dart';
import 'package:buspilot_vehicle/src/l10n/l10n.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('systemLocales', () {
    test('reads the locale as glibc does', () {
      expect(systemLocales({'LANG': 'ja_JP.UTF-8'}), const [Locale('ja', 'JP')]);
      expect(systemLocales({'LANG': 'en_US.UTF-8', 'LC_MESSAGES': 'ja_JP.UTF-8'}), const [Locale('ja', 'JP')]);
      expect(systemLocales({'LANG': 'en_US.UTF-8', 'LC_MESSAGES': 'en_GB', 'LC_ALL': 'ja_JP.eucJP'}), const [
        Locale('ja', 'JP'),
      ]);
      expect(systemLocales({'LANG': 'ja'}), const [Locale('ja')]);
      expect(systemLocales({'LANG': 'de_DE.UTF-8@euro'}), const [Locale('de', 'DE')]);
      expect(systemLocales({'LANG': 'ja_JP.UTF-8@x'}), const [Locale('ja', 'JP')]);
      expect(systemLocales({'LANG': 'JA_jp'}), const [Locale('ja', 'JP')]);
    });

    test('LANGUAGE goes first, only with a real locale', () {
      expect(systemLocales({'LANGUAGE': 'ja:en', 'LANG': 'en_US.UTF-8'}), const [
        Locale('ja'),
        Locale('en'),
        Locale('en', 'US'),
      ]);
      expect(systemLocales({'LANGUAGE': 'ja', 'LANG': 'C.UTF-8'}), isEmpty);
      expect(systemLocales({'LANGUAGE': 'ja::ja:en_US', 'LANG': 'en_US.UTF-8'}), const [
        Locale('ja'),
        Locale('en', 'US'),
      ]);
    });

    test('no language without a locale', () {
      expect(systemLocales({}), isEmpty);
      expect(systemLocales({'LANG': ''}), isEmpty);
      expect(systemLocales({'LANG': 'C'}), isEmpty);
      expect(systemLocales({'LANG': 'POSIX'}), isEmpty);
      expect(systemLocales({'LANG': 'C.UTF-8'}), isEmpty);
    });
  });

  group('appLocales', () {
    tearDown(() => carScreenOverride = false);
    const embedderDefault = [Locale('en', 'US')];

    test('a car screen goes by the system when the embedder only gives its en-US', () {
      carScreenOverride = true;
      final locales = appLocales(embedderDefault, env: {'LANG': 'ja_JP.UTF-8'});
      expect(locales, const [Locale('ja', 'JP'), Locale('en', 'US')]);
      expect(resolveAppLocales(locales), const Locale('ja'));
      expect(resolveAppLocales(appLocales(embedderDefault, env: {'LANG': 'C.UTF-8'})), const Locale('en'));
    });

    test('real locales from the embedder stay as they are', () {
      carScreenOverride = true;
      const reported = [Locale('en', 'GB'), Locale('ja')];
      expect(appLocales(reported, env: {'LANG': 'ja_JP.UTF-8'}), reported);
    });

    test('phones keep what the platform reports', () {
      carScreenOverride = false;
      expect(appLocales(embedderDefault, env: {'LANG': 'ja_JP.UTF-8'}), embedderDefault);
      expect(appLocales(null, env: {'LANG': 'ja_JP.UTF-8'}), isNull);
    });
  });
}
