import 'package:buspilot_vehicle/src/car/car_road_map.dart';
import 'package:buspilot_vehicle/src/map/map_style.dart';
import 'package:buspilot_vehicle/src/map/map_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  // The website sends exactly these four on to the driving map (vehicle-app#263).
  test('the driving map for each language, by day and at night', () {
    const at = 'https://buspilot.org/maps/styles';
    expect(mapStyleFor('ja', Brightness.light), '$at/drive-ja.json');
    expect(mapStyleFor('ja', Brightness.dark), '$at/drive-ja-dark.json');
    expect(mapStyleFor('en', Brightness.light), '$at/drive-en.json');
    expect(mapStyleFor('de', Brightness.dark), '$at/drive-en-dark.json');
  });

  test('golden hour and the quiet map have the same four each (vehicle-app#266)', () {
    const at = 'https://buspilot.org/maps/styles';
    expect(mapStyleFor('ja', Brightness.light, MapTheme.goldenHour), '$at/drive-golden-ja.json');
    expect(mapStyleFor('en', Brightness.dark, MapTheme.goldenHour), '$at/drive-golden-en-dark.json');
    expect(mapStyleFor('ja', Brightness.dark, MapTheme.quiet), '$at/buspilot-ja-dark.json');
    expect(mapStyleFor('en', Brightness.light, MapTheme.quiet), '$at/buspilot-en.json');
  });

  testWidgets('a long credit stays whole on a narrow map', (tester) async {
    const credit = 'Karida Maps | © OpenStreetMap contributors © OpenMapTiles | 国土地理院 電子国土基本図（地名情報） (加工して作成)';
    await tester.pumpWidget(
      const MaterialApp(
        home: Center(
          child: SizedBox(
            width: 320,
            height: 400,
            child: Stack(children: [Positioned(left: 4, right: 4, bottom: 2, child: CarMapCredit(credit))]),
          ),
        ),
      ),
    );
    final map = tester.getRect(find.byType(Stack).last);
    final text = tester.getRect(find.text(credit));
    expect(text.left, greaterThanOrEqualTo(map.left));
    expect(text.right, lessThanOrEqualTo(map.right));
    expect(text.top, greaterThan(map.center.dy), reason: 'it covers only the bottom');
  });
}
