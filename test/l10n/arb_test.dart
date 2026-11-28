import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Every ARB file has the template's keys, and each translation uses the
/// same placeholders as the English text.
void main() {
  Map<String, Object?> read(String lang) =>
      jsonDecode(File('lib/src/l10n/app_$lang.arb').readAsStringSync())
          as Map<String, Object?>;

  final template = read('en');
  Set<String> messageKeys(Map<String, Object?> arb) =>
      arb.keys.where((k) => !k.startsWith('@')).toSet();
  Set<String> placeholders(String text) => {
    // Top-level {name} and the selector of {count, plural, ...}.
    for (final m in RegExp(r'\{(\w+)[,}]').allMatches(text)) m.group(1)!,
  };

  for (final lang in ['ja', 'de']) {
    group('app_$lang.arb', () {
      final arb = read(lang);

      test('has the same keys as app_en.arb', () {
        expect(messageKeys(arb), messageKeys(template));
      });

      test('uses the same placeholders', () {
        for (final key in messageKeys(template)) {
          final text = arb[key];
          if (text is! String) continue; // Reported by the key test.
          expect(
            placeholders(text),
            placeholders(template[key]! as String),
            reason: key,
          );
        }
      });
    });
  }

  test('Japanese texts follow the brand voice', () {
    final arb = read('ja');
    for (final key in messageKeys(arb)) {
      final text = arb[key]! as String;
      // No exclamation marks; avoid 遅延 and エラー (brand README, Voice).
      for (final banned in ['!', '！', '遅延', 'エラー']) {
        expect(text, isNot(contains(banned)), reason: key);
      }
    }
  });
}
