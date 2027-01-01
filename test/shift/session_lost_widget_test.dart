import 'package:buspilot_vehicle/src/setup/setup_payload.dart';
import 'package:buspilot_vehicle/src/setup/setup_store.dart';
import 'package:buspilot_vehicle/src/shift/shift_controller.dart';
import 'package:buspilot_vehicle/src/shift/shift_home.dart';
import 'package:buspilot_vehicle/src/check/system_check.dart' show EngineCheckException;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../helpers/ja_text.dart';
import '../helpers/localized_app.dart';
import '../helpers/road_fakes.dart';
import '../helpers/shift_fakes.dart';

/// What the driver sees when the session is lost during a shift
/// (vehicle-app#186).
void main() {
  late FakeShiftApi api;
  late FakeTracking tracking;
  late ShiftController c;

  setUp(() {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    api = FakeShiftApi()..vehicleList = [bus1];
    tracking = FakeTracking();
  });

  Future<void> lost(WidgetTester tester, {String? busScreen, FakeRoadApi? road}) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    c = ShiftController(
      api: api,
      store: SetupStore(),
      setup: testSetup,
      tracking: tracking,
      busScreenDeviceId: busScreen,
      clock: () => DateTime(2026, 11, 30, 7),
    );
    addTearDown(c.dispose);
    await tester.pumpWidget(
      localizedApp(
        ShiftHome(
          controller: c,
          roadApi: road,
          permissions: const GrantedPermissions(),
          onSettings: () {},
          onSetUpAgain: () {},
          onPhoneKind: (PhoneKind _) async {},
          onDeviceStatus: () {},
        ),
        branded: true,
      ),
    );
    await tester.pumpAndSettle();
    await c.requestStart(bus1);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('sign-in-later')), findsNothing);
    api.user = null;
    await c.checkShift();
    await tester.pumpAndSettle();
  }

  testWidgets('a calm notice; the sign-in opens on a tap and leads back', (tester) async {
    await lost(tester);
    expect(find.textContaining('Please sign in after your drive.', findRichText: true), findsOneWidget);
    expect(findText('This device shares the bus location.'), findsOneWidget);

    await tester.tap(findText('Sign in'));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
    // The shift is still open: nothing that would end or change it.
    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.battery_std), findsOneWidget);
    for (final gone in [Icons.settings, Icons.people, Icons.restart_alt]) {
      expect(find.byIcon(gone), findsNothing);
    }
    await tester.tapAt(const Offset(5, 700));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('back-to-drive')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('sign-in-later')), findsOneWidget);
    expect(tracking.running, isTrue);
  });

  testWidgets('during a trip: asks first whether the bus is stopped', (tester) async {
    final road = FakeRoadApi(tripNow: demoTrip());
    await lost(tester, road: road);
    road.fail = const EngineCheckException(401);
    await tester.pump(const Duration(seconds: 16));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.badge_outlined).first);
    await tester.pumpAndSettle();
    await tester.ensureVisible(findText('Sign in'));
    await tester.tap(findText('Sign in'));
    await tester.pumpAndSettle();
    expect(findText('Is the bus stopped?'), findsOneWidget);
    await tester.tap(findText('Back to the drive'));
    await tester.pumpAndSettle();
    expect(c.phase, ShiftPhase.inShift);
    await tester.tap(findText('Sign in'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('sign-in-stopped')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('back-to-drive')), findsOneWidget);
    expect(tracking.running, isTrue);
  });

  testWidgets('ended: the sign-in says that the end waits on the phone', (tester) async {
    await lost(tester);
    await c.endShift();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('end-waits')), findsOneWidget);
    expect(find.byKey(const Key('back-to-drive')), findsNothing);
    expect(find.byType(TextField), findsOneWidget);
  });

  testWidgets('a bus screen: the office, no sign-in', (tester) async {
    await lost(tester, busScreen: 'bpv-bus-screen-0123456789');
    expect(find.textContaining('Please tell the office after your drive.', findRichText: true), findsOneWidget);
    expect(findText('Sign in'), findsNothing);
  });
}
