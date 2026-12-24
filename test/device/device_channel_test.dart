import 'package:buspilot_vehicle/src/device/device_channel.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('org.buspilot.vehicle/device');
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('waitingPositions: the number, or null where it is not known', () async {
    final device = DeviceChannel();
    expect(await device.waitingPositions(), isNull, reason: 'no platform side');
    Object? answer = 124;
    PlatformException? error;
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'waitingPositions');
      if (error != null) throw error;
      return answer;
    });
    expect(await device.waitingPositions(), 124);
    answer = null;
    expect(await device.waitingPositions(), isNull);
    error = PlatformException(code: 'x');
    expect(await device.waitingPositions(), isNull);
  });

  test('waitingFixes: the positions after a time, or null where not known', () async {
    final device = DeviceChannel();
    final after = DateTime.utc(2026, 11, 30, 7, 40);
    expect(await device.waitingFixes(after), isNull, reason: 'no platform side');
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'waitingFixes');
      expect((call.arguments as Map)['after'], after.millisecondsSinceEpoch);
      return [
        {'lat': 34.69, 'lon': 135.19, 'time': after.millisecondsSinceEpoch + 10000, 'accuracy': 8.0, 'bearing': null},
        {'lat': null, 'lon': 135.19, 'time': 1},
      ];
    });
    final fixes = (await device.waitingFixes(after))!;
    expect(fixes, hasLength(1), reason: 'one that cannot be read is left out');
    expect(fixes.single.point.lat, 34.69);
    expect(fixes.single.accuracy, 8);
    expect(fixes.single.bearing, isNull);
    expect(fixes.single.time.isAtSameMomentAs(after.add(const Duration(seconds: 10))), isTrue);
  });
}
