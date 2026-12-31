// The service's name in the Japanese texts: sentences say the Latin
// Buspilot (Buspilot Crew, Buspilot Office) with no spaces around it, as
// the website and the name under the icon do; バスパイロット is only the
// app's title.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Japanese texts name the service Buspilot, バスパイロット only as the title', () {
    final arb = jsonDecode(File('lib/src/l10n/app_ja.arb').readAsStringSync()) as Map<String, dynamic>;
    // Japanese letters and punctuation, full-width forms; any kind of space.
    const ja = r'[\u3000-\u30ff\u3400-\u9fff\uff00-\uffef]';
    const space = r'[ \u3000\u00a0]';
    final spaced = RegExp('$ja${space}Buspilot|Buspilot(?: Office| Crew)?$space$ja');
    final wrong = <String>[];
    arb.forEach((key, value) {
      if (key.startsWith('@') || value is! String || key == 'appTitle') return;
      if (value.contains('バスパイロット') || spaced.hasMatch(value)) wrong.add(key);
    });
    // The few texts that Android itself shows (vehicle-app#257).
    final android = File('android/app/src/main/res/values-ja/strings.xml').readAsStringSync();
    if (android.contains('バスパイロット') || spaced.hasMatch(android)) wrong.add('strings.xml');
    expect(wrong, isEmpty);
    expect(arb['appTitle'], 'バスパイロット クルー');
  });
}
