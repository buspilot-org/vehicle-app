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
    final spaced = RegExp(r'[\u3040-\u30ff\u4e00-\u9fff] Buspilot|Buspilot(?: Office| Crew)? [\u3040-\u30ff\u4e00-\u9fff]');
    final wrong = <String>[];
    arb.forEach((key, value) {
      if (key.startsWith('@') || value is! String || key == 'appTitle') return;
      if (value.contains('バスパイロット') || spaced.hasMatch(value)) wrong.add(key);
    });
    expect(wrong, isEmpty);
    expect(arb['appTitle'], 'バスパイロット クルー');
  });
}
