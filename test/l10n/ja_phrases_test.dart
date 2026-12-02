// Japanese line breaks only between phrases (vehicle-app#25): no lonely
// 「す。」 on a line of its own.
import 'dart:convert';
import 'dart:io';

import 'package:buspilot_vehicle/src/l10n/ja_phrases.dart';
import 'package:buspilot_vehicle/src/l10n/l10n.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../tool/gen_ja_phrased.dart' as gen;

/// The lines of [text] laid out in [style] at [width], word joiners removed.
List<String> lines(String text, TextStyle style, double width) {
  final painter = TextPainter(
    text: TextSpan(text: text, style: style),
    textDirection: TextDirection.ltr,
  )..layout(maxWidth: width);
  final out = <String>[];
  var start = 0;
  while (start < text.length) {
    final end = painter.getLineBoundary(TextPosition(offset: start)).end;
    if (end <= start) break;
    out.add(text.substring(start, end).replaceAll(wordJoiner, '').trim());
    start = end;
    while (start < text.length && text[start] == '\n') {
      start++;
    }
  }
  painter.dispose();
  return out;
}

/// Lines of one or two characters in a text of several lines.
List<String> lonely(List<String> lines) => lines.length < 2
    ? const []
    : [
        for (final l in lines)
          if (l.runes.length <= 2) l,
      ];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late JaPhrases phrases;

  setUpAll(() async {
    phrases = await JaPhrases.load(rootBundle);
    final brand = FontLoader('M PLUS Rounded 1c');
    for (final w in ['Medium', 'Bold', 'ExtraBold']) {
      brand.addFont(Future.value(ByteData.sublistView(File('assets/fonts/MPLUSRounded1c-$w.ttf').readAsBytesSync())));
    }
    await brand.load();
  });

  test('the phrased Japanese texts are up to date (run dart run tool/gen_ja_phrased.dart)', () {
    final abstract = File(gen.source).readAsStringSync();
    final phrased = File(gen.target).readAsStringSync();
    expect(phrased, gen.generate(abstract));
    // Every text of AppLocalizations is phrased: a member the generator's
    // patterns missed (a wrapped signature) would stay plain.
    final texts = RegExp(r'^  String (get )?\w+[;(]', multiLine: true).allMatches(abstract).length;
    expect('@override'.allMatches(phrased).length, texts);
  });

  test('joins the characters of a phrase, not across phrases, spaces or a character of several code units', () {
    expect(joinPhrases(['この', '端末から']), 'こ⁠の端⁠末⁠か⁠ら');
    expect(joinPhrases(['𠮷野さんが', '運転中']), '𠮷\u2060野\u2060さ\u2060ん\u2060が運\u2060転\u2060中');
    expect(joinPhrases(['Buspilot Crew', 'に', '届きます']), 'B\u2060u\u2060s\u2060p\u2060i\u2060l\u2060o\u2060t C\u2060r\u2060e\u2060wに届\u2060き\u2060ま\u2060す');
    // A short last phrase joins the one before: no lonely 「する」.
    expect(joinPhrases(['画面を', '止まらないように', 'する。']), '画\u2060面\u2060を止\u2060ま\u2060ら\u2060な\u2060い\u2060よ\u2060う\u2060に\u2060す\u2060る\u2060。');
    // One phrase is joined as a whole: no 「バッテリー高／温」.
    expect(joinPhrases(['乗務']), '乗\u2060務');
    expect(joinPhrases(['画面を', 'する。']), '画\u2060面\u2060を\u2060す\u2060る\u2060。');
    // Emoji, variation sequences (IVS) and combining marks stay whole.
    expect(joinPhrases(['⚠️タイヤを', '確認']), '⚠️\u2060タ\u2060イ\u2060ヤ\u2060を\u2060確\u2060認');
    expect(joinPhrases(['👨‍👩‍👧が', '乗る']), '👨‍👩‍👧\u2060が\u2060乗\u2060る');
    expect(joinPhrases(['葛\u{E0100}城さんが', '運転中']), '葛\u{E0100}\u2060城\u2060さ\u2060ん\u2060が運\u2060転\u2060中');
    expect(joinPhrases(['か\u3099っこう']), 'か\u3099\u2060っ\u2060こ\u2060う');
    expect(phrases('この端末から車両の位置を共有しています。').replaceAll(wordJoiner, ''), 'この端末から車両の位置を共有しています。');
  });

  test('breaks between phrases: 「位置を／共有しています。」, not 「共有していま／す。」', () {
    const style = TextStyle(fontFamily: 'M PLUS Rounded 1c', fontSize: 16, fontWeight: FontWeight.w500);
    const text = 'この端末から車両の位置を共有しています。';
    expect(lines(text, style, 300), ['この端末から車両の位置を共有していま', 'す。']);
    expect(lines(phrases(text), style, 300), ['この端末から車両の位置を', '共有しています。']);
  });

  test('no Japanese text leaves a line of one or two characters (360–393 dp phones)', () async {
    final ja = lookupAppLocalizations(const Locale('ja'));
    final arb = jsonDecode(File('lib/src/l10n/app_ja.arb').readAsStringSync()) as Map<String, dynamic>;
    final texts = [
      for (final MapEntry(:key, :value) in arb.entries)
        if (!key.startsWith('@') && value is String && !value.contains('{')) value,
      // Texts with values, with typical ones.
      ja.introHello('佐藤'),
      ja.startShiftOn('𠮷野台 送迎2号車'),
      ja.takeoverBody('2号車', '田中', '7:40'),
      ja.shiftSince('7:40'),
      ja.roadTo('北野坂'),
    ].map((t) => t.replaceAll(wordJoiner, ''));
    // Body text and titles of the app theme (lib/src/ui/theme.dart), in the
    // content width of a 360 dp and a 393 dp phone (16 or 24 dp padding,
    // list tiles with an icon, dialogs).
    const body = TextStyle(fontFamily: 'M PLUS Rounded 1c', fontSize: 16, fontWeight: FontWeight.w500);
    const title = TextStyle(fontFamily: 'M PLUS Rounded 1c', fontSize: 18, fontWeight: FontWeight.w700);
    const widths = [232.0, 264.0, 280.0, 296.0, 312.0, 328.0, 345.0, 361.0];
    final found = <String>[];
    var plainFound = 0;
    for (final text in texts) {
      for (final style in [body, title]) {
        // Titles get the wider places; a phrase wider than the line has
        // to break inside.
        for (final width in widths.where((w) => style == body || w >= 280)) {
          if (lonely(lines(text, style, width)).isNotEmpty) plainFound++;
          final l = lines(phrases(text), style, width);
          if (lonely(l).isNotEmpty) found.add('${style.fontSize} sp, $width dp: ${l.join(' / ')}');
        }
      }
    }
    // ignore: avoid_print
    print('without phrases: $plainFound, with phrases: ${found.length}');
    expect(found, isEmpty);
  });

  test('the app delegate gives phrased Japanese, plain English', () async {
    final ja = await phrasedJa.load(const Locale('ja'));
    final en = await phrasedJa.load(const Locale('en'));
    expect(ja.localeName, 'ja');
    expect(ja.shiftTrackingOn, contains(wordJoiner));
    expect(en.shiftTrackingOn, isNot(contains(wordJoiner)));
    // Texts made without a BuildContext (notification) stay plain.
    expect(lookupAppLocalizations(const Locale('ja')).shiftTrackingOn, isNot(contains(wordJoiner)));
  });

  test('server texts: phrased when Japanese, else unchanged', () {
    expect(phrasedText('12時間以内にお酒を飲んでいません'), contains(wordJoiner));
    expect(phrasedText('12時間以内にお酒を飲んでいません').replaceAll(wordJoiner, ''), '12時間以内にお酒を飲んでいません');
    expect(phrasedText('I have not drunk alcohol in the last 12 hours'), 'I have not drunk alcohol in the last 12 hours');
  });
}
