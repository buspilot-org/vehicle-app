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
}
