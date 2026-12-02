// The bundled brand font must draw the texts that come from the server, not
// only the app's own strings (vehicle-app#48): the alcohol check questions
// of the server (private.alcohol_check_short_question and
// private.build_alcohol_check_items, server migrations up to
// 20261206120000_alcohol_drive_words.sql), stop and route names, operator
// names and notes. A character missing from the subset rendered blank in
// tests and in another font on the phone (「お を ん」).
//
// Reads the character map (cmap) of each bundled TTF, so it fails on a
// missing glyph without a screenshot.
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

/// The server's alcohol check texts (labels, help, choices), ja and en.
const alcoholCheckTexts = [
  // Short check, before the drive (alcohol_check_short_question, 8–24 h).
  '8時間以内にお酒を飲んでいません', '12時間以内にお酒を飲んでいません', '24時間以内にお酒を飲んでいません',
  'I have not drunk alcohol in the last 12 hours',
  // Short check, after the drive.
  'この運行中、お酒を飲んでいません', 'I did not drink alcohol during this drive',
  '測定値（mg/L）', 'Reading (mg/L)',
  'アルコール検知器がある場合だけ。0.00より大きいと乗務を開始できません',
  'Only if you have an alcohol detector. Above 0.00, the drive cannot start',
  'アルコール検知器がある場合だけ。0.00より大きいときは、事務所に連絡してください',
  'Only if you have an alcohol detector. Above 0.00, please contact the office',
  // Full check.
  '確認者', 'Checked by', '確認方法', 'Method', '対面', 'Face to face', 'ビデオ通話', 'Video call', '電話', 'Phone',
  '使用したアルコール検知器', 'Alcohol detector used',
  '0.00より大きいと乗務を開始できません', 'Above 0.00, the drive cannot start',
  '0.00より大きいときは、事務所に連絡してください', 'Above 0.00, please contact the office',
  '酒気帯びの有無', 'Alcohol detected', '指示事項', 'Instructions given',
  // Checklist names (private.alcohol_check_name).
  '乗務前の飲酒確認', 'Alcohol self-check before driving', '乗務後の飲酒確認', 'Alcohol self-check after driving',
  '乗務前アルコールチェック', 'Alcohol check before driving', '乗務後アルコールチェック', 'Alcohol check after driving',
];

/// Typical stop, route and operator names and office notes of private buses
/// (schools, kindergartens, hotels, factories) across Japan.
const placeAndNoteTexts = [
  '新神戸駅',
  '北野坂',
  '三宮',
  '元町',
  '北野自動車学校',
  '学校前',
  '正門',
  '裏門',
  '市役所前',
  '県庁前',
  '中央病院',
  '駅前ロータリー',
  '公民館',
  '小学校',
  '中学校',
  '幼稚園',
  '保育園',
  '体育館',
  '図書館',
  '団地',
  '一丁目',
  '郵便局',
  '消防署',
  '交番前',
  '神社前',
  '工場',
  '温泉旅館',
  '介護施設',
  '老人ホーム',
  '渋谷',
  '梅田',
  '心斎橋',
  '嵐山',
  '祇園',
  '嵯峨野',
  '宇治',
  '鶴見',
  '栃木',
  '茨城',
  '埼玉',
  '岐阜',
  '鹿児島',
  '那覇',
  '札幌',
  '函館',
  '仙台',
  '熊本',
  '大分',
  '愛媛',
  '徳島',
  '香川',
  '高知',
  '奈良',
  '滋賀',
  '髙島屋前',
  '長﨑',
  '塚本',
  '琢磨',
  '槇尾',
  '岡崎',
  '藤沢',
  '桜ヶ丘',
  '杜',
  '旭川',
  '帯広',
  '釧路',
  '朝便',
  '夕便',
  '送迎',
  '遅れ',
  '渋滞',
  '迂回',
  '工事中',
  '通行止め',
  '雪',
  '凍結',
  '欠席',
  '連絡',
];

/// The code points of [ttf]'s Unicode cmap: the full-Unicode subtable
/// (format 12, (3,10) or (0,4)) when there is one, else the BMP subtable
/// (format 4, (3,1) or (0,3)), as a renderer picks it.
Set<int> codePoints(Uint8List ttf) {
  final d = ByteData.sublistView(ttf);
  final tables = d.getUint16(4);
  var cmap = -1;
  for (var i = 0; i < tables; i++) {
    final r = 12 + 16 * i;
    if (String.fromCharCodes(ttf.sublist(r, r + 4)) == 'cmap') cmap = d.getUint32(r + 8);
  }
  if (cmap < 0) throw const FormatException('no cmap');
  int? full, bmp;
  for (var i = 0; i < d.getUint16(cmap + 2); i++) {
    final r = cmap + 4 + 8 * i;
    final id = (d.getUint16(r), d.getUint16(r + 2));
    final sub = cmap + d.getUint32(r + 4);
    if (id == (3, 10) || id == (0, 4)) full ??= sub;
    if (id == (3, 1) || id == (0, 3)) bmp ??= sub;
  }
  final sub = full ?? bmp ?? (throw const FormatException('no Unicode cmap'));
  final out = <int>{};
  switch (d.getUint16(sub)) {
    case 4:
      final segs = d.getUint16(sub + 6) ~/ 2;
      final ends = sub + 14, starts = ends + 2 * segs + 2, deltas = starts + 2 * segs, offsets = deltas + 2 * segs;
      for (var s = 0; s < segs; s++) {
        final start = d.getUint16(starts + 2 * s), end = d.getUint16(ends + 2 * s);
        final delta = d.getUint16(deltas + 2 * s), offset = d.getUint16(offsets + 2 * s);
        for (var c = start; c <= end && c != 0xFFFF; c++) {
          final glyph = offset == 0 ? (c + delta) & 0xFFFF : _glyphAt(d, offsets + 2 * s + offset + 2 * (c - start), delta);
          if (glyph != 0) out.add(c);
        }
      }
    case 12:
      for (var g = 0; g < d.getUint32(sub + 12); g++) {
        final r = sub + 16 + 12 * g;
        for (var c = d.getUint32(r); c <= d.getUint32(r + 4); c++) {
          out.add(c);
        }
      }
  }
  return out;
}

int _glyphAt(ByteData d, int at, int delta) {
  final g = d.getUint16(at);
  return g == 0 ? 0 : (g + delta) & 0xFFFF;
}

/// The characters of [texts] that [font] has no glyph for (spaces aside).
String missing(Set<int> font, Iterable<String> texts) => ({for (final t in texts) ...t.runes}..removeWhere((c) => c == 0x20 || font.contains(c))).map(String.fromCharCode).join();

void main() {
  for (final weight in ['Medium', 'Bold', 'ExtraBold']) {
    group('MPLUSRounded1c-$weight', () {
      final font = codePoints(File('assets/fonts/MPLUSRounded1c-$weight.ttf').readAsBytesSync());

      test('has the server alcohol check texts', () {
        expect(missing(font, alcoholCheckTexts), isEmpty, reason: 'run tool/subset_fonts.py');
      });

      test('has typical stop, route and operator names and notes', () {
        expect(missing(font, placeAndNoteTexts), isEmpty, reason: 'run tool/subset_fonts.py');
      });

      test('has the kanji outside JIS and names from abroad (vehicle-app#23)', () {
        // 常用漢字 of 2010, name and old forms that CP932 does not have,
        // Vietnamese and Portuguese names, symbols of office notes.
        expect(
          missing(font, ['剝 頰 塡 𠮟 𠮷野 麵 瀆', 'Nguyễn Thị Hương', 'Trần Văn Đức', 'João Gonçalves', '℃ ① ⑳ ■ ○ ★ ✓ ※ 〒 ₫ ₱ CO₂', '⽇ ⾧']),
          isEmpty,
          reason: 'run tool/subset_fonts.py',
        );
      });

      test('has JIS level 1 kanji (spot check)', () {
        // Spot checks across the level, plus the two of the issue.
        expect(missing(font, ['Kōbe Ōsaka Shōwa', '亜唖娃阿哀愛挨姶逢葵茜穐悪握渥旭葦芦鯵梓圧斡扱宛姐虻飴絢綾鮎或粟袷安庵按暗案闇鞍杏', '酒飲', '腕']), isEmpty);
      });
    });
  }

  test('the check reads the cmap: a character outside the subset is reported', () {
    final font = codePoints(File('assets/fonts/MPLUSRounded1c-Medium.ttf').readAsBytesSync());
    // 鷗 (U+9DD7) is not in M PLUS Rounded 1c at all; the phone draws it.
    expect(missing(font, ['森鷗外']), '鷗');
  });
}
