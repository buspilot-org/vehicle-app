import 'package:buspilot_vehicle/src/tracking/tracking_permissions.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Android's side of permission_handler: the status is "denied" whenever it is
/// not allowed; the rationale flag is true only after exactly one refusal.
class _Android {
  _Android({this.granted = false, this.refusals = 0});

  bool granted;
  int refusals;
  final calls = <String>[];

  Future<Object?> answer(MethodCall c) async {
    calls.add(c.method);
    return switch (c.method) {
      'checkPermissionStatus' => granted ? 1 : 0,
      'shouldShowRequestPermissionRationale' => refusals == 1,
      'requestPermissions' => {for (final p in c.arguments as List) p: granted ? 1 : 0},
      _ => throw UnimplementedError(c.method),
    };
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('flutter.baseflow.com/permissions/methods');

  // vehicle-app#277
  for (final (name, android, asks) in [
    ('never asked: asks', _Android(), true),
    ('allowed: does not ask', _Android(granted: true), false),
    ('refused once: leaves the last question for the shift', _Android(refusals: 1), false),
    ('refused twice: Android shows nothing, and no settings open', _Android(refusals: 2), true),
  ]) {
    test(name, () async {
      final m = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger..setMockMethodCallHandler(channel, android.answer);
      addTearDown(() => m.setMockMethodCallHandler(channel, null));
      await const TrackingPermissions().offerNotifications();
      expect(android.calls.contains('requestPermissions'), asks);
      expect(android.calls, isNot(contains('openAppSettings')));
    });
  }
}
