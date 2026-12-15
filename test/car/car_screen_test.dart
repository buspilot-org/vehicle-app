import 'package:buspilot_vehicle/src/car/car_screen.dart';
import 'package:buspilot_vehicle/src/setup/qr_scan_screen.dart';
import 'package:buspilot_vehicle/src/setup/setup_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/localized_app.dart';

// A car screen (vehicle-app#150): no Android services, no camera.
void main() {
  setUp(() => carScreenOverride = true);
  tearDown(() => carScreenOverride = false);

  test('the car screen follows the override in tests', () {
    expect(carScreen, isTrue);
    carScreenOverride = false;
    expect(carScreen, isFalse);
  });

  test('no permissions to ask for: the shift flows never open the permission screen', () async {
    final state = await const CarScreenPermissions().check();
    expect(state.requiredGranted, isTrue);
    expect(state.allGranted, isTrue);
  });

  test('positions: the shift starts, and the screen does not claim to send', () async {
    final tracking = CarScreenTracking();
    expect(await tracking.start(serverUrl: 'https://example.org/v1/positions', deviceId: 'abcdefghijklmnop'), isTrue);
    expect(tracking.running, isFalse);
    expect(tracking.error, isNull);
  });

  testWidgets('no camera: the code is pasted or typed, then used', (tester) async {
    String? got;
    await tester.pumpWidget(
      localizedApp(
        Builder(
          builder: (context) => TextButton(
            onPressed: () async => got = await Navigator.of(context).push<String>(
              MaterialPageRoute(builder: (_) => const QrScanScreen(title: 'Code', hint: 'Hold the code in the frame')),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('code-paste')), findsOneWidget);
    // Nothing to use yet.
    expect(tester.widget<FilledButton>(find.byKey(const Key('code-paste-use'))).onPressed, isNull);
    await tester.enterText(find.byKey(const Key('code-paste')), '  {"t":"buspilot-setup"}  ');
    await tester.pump();
    await tester.tap(find.byKey(const Key('code-paste-use')));
    await tester.pumpAndSettle();
    expect(got, '{"t":"buspilot-setup"}');
  });

  testWidgets('setup without a phone that stays in one bus', (tester) async {
    await tester.pumpWidget(localizedApp(SetupScreen(allowHttp: false, onSetUp: (_) async {}, scan: (_) async => null), branded: true));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('setup-dedicated')), findsNothing);
  });
}
