import 'package:buspilot_vehicle/src/config/settings_screen.dart';
import 'package:buspilot_vehicle/src/config/tracking_config.dart';
import 'package:buspilot_vehicle/src/device/device_status_screen.dart';
import 'package:buspilot_vehicle/src/device/one_bus_screen.dart';
import 'package:buspilot_vehicle/src/device/sending_info.dart';
import 'package:buspilot_vehicle/src/tracking/tracking_permissions.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';

import '../helpers/localized_app.dart';

class _Permissions extends TrackingPermissions {
  _Permissions({this.batteryOff = true});

  bool batteryOff;
  int exemptionRequests = 0;

  @override
  Future<PermissionState> check() async => PermissionState(
    notifications: PermissionStatus.granted,
    location: PermissionStatus.granted,
    locationAlways: PermissionStatus.granted,
    activityRecognition: PermissionStatus.granted,
    locationServiceOn: true,
    batteryOptimizationOff: batteryOff,
    bluetooth: PermissionStatus.granted,
  );

  @override
  Future<void> requestBatteryExemption() async {
    exemptionRequests++;
    batteryOff = true;
  }
}

class _Sending extends ChangeNotifier implements SendingSource {
  _Sending(this.info);

  @override
  SendingInfo info;

  @override
  Future<void> refresh() async {}
}

void main() {
  const channel = MethodChannel('org.buspilot.vehicle/device');
  // getBattery is served by the buspilot_battery plugin.
  const batteryChannel = MethodChannel('org.buspilot.vehicle/battery');

  void mock(Future<Object?> Function(MethodCall call)? handler) {
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, handler);
    messenger.setMockMethodCallHandler(batteryChannel, handler);
  }

  Map<String, Object?> battery({double temperatureC = 30}) => {
    'available': true,
    'level': 72,
    'status': 'charging',
    'plugged': 'usb',
    'health': 'good',
    'temperatureC': temperatureC,
  };

  tearDown(() => mock(null));

  final now = DateTime(2026, 11, 30, 7, 42, 30);

  Future<void> pumpStatus(WidgetTester tester, {required TrackingPermissions permissions, SendingSource? sending}) async {
    await tester.pumpWidget(
      localizedApp(DeviceStatusScreen(permissions: permissions, sending: sending, clock: () => now), branded: true),
    );
    await tester.pump();
    await tester.pump();
  }

  testWidgets('tiles show values in plain words; the phone code is at the bottom', (tester) async {
    mock(
      (call) async => switch (call.method) {
        'getBattery' => battery(),
        'getDeviceState' => {'online': true, 'appVersion': '1.2.3', 'ignoringBatteryOptimizations': true},
        _ => null,
      },
    );
    final sending = _Sending(
      SendingInfo(sharing: true, lastSent: now.subtract(const Duration(seconds: 12)), waiting: 3, phoneCode: 'bpv-0123456789abcdef'),
    );
    await pumpStatus(tester, permissions: _Permissions(), sending: sending);

    expect(find.text('Device status'), findsOneWidget);
    expect(find.text('Allowed'), findsOneWidget);
    expect(find.text('Online'), findsOneWidget);
    expect(find.text('72 %'), findsOneWidget);
    expect(find.text('Charging'), findsOneWidget);
    expect(find.text('Keeps running'), findsOneWidget);
    expect(find.text('12 s ago'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
    expect(find.text('App version 1.2.3'), findsOneWidget);
    // Only the end: the whole ID is what lets the phone send positions.
    expect(find.text('…89abcdef'), findsOneWidget);
    expect(find.textContaining('bpv-'), findsNothing);
    // Kiosk mode is no longer here.
    expect(find.textContaining('kiosk'), findsNothing);
    expect(find.textContaining('shows only Buspilot Crew'), findsNothing);

    sending.info = SendingInfo(sharing: true, lastSent: now.subtract(const Duration(minutes: 3)), lastFailed: true);
    sending.notifyListeners();
    await tester.pump();
    expect(find.text('3 min ago'), findsOneWidget);
    expect(find.text("Last try didn't get through"), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a tile with a problem says why and opens the fix', (tester) async {
    mock(
      (call) async => switch (call.method) {
        'getBattery' => battery(),
        'getDeviceState' => {'online': false, 'ignoringBatteryOptimizations': false},
        _ => null,
      },
    );
    final permissions = _Permissions(batteryOff: false);
    await pumpStatus(tester, permissions: permissions);

    expect(find.text('Offline'), findsOneWidget);
    expect(find.text('May stop'), findsOneWidget);
    expect(find.text('How to fix'), findsNWidgets(2));

    await tester.tap(find.text('May stop'));
    await tester.pumpAndSettle();
    expect(find.textContaining('To save battery'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Allow'));
    await tester.pumpAndSettle();
    expect(permissions.exemptionRequests, 1);
    expect(find.text('Keeps running'), findsOneWidget);

    await tester.tap(find.text('Offline'));
    await tester.pumpAndSettle();
    expect(find.textContaining('mobile data or Wi-Fi'), findsOneWidget);
    await tester.tap(find.widgetWithText(OutlinedButton, 'Close'));
    await tester.pumpAndSettle();

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('battery warnings are shown calmly at the top', (tester) async {
    mock(
      (call) async => switch (call.method) {
        'getBattery' => battery(temperatureC: 48.5),
        'getDeviceState' => <String, Object?>{},
        _ => null,
      },
    );
    await pumpStatus(tester, permissions: _Permissions());
    expect(find.textContaining('Battery is 48.5 °C'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a phone that shows only this app gets a way back to the setting', (tester) async {
    mock(
      (call) async => switch (call.method) {
        'getBattery' => battery(),
        'getDeviceState' => {'deviceOwner': true, 'lockTaskState': 'locked', 'kioskEnabled': true},
        _ => null,
      },
    );
    await pumpStatus(tester, permissions: _Permissions());
    expect(find.text('This phone shows only Buspilot Crew.'), findsOneWidget);
    await tester.tap(find.text('Change'));
    await tester.pumpAndSettle();
    expect(find.byType(OneBusScreen), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  group('This phone for one bus', () {
    testWidgets('starting explains first and asks', (tester) async {
      final calls = <String>[];
      mock((call) async {
        calls.add(call.method);
        return switch (call.method) {
          'getDeviceState' => {'deviceOwner': true, 'lockTaskState': calls.contains('enterKiosk') ? 'locked' : 'none'},
          _ => null,
        };
      });
      await tester.pumpWidget(localizedApp(const OneBusScreen(), branded: true));
      await tester.pumpAndSettle();
      expect(find.textContaining('starts by itself'), findsOneWidget);

      await tester.tap(find.byKey(const Key('one-bus-start')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(calls, isNot(contains('enterKiosk')));

      await tester.tap(find.byKey(const Key('one-bus-start')));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Start').last);
      await tester.pumpAndSettle();
      expect(calls, contains('enterKiosk'));
      expect(find.byKey(const Key('one-bus-end')), findsOneWidget);
    });

    testWidgets('ending needs a press and hold and a confirmation', (tester) async {
      final calls = <String>[];
      mock((call) async {
        calls.add(call.method);
        return switch (call.method) {
          'getDeviceState' => {'deviceOwner': false, 'lockTaskState': 'pinned'},
          _ => null,
        };
      });
      await tester.pumpWidget(localizedApp(const OneBusScreen(), branded: true));
      await tester.pumpAndSettle();
      // Not a device owner: it only pins the app and says so.
      expect(find.textContaining('only pinned'), findsOneWidget);

      final end = find.byKey(const Key('one-bus-end'));
      await tester.tap(end);
      await tester.pump();
      expect(find.text('Press and hold to end.'), findsOneWidget);
      expect(calls, isNot(contains('exitKiosk')));

      await tester.longPress(end);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(calls, isNot(contains('exitKiosk')));

      await tester.longPress(end);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'End'));
      await tester.pumpAndSettle();
      expect(calls, contains('exitKiosk'));
    });

    testWidgets('only the settings of a bus phone offer it', (tester) async {
      const config = TrackingConfig(serverUrl: '', deviceId: '');
      await tester.pumpWidget(localizedApp(SettingsScreen(initial: config, onSave: (_) async {}, allowHttp: false), branded: true));
      expect(find.byKey(const Key('settings-one-bus')), findsNothing);

      var opened = false;
      await tester.pumpWidget(
        localizedApp(SettingsScreen(initial: config, onSave: (_) async {}, allowHttp: false, onOneBus: () => opened = true), branded: true),
      );
      await tester.tap(find.byKey(const Key('settings-one-bus')));
      expect(opened, isTrue);
    });
  });

  test('lastUpload: newest upload that got through, and whether the newest failed', () {
    final t0 = DateTime(2026, 11, 30, 7);
    final t1 = t0.add(const Duration(seconds: 10));
    final t2 = t0.add(const Duration(seconds: 20));
    expect(lastUpload([]), (null, false));
    expect(lastUpload([(t0, 'Upload response 200'), (t1, 'Location update'), (t2, 'Something else')]), (t0, false));
    expect(lastUpload([(t0, 'Upload response 200'), (t1, 'Upload error: timeout')]), (t0, true));
    expect(lastUpload([(t0, 'Upload response 200'), (t1, 'Upload response 500')]), (t0, true));
    expect(lastUpload([(t0, 'Upload error: x'), (t1, 'Upload response 204')]), (t1, false));
  });
}
