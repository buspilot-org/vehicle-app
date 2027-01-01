import 'package:buspilot_vehicle/src/config/config_store.dart';
import 'package:buspilot_vehicle/src/config/tracking_config.dart';
import 'package:buspilot_vehicle/src/tracking/shift_watch.dart';
import 'package:buspilot_vehicle/src/tracking/traccar_config.dart';
import 'package:buspilot_vehicle/src/tracking/tracking_controller.dart';
import 'package:buspilot_vehicle/src/tracking/tracking_permissions.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:traccar_client_sdk/traccar_client_sdk.dart' as sdk;

/// Tracking on an iPhone (trial, vehicle-app#297): only the SDK, no
/// background service of our own.
class _Sdk implements sdk.TraccarClientSdk {
  bool tracking = false;

  @override
  Future<void> init(sdk.Config config) async {}

  @override
  Future<void> setConfig(sdk.Config config) async {}

  @override
  Future<void> start() async => tracking = true;

  @override
  Future<void> stop() async => tracking = false;

  @override
  Future<bool> isTracking() async => tracking;

  @override
  Future<List<sdk.LogEntry>> getLogs() async => const [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Watch extends ShiftWatch {
  ShiftWatchResult? next;
  int ticks = 0, appWords = 0;

  @override
  Future<ShiftWatchResult?> tick() async {
    ticks++;
    return next;
  }

  @override
  void appWatches() => appWords++;
}

void main() {
  final messenger = TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  const config = TrackingConfig(serverUrl: 'https://engine.example.org/v1/positions', deviceId: 'bpv-0123456789abcdef0123456789abcdef');
  final service = <String>[];

  setUp(() {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    service.clear();
    messenger.setMockMethodCallHandler(const MethodChannel('flutter_foreground_task/methods'), (call) async {
      service.add(call.method);
      return null;
    });
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
  });
  tearDown(() => debugDefaultTargetPlatformOverride = null);

  testWidgets('tracks without the background service, and stops when the shift has ended', (tester) async {
    final traccar = _Sdk();
    final watch = _Watch();
    final store = ConfigStore();
    await store.save(config);
    final c = TrackingController(store: store, traccar: traccar, shiftWatch: watch);
    await c.init();
    await tester.pump(const Duration(minutes: 1));
    expect(watch.ticks, 0, reason: 'nothing to watch before the start');

    await c.start();
    expect((c.running, c.companionRunning, c.startError), (true, false, null));
    c.appWatchesShift();
    expect(watch.appWords, 1);

    // Everything runs: nothing to start again.
    await c.resumeIfEnabled();
    watch.next = ShiftWatchResult.open;
    await tester.pump(const Duration(seconds: 15));
    expect((watch.ticks, traccar.tracking), (1, true));

    watch.next = ShiftWatchResult.ended;
    await tester.pump(const Duration(seconds: 15));
    await tester.pump();
    expect((traccar.tracking, c.running, await store.isTrackingEnabled()), (false, false, false));

    final ticks = watch.ticks;
    await tester.pump(const Duration(minutes: 1));
    expect(watch.ticks, ticks, reason: 'no checks after the end');
    expect(service, isEmpty);
    c.dispose();
    debugDefaultTargetPlatformOverride = null;
  });

  test('GPS does not pause on an iPhone, but does on Android', () {
    expect(toTraccarConfig(config).location.stopDetection, isFalse);
    expect(toTraccarConfig(config).location.heartbeatIntervalSeconds, 0);
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    expect(toTraccarConfig(config).location.stopDetection, isTrue);
  });

  test('"while using the app" is enough on an iPhone, not on Android', () {
    PermissionState state({required bool alwaysNeeded}) => PermissionState(
      notifications: PermissionStatus.granted,
      location: PermissionStatus.granted,
      locationAlways: PermissionStatus.denied,
      activityRecognition: PermissionStatus.granted,
      locationServiceOn: true,
      batteryOptimizationOff: true,
      bluetooth: PermissionStatus.granted,
      alwaysNeeded: alwaysNeeded,
    );
    expect(state(alwaysNeeded: false).requiredGranted, isTrue);
    expect(state(alwaysNeeded: true).requiredGranted, isFalse);
  });
}
