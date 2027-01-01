import 'package:buspilot_vehicle/src/device/ios_window.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// The window buttons of iPadOS (vehicle-app#303).
void main() {
  const window = MethodChannel('org.buspilot.vehicle/window');
  late double inset;
  late int asked;
  late double shown;

  Future<double> top(WidgetTester tester) async {
    tester.view
      ..devicePixelRatio = 1
      ..padding = const FakeViewPadding(top: 24);
    addTearDown(tester.view.reset);
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(window, (
      call,
    ) async {
      asked++;
      return inset;
    });
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        window,
        null,
      ),
    );
    await tester.pumpWidget(
      BelowWindowButtons(
        child: Builder(
          builder: (context) {
            shown = MediaQuery.paddingOf(context).top;
            return const SizedBox();
          },
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    return shown;
  }

  setUp(() {
    asked = 0;
    IosWindow.topInset.value = 0;
  });

  for (final (name, buttons, want) in [
    ('a window: below its buttons', 64.0, 64.0),
    ('the whole screen: as before', 24.0, 24.0),
    ('an older iPadOS: as before', 0.0, 24.0),
  ]) {
    testWidgets(name, (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      inset = buttons;
      expect(await top(tester), want);
      debugDefaultTargetPlatformOverride = null;
    });
  }

  testWidgets(
    'back to the whole screen: iOS says so at the end, and the gap closes',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      inset = 64;
      expect(await top(tester), 64);
      await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
        window.name,
        window.codec.encodeMethodCall(const MethodCall('topInset', 24.0)),
        (_) {},
      );
      await tester.pump();
      expect(shown, 24);
      debugDefaultTargetPlatformOverride = null;
    },
  );

  testWidgets('Android is not asked', (tester) async {
    inset = 64;
    expect((await top(tester), asked), (24, 0));
  });
}
