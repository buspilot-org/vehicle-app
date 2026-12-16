import 'package:buspilot_vehicle/src/config/settings_screen.dart';
import 'package:buspilot_vehicle/src/config/tracking_config.dart';
import 'package:buspilot_vehicle/src/setup/service_config.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/ja_text.dart';
import '../helpers/localized_app.dart';

// vehicle-app#169: in a build with a service (the Play build), a changed
// address on the settings screen must be that service's engine, the same
// rule as for the bus's code (#161): otherwise the positions with the ID,
// and the vehicle token sent to the engine address, would go to another host.
void main() {
  const service = ServiceConfig(
    supabaseUrl: 'https://project.example.org',
    supabaseKey: 'sb_publishable_test',
    positionsUrl: 'https://engine.example.org/v1/positions',
  );
  const config = TrackingConfig(
    serverUrl: 'https://engine.example.org/v1/positions',
    deviceId: 'bpv-3f9c2a71d04e4b6c9a1f0e52c7b8d913',
    engineUrl: 'https://engine.example.org',
    vehicleToken: 'vehicle-token-secret-1234',
  );
  const refused = 'This address cannot be used with this app. Please check with your office.';

  Future<List<TrackingConfig>> pump(WidgetTester tester, TrackingConfig initial, {ServiceConfig? service}) async {
    final saved = <TrackingConfig>[];
    await tester.pumpWidget(
      localizedApp(
        SettingsScreen(initial: initial, onSave: (c) async => saved.add(c), allowHttp: false, service: service),
        locale: const Locale('en'),
        branded: true,
      ),
    );
    await tester.pumpAndSettle();
    await tester.longPress(find.byKey(const Key('settings-unlock')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Show'));
    await tester.pumpAndSettle();
    return saved;
  }

  Future<void> type(WidgetTester tester, String label, String text) async {
    await tester.enterText(findWidgetWithText(TextFormField, label).first, text);
    await tester.pump();
  }

  Future<void> save(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('settings-save')));
    await tester.pumpAndSettle();
  }

  testWidgets('another host as the position address is refused', (tester) async {
    final saved = await pump(tester, config, service: service);
    await type(tester, 'Buspilot address', 'https://elsewhere.example.net/v1/positions');
    await save(tester);
    expect(saved, isEmpty);
    expect(findText(refused), findsOneWidget);
  });

  testWidgets('another host as the engine address is refused', (tester) async {
    final saved = await pump(tester, config, service: service);
    await type(tester, 'Engine URL', 'https://elsewhere.example.net');
    await save(tester);
    expect(saved, isEmpty);
    expect(findText(refused), findsOneWidget);
  });

  testWidgets('another port of the same host is refused too', (tester) async {
    final saved = await pump(tester, config, service: service);
    await type(tester, 'Engine URL', 'https://engine.example.org:8443');
    await save(tester);
    expect(saved, isEmpty);
    expect(findText(refused), findsOneWidget);
  });

  testWidgets('an address with a backslash is refused', (tester) async {
    final saved = await pump(tester, config, service: service);
    await type(tester, 'Engine URL', r'https://engine.example.org\@elsewhere.example.net');
    await save(tester);
    expect(saved, isEmpty);
  });

  testWidgets("the service's own addresses, or an empty engine address, are saved", (tester) async {
    final saved = await pump(tester, config, service: service);
    await type(tester, 'Buspilot address', 'https://ENGINE.example.org/v1/positions');
    await type(tester, 'Engine URL', '');
    await save(tester);
    expect(saved.single.serverUrl, 'https://ENGINE.example.org/v1/positions');
    expect(saved.single.engineUrl, '');
  });

  testWidgets('an address stored before is kept, so other settings can be saved', (tester) async {
    const older = TrackingConfig(
      serverUrl: 'https://older.example.net/v1/positions',
      deviceId: 'bpv-3f9c2a71d04e4b6c9a1f0e52c7b8d913',
    );
    final saved = await pump(tester, older, service: service);
    await type(tester, 'Interval (seconds)', '15');
    await save(tester);
    expect(saved.single.serverUrl, older.serverUrl);
    expect(saved.single.intervalSeconds, 15);
  });

  testWidgets('a stored address changed to another host is refused; typed again as it was, it is kept', (tester) async {
    const older = TrackingConfig(
      serverUrl: 'https://older.example.net/v1/positions',
      deviceId: 'bpv-3f9c2a71d04e4b6c9a1f0e52c7b8d913',
    );
    final saved = await pump(tester, older, service: service);
    await type(tester, 'Buspilot address', 'https://other.example.net/v1/positions');
    await save(tester);
    expect(saved, isEmpty);
    expect(findText(refused), findsOneWidget);

    await type(tester, 'Buspilot address', ' ${older.serverUrl} ');
    await save(tester);
    expect(saved.single.serverUrl, older.serverUrl);
  });

  testWidgets('a build without a service takes any valid address, as before', (tester) async {
    final saved = await pump(tester, config);
    await type(tester, 'Buspilot address', 'https://elsewhere.example.net/v1/positions');
    await type(tester, 'Engine URL', 'https://elsewhere.example.net');
    await save(tester);
    expect(saved.single.serverUrl, 'https://elsewhere.example.net/v1/positions');
    expect(saved.single.engineUrl, 'https://elsewhere.example.net');
  });
}
