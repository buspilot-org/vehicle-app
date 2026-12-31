import 'package:buspilot_vehicle/src/onboarding/onboarding.dart';
import 'package:buspilot_vehicle/src/tracking/permission_screen.dart';
import 'package:buspilot_vehicle/src/tracking/tracking_permissions.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';

import '../helpers/ja_text.dart';
import '../helpers/localized_app.dart';

/// Android's side of permission_handler, for all permissions: the status is
/// only ever "granted" or "denied"; "refused for good" (4) comes with the
/// answer to a request, and the rationale flag is true after one refusal.
/// A question takes the person 4 s; a final "no" without one takes 1.3 s.
class _Android {
  _Android({Map<Permission, int> refusals = const {}, this.allows = false}) : refusals = {for (final e in refusals.entries) e.key.value: e.value};

  final Map<int, int> refusals;
  final granted = <int>{};

  /// What the person answers.
  bool allows;
  int questions = 0;
  Duration thinking = const Duration(seconds: 4);
  DateTime now = DateTime(2027);

  /// Notifications switched off before Android 13: "no" at once, no question.
  bool old = false;

  /// Precise location refused for good while the approximate one is allowed:
  /// a question, no rationale before it, and "refused for good" after it.
  bool approximate = false;
  int settings = 0;

  Future<Object?> answer(MethodCall c) async {
    switch (c.method) {
      case 'checkPermissionStatus':
        return granted.contains(c.arguments) ? 1 : 0;
      case 'checkServiceStatus':
        return 1;
      case 'shouldShowRequestPermissionRationale':
        return refusals[c.arguments] == 1;
      case 'openAppSettings':
        settings++;
        return true;
      case 'requestPermissions':
        return {for (final p in (c.arguments as List).cast<int>()) p: _ask(p)};
    }
    throw UnimplementedError(c.method);
  }

  int _ask(int p) {
    if (old) return 0;
    if (!approximate && (refusals[p] ?? 0) >= 2) {
      now = now.add(const Duration(milliseconds: 1300));
      return 4;
    }
    questions++;
    now = now.add(thinking);
    if (approximate) return 4;
    if (allows) {
      granted.add(p);
      return 1;
    }
    refusals[p] = (refusals[p] ?? 0) + 1;
    return refusals[p] == 2 ? 4 : 0;
  }
}

/// vehicle-app#278
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const permissions = TrackingPermissions();

  void phone(_Android android) {
    const channel = MethodChannel('flutter.baseflow.com/permissions/methods');
    final m = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger..setMockMethodCallHandler(channel, android.answer);
    TrackingPermissions.forgetRefusals();
    TrackingPermissions.clock = () => android.now;
    addTearDown(() {
      TrackingPermissions.clock = DateTime.now;
      m.setMockMethodCallHandler(channel, null);
    });
  }

  for (final (name, p, request, status) in <(String, Permission, Future<void> Function(), PermissionStatus Function(PermissionState))>[
    ('notifications', Permission.notification, permissions.requestNotifications, (s) => s.notifications),
    ('location', Permission.location, permissions.requestLocation, (s) => s.location),
    ('physical activity', Permission.activityRecognition, permissions.requestActivityRecognition, (s) => s.activityRecognition),
    ('location all the time', Permission.locationAlways, permissions.requestLocationAlways, (s) => s.locationAlways),
    ('nearby devices', Permission.bluetoothScan, permissions.requestBluetooth, (s) => s.bluetooth),
  ]) {
    test('$name: two questions, then the settings', () async {
      final android = _Android();
      phone(android);
      await request();
      expect(status(await permissions.check()), PermissionStatus.denied);
      await request();
      expect(status(await permissions.check()), PermissionStatus.permanentlyDenied);
      expect((android.questions, android.settings), (2, 0), reason: 'no settings on top of a refusal');
      await request();
      expect((android.questions, android.settings), (2, 1));

      android.granted.add(p.value);
      expect(status(await permissions.check()), PermissionStatus.granted, reason: 'allowed in the settings');
    });

    test('$name: refused for good before the app was opened: the first tap opens the settings', () async {
      final android = _Android(refusals: {p: 2});
      phone(android);
      expect(status(await permissions.check()), PermissionStatus.denied, reason: 'nothing tells before the tap');
      await request();
      expect((android.questions, android.settings), (0, 1));
      expect(status(await permissions.check()), PermissionStatus.permanentlyDenied);
    });
  }

  test('allowed when asked: no settings', () async {
    final android = _Android(allows: true);
    phone(android);
    await permissions.requestLocation();
    expect((await permissions.check()).locationWhileInUse, isTrue);
    expect((android.questions, android.settings), (1, 0));
  });

  test('refused for good just now by keeping the approximate location: no settings on top', () async {
    final android = _Android()..approximate = true;
    phone(android);
    await permissions.requestLocation();
    expect((android.questions, android.settings), (1, 0));
    expect((await permissions.check()).locationDeniedForever, isTrue, reason: 'the button offers the settings');
  });

  test('the second refusal comes quickly: still no settings on top', () async {
    final android = _Android()..thinking = const Duration(seconds: 1);
    phone(android);
    await permissions.requestLocation();
    await permissions.requestLocation();
    expect((android.questions, android.settings), (2, 0));
  });

  test('before Android 13, notifications switched off: the settings at once', () async {
    final android = _Android()..old = true;
    phone(android);
    await permissions.requestNotifications();
    expect((android.questions, android.settings), (0, 1));
    expect((await permissions.check()).notifications, PermissionStatus.permanentlyDenied);
  });

  testWidgets('before a shift: "Allow" becomes "Open settings" and opens them', (tester) async {
    tester.view.physicalSize = const Size(1080, 6000);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    final android = _Android();
    phone(android);
    await tester.pumpWidget(localizedApp(const PermissionScreen(), branded: true));
    await tester.pumpAndSettle();
    expect(findText('Open settings'), findsNothing);
    for (var i = 0; i < 2; i++) {
      await tester.tap(findText('Allow').first);
      await tester.pumpAndSettle();
    }
    expect(findText('Open settings'), findsOneWidget);
    await tester.tap(findText('Open settings'));
    await tester.pumpAndSettle();
    expect((android.questions, android.settings), (2, 1));
  });

  testWidgets('in the introduction too', (tester) async {
    final android = _Android(refusals: {Permission.activityRecognition: 1});
    android.granted.addAll([Permission.location.value, Permission.locationAlways.value, Permission.notification.value, Permission.ignoreBatteryOptimizations.value]);
    phone(android);
    await tester.pumpWidget(localizedApp(AfterSignInIntro(name: null, showPrivacy: false, onDone: () {}), branded: true));
    await tester.pumpAndSettle();
    final action = find.byKey(const Key('intro-action'));
    expect(find.descendant(of: action, matching: findText('Allow')), findsOneWidget);
    await tester.tap(action);
    await tester.pumpAndSettle();
    expect(find.descendant(of: action, matching: findText('Open settings')), findsOneWidget);
    await tester.tap(action);
    await tester.pumpAndSettle();
    expect((android.questions, android.settings), (1, 1));
  });
}
