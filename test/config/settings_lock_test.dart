import 'package:buspilot_vehicle/src/config/settings_screen.dart';
import 'package:buspilot_vehicle/src/config/tracking_config.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/ja_text.dart';
import '../helpers/localized_app.dart';

// vehicle-app#163: whoever holds the phone can open the settings, so the
// device ID and the vehicle token are hidden and locked until a press and
// hold and a confirmation, the same as leaving kiosk mode.
void main() {
  const id = 'bpv-3f9c2a71d04e4b6c9a1f0e52c7b8d913';
  const token = 'vehicle-token-secret-1234';
  const config = TrackingConfig(
    serverUrl: 'https://engine.example.org/v1/positions',
    deviceId: id,
    engineUrl: 'https://engine.example.org',
    vehicleToken: token,
  );

  Future<List<TrackingConfig>> pump(WidgetTester tester, TrackingConfig initial, {Locale locale = const Locale('en')}) async {
    final saved = <TrackingConfig>[];
    await tester.pumpWidget(
      localizedApp(
        SettingsScreen(initial: initial, onSave: (c) async => saved.add(c), allowHttp: false),
        locale: locale,
        branded: true,
      ),
    );
    await tester.pumpAndSettle();
    return saved;
  }

  EditableText field(WidgetTester tester, String label) =>
      tester.widget<EditableText>(find.descendant(of: find.widgetWithText(TextFormField, label), matching: find.byType(EditableText)));

  Future<void> unlock(WidgetTester tester) async {
    await tester.longPress(find.byKey(const Key('settings-unlock')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Show'));
    await tester.pumpAndSettle();
  }

  test('maskId shows only the ends of a long ID', () {
    expect(maskId(id), '••••••••d913');
    expect(maskId('abcdefghijklmnop'), '••••••••mnop');
    expect(maskId('12345678'), '••••••••');
    expect(maskId(''), '');
  });

  testWidgets('locked: the ID is masked, the token hidden, nothing can be changed', (tester) async {
    await pump(tester, config);
    expect(findText(id), findsNothing);
    expect(findText('••••••••d913'), findsOneWidget);
    expect(find.byTooltip('New random ID'), findsNothing);
    expect(find.byTooltip('Show'), findsNothing);

    final tokenField = field(tester, 'Vehicle token');
    expect(tokenField.obscureText, isTrue);
    expect(tokenField.readOnly, isTrue);
    expect(field(tester, 'Buspilot address').readOnly, isTrue);
    expect(field(tester, 'Device ID').readOnly, isTrue);
    expect(field(tester, 'Engine URL').readOnly, isTrue);
  });

  testWidgets('a tap does not open it; press and hold, then Cancel, keeps it locked', (tester) async {
    await pump(tester, config);
    await tester.tap(find.byKey(const Key('settings-unlock')));
    await tester.pump();
    expect(findText('Press and hold to show them.'), findsOneWidget);
    expect(find.byType(AlertDialog), findsNothing);

    await tester.longPress(find.byKey(const Key('settings-unlock')));
    await tester.pumpAndSettle();
    expect(findText('Show the ID and the token?'), findsOneWidget);
    await tester.tap(findText('Cancel'));
    await tester.pumpAndSettle();
    expect(findText(id), findsNothing);
    expect(find.byKey(const Key('settings-unlock')), findsOneWidget);
  });

  testWidgets('press and hold and confirm: the ID shows and can be changed', (tester) async {
    final saved = await pump(tester, config);
    await unlock(tester);
    expect(find.byKey(const Key('settings-unlock')), findsNothing);
    expect(findText(id), findsOneWidget);
    expect(field(tester, 'Device ID').readOnly, isFalse);
    // The token stays hidden until "Show" next to it.
    expect(field(tester, 'Vehicle token').obscureText, isTrue);
    expect(field(tester, 'Vehicle token').readOnly, isFalse);

    await tester.tap(find.byTooltip('New random ID'));
    await tester.pump();
    await tester.tap(find.byKey(const Key('settings-save')));
    await tester.pumpAndSettle();
    expect(saved.single.deviceId, isNot(id));
    expect(saved.single.deviceId, matches(RegExp(r'^bpv-[0-9a-f]{32}$')));
    expect(saved.single.vehicleToken, token);
  });

  testWidgets('saving while locked keeps the ID and the token', (tester) async {
    final saved = await pump(tester, config);
    await tester.enterText(findWidgetWithText(TextFormField, 'Interval (seconds)').first, '15');
    await tester.pump();
    await tester.tap(find.byKey(const Key('settings-save')));
    await tester.pumpAndSettle();
    expect(saved.single.intervalSeconds, 15);
    expect(saved.single.deviceId, id);
    expect(saved.single.vehicleToken, token);
    expect(saved.single.serverUrl, config.serverUrl);
  });

  testWidgets('nothing set yet: nothing to hide, no lock', (tester) async {
    await pump(tester, const TrackingConfig(serverUrl: '', deviceId: ''));
    expect(find.byKey(const Key('settings-unlock')), findsNothing);
    expect(field(tester, 'Device ID').readOnly, isFalse);
  });

  testWidgets('Japanese: the lock in plain words', (tester) async {
    await pump(tester, config, locale: const Locale('ja'));
    expect(findText('表示・変更（長押し）'), findsOneWidget);
    await tester.longPress(find.byKey(const Key('settings-unlock')));
    await tester.pumpAndSettle();
    expect(findText('IDとトークンを表示しますか？'), findsOneWidget);
    expect(findText('表示する'), findsOneWidget);
  });

  testWidgets('a bus phone not set up yet: locked with its new ID, and Save asks to scan the code', (tester) async {
    // The store makes an ID on first use, so the address is empty but the ID is not.
    final saved = <TrackingConfig>[];
    await tester.pumpWidget(
      localizedApp(
        SettingsScreen(
          initial: const TrackingConfig(serverUrl: '', deviceId: id),
          onSave: (c) async => saved.add(c),
          allowHttp: false,
          scanHint: true,
        ),
        branded: true,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('settings-unlock')), findsOneWidget);
    await tester.tap(find.byKey(const Key('settings-save')));
    await tester.pumpAndSettle();
    expect(saved, isEmpty);
    expect(findText('Missing. Scan the code from the office again.'), findsOneWidget);
  });

  testWidgets('it locks again when the app goes to the background, unless something was changed', (tester) async {
    // No frames are drawn while the app is in the background: look after it is back.
    Future<void> awayAndBack() async {
      for (final s in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]) {
        tester.binding.handleAppLifecycleStateChanged(s);
      }
      for (final s in [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) {
        tester.binding.handleAppLifecycleStateChanged(s);
      }
      await tester.pumpAndSettle();
    }

    await pump(tester, config);
    await unlock(tester);
    expect(findText(id), findsOneWidget);
    await awayAndBack();
    expect(findText(id), findsNothing);
    expect(findText('••••••••d913'), findsOneWidget);
    expect(find.byKey(const Key('settings-unlock')), findsOneWidget);

    await unlock(tester);
    await tester.tap(find.byTooltip('New random ID'));
    await tester.pump();
    await awayAndBack();
    expect(find.byKey(const Key('settings-unlock')), findsNothing);
  });
}
