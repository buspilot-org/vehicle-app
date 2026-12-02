import 'package:budoux_dart/budoux.dart';
import 'package:characters/characters.dart';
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

  /// [text] with its phrases joined (see [joinPhrases]). Remembers up to
  /// 2,000 texts; texts with changing values (seconds ago, errors) would
  /// otherwise pile up over a long shift.
  String call(String text) {
    final known = _cache[text];
    if (known != null) return known;
    if (_cache.length >= 2000) _cache.clear();
    return _cache[text] = joinPhrases(_budoux.parse(text));
  }
}

/// The [phrases] as one text, with [wordJoiner] between the characters
/// (grapheme clusters: 𠮷, ⚠️, 葛󠄀 with its variation selector, が written
/// as か + ゛) of each phrase, except next to white space. A last phrase of
/// one or two characters (「する」, 「間隔」) joins the one before, so it never
/// stands alone on the last line. A text of one phrase is joined as a whole.
String joinPhrases(List<String> phrases) {
  if (phrases.length >= 2 && phrases.last.replaceAll(_punctuation, '').runes.length <= 2) {
    phrases = [...phrases.sublist(0, phrases.length - 2), phrases[phrases.length - 2] + phrases.last];
  }
  final text = phrases.join();
  // Code unit offsets where a phrase starts: a break may stay there.
  final starts = <int>{};
  var at = 0;
  for (final p in phrases) {
    starts.add(at);
    at += p.length;
  }
  final out = StringBuffer();
  var offset = 0;
  String? previous;
  for (final c in text.characters) {
    if (previous != null && !starts.contains(offset) && !_isSpace(previous) && !_isSpace(c)) out.write(wordJoiner);
    out.write(c);
    offset += c.length;
    previous = c;
  }
  return out.toString();
}

final _punctuation = RegExp(r'[。、！？!?.,：:）」』)\s]');

bool _isSpace(String c) => c.trim().isEmpty;
