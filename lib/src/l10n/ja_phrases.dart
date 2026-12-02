import 'package:budoux_dart/budoux.dart';
import 'package:flutter/services.dart' show AssetBundle;

/// U+2060 WORD JOINER: no line break here, zero width.
const wordJoiner = '⁠';

/// The BudouX model for Japanese (Apache License 2.0), from the budoux_dart
/// package; listed in pubspec.yaml so it is bundled.
const budouxJaModel = 'packages/budoux_dart/models/ja.json';

/// Line breaks between Japanese phrases only (vehicle-app#25).
///
/// Flutter breaks Japanese text after any character, so a sentence could end
/// with a lonely 「す。」 on its own line (「共有していま／す。」). Flutter has
/// no phrase-based breaking, so this splits a text into phrases with BudouX
/// and joins the characters inside each phrase with [wordJoiner]: the text
/// then breaks only between phrases (「位置を／共有しています。」), at spaces and
/// at line breaks. A phrase wider than the line still breaks inside.
///
/// Used for the app's Japanese UI texts (see `phrasedJa` in l10n.dart);
/// texts made without a BuildContext (notification, background service)
/// stay plain.
class JaPhrases {
  JaPhrases(this._budoux);

  static Future<JaPhrases> load(AssetBundle bundle) async => JaPhrases(BudouX(await bundle.loadString(budouxJaModel)));

  final BudouX _budoux;
  final _cache = <String, String>{};

  /// [text] with its phrases joined; unchanged if it has fewer than two
  /// phrases.
  String call(String text) => _cache[text] ??= joinPhrases(_budoux.parse(text));
}

/// The [phrases] as one text, with [wordJoiner] between the characters of
/// each phrase, except next to white space and inside a surrogate pair
/// (𠮷). A last phrase of one or two characters (「する」, 「間隔」) joins the
/// one before, so it never stands alone on the last line. Unchanged (plain
/// concatenation) for fewer than two phrases.
String joinPhrases(List<String> phrases) {
  if (phrases.length < 2) return phrases.join();
  if (phrases.last.replaceAll(_punctuation, '').runes.length <= 2) {
    phrases = [...phrases.sublist(0, phrases.length - 2), phrases[phrases.length - 2] + phrases.last];
    if (phrases.length < 2) return phrases.join();
  }
  final out = StringBuffer();
  for (final phrase in phrases) {
    for (var i = 0; i < phrase.length; i++) {
      final c = phrase.codeUnitAt(i);
      if (i > 0 && !_isSpace(phrase.codeUnitAt(i - 1)) && !_isSpace(c) && !_isLowSurrogate(c)) out.write(wordJoiner);
      out.writeCharCode(c);
    }
  }
  return out.toString();
}

final _punctuation = RegExp(r'[。、！？!?.,：:）」』)\s]');

bool _isSpace(int c) => c == 0x20 || c == 0x0A || c == 0x09 || c == 0x3000 || c == 0xA0;

bool _isLowSurrogate(int c) => c >= 0xDC00 && c <= 0xDFFF;
