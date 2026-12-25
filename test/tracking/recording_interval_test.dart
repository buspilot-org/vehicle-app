import 'package:buspilot_vehicle/src/config/config_store.dart';
import 'package:buspilot_vehicle/src/config/tracking_config.dart';
import 'package:buspilot_vehicle/src/shift/shift_tracking.dart';
import 'package:buspilot_vehicle/src/tracking/companion_task_handler.dart';
import 'package:buspilot_vehicle/src/tracking/traccar_config.dart';
import 'package:buspilot_vehicle/src/tracking/tracking_controller.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:traccar_client_sdk/traccar_client_sdk.dart' as sdk;

/// What the Traccar SDK gets during a drive that records a route's line
/// (vehicle-app#228).
class _Sdk implements sdk.TraccarClientSdk {
  final List<sdk.Config> configs = [];
  bool tracking = false;
  bool failNext = false;

  int get interval => configs.last.location.intervalSeconds;

  @override
  Future<void> init(sdk.Config config) async {
    if (configs.isEmpty) configs.add(config);
  }

  @override
  Future<void> setConfig(sdk.Config config) async {
    if (failNext) {
      failNext = false;
      throw PlatformException(code: 'x');
    }
    configs.add(config);
  }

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

void main() {
  final messenger = TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  const url = 'https://engine.example.org/v1/positions';
  const id = 'bpv-0123456789abcdef0123456789abcdef';
  late _Sdk traccar;
  late ConfigStore store;

  setUp(() {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    traccar = _Sdk();
    store = ConfigStore();
    var service = false;
    messenger.setMockMethodCallHandler(const MethodChannel('flutter_foreground_task/methods'), (call) async {
      if (call.method == 'startService') service = true;
      if (call.method == 'stopService') service = false;
      return call.method == 'isRunningService' ? service : null;
    });
  });

  Future<TrackingShiftTracking> open() async {
    final t = TrackingShiftTracking(TrackingController(store: store, traccar: traccar));
    await t.init();
    return t;
  }

  test('every 2 s and without a pause while standing; the settings stay', () {
    const c = TrackingConfig(serverUrl: url, deviceId: id, accuracy: TrackingAccuracy.low, distanceFilterMeters: 30);
    final l = toTraccarConfig(c, recording: true).location;
    expect(l.intervalSeconds, inInclusiveRange(2, 3));
    expect(l.distanceMeters, 0);
    expect(l.accuracy, sdk.Accuracy.high);
    expect(l.stopDetection, isFalse);
    expect(l.heartbeatIntervalSeconds, 0);
    expect(toTraccarConfig(c, recording: true).buffer, isTrue);
    expect(toTraccarConfig(c).location.distanceMeters, 30);
  });

  test('more often during the recording, then as before', () async {
    final t = await open();
    await t.start(serverUrl: url, deviceId: id);
    expect(traccar.interval, 10);
    await t.setRecording('t1');
    expect(traccar.interval, 2);
    expect(traccar.tracking, isTrue);
    expect((await store.load()).intervalSeconds, 10);
    final n = traccar.configs.length;
    await t.setRecording('t1');
    expect(traccar.configs, hasLength(n), reason: 'the tracker is not restarted for nothing');
    await t.setRecording(null);
    expect(traccar.interval, 10);
    expect(traccar.configs.last.location.stopDetection, isTrue);
    expect(await store.recording(), isNull);
  });

  test('a restart of the app on the way: more often at once', () async {
    final t = await open();
    await t.start(serverUrl: url, deviceId: id);
    await t.setRecording('t1');
    // Another process: the SDK has no tracker, or the one it restarted.
    traccar = _Sdk();
    final again = await open();
    expect(again.recording, 't1');
    await again.resume(serverUrl: url, deviceId: id);
    expect(traccar.tracking, isTrue);
    expect(traccar.configs.map((c) => c.location.intervalSeconds), everyElement(2));
  });

  test('the shift ends: the next one has the usual pace', () async {
    final t = await open();
    await t.start(serverUrl: url, deviceId: id);
    await t.setRecording('t1');
    await t.stop();
    expect(t.recording, isNull);
    expect(await store.recording(), isNull);
    await t.start(serverUrl: url, deviceId: id);
    expect(traccar.interval, 10);
  });

  test('another address for the positions on the way keeps the pace', () async {
    final t = await open();
    await t.start(serverUrl: url, deviceId: id);
    await t.setRecording('t1');
    await t.sendTo(serverUrl: 'https://other.example.org/v1/positions', deviceId: id);
    expect(traccar.interval, 2);
  });

  test('the SDK refuses: tried again with the next call', () async {
    final t = await open();
    await t.start(serverUrl: url, deviceId: id);
    traccar.failNext = true;
    await t.setRecording('t1');
    expect(t.recording, isNull);
    await t.setRecording('t1');
    expect(traccar.interval, 2);
  });

  test('forgotten by an app that was closed hours ago', () async {
    final t = await open();
    await t.start(serverUrl: url, deviceId: id);
    await t.setRecording('t1');
    expect(traccar.interval, 2);
    await store.setRecording(KeptRecording('t1', DateTime.now().subtract(KeptRecording.keptFor)));
    final again = await open();
    expect(again.recording, isNull);
    expect(await store.recording(), isNull);
    // The SDK ran on with the faster pace.
    expect(traccar.interval, 10);
  });

  test('the background service gave up meanwhile: again from the start', () async {
    final controller = TrackingController(store: store, traccar: traccar);
    await controller.init();
    await controller.saveConfig(controller.config!.copyWith(serverUrl: url, deviceId: id));
    await controller.setRecording('t1', now: DateTime(2026, 12, 25, 9));
    await store.setRecording(null);
    final n = traccar.configs.length;
    await controller.setRecording('t1', now: DateTime(2026, 12, 25, 9, 6));
    expect(traccar.configs.length, n + 1);
    expect(await store.recording(), isNotNull);
  });

  test('closed on the way: the background service goes back after some hours, not before', () async {
    final sent = <Object?>[];
    messenger.setMockMethodCallHandler(const MethodChannel('traccar_client_sdk'), (call) async {
      if (call.method == 'setConfig') sent.add(((call.arguments as Map)['location'] as Map)['intervalSeconds']);
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(const MethodChannel('traccar_client_sdk'), null));
    await store.save(const TrackingConfig(serverUrl: url, deviceId: id));
    final start = DateTime.now();
    await store.setRecording(KeptRecording('t1', start.subtract(const Duration(hours: 1))));
    final service = CompanionTaskHandler();
    service.onRepeatEvent(start);
    await pumpEventQueue();
    expect(sent, isEmpty);
    expect(await store.recording(), isNotNull);
    await store.setRecording(KeptRecording('t1', start.subtract(KeptRecording.keptFor)));
    service.onRepeatEvent(start.add(KeptRecording.seenEvery));
    await pumpEventQueue();
    expect(sent, [10]);
    expect(await store.recording(), isNull);
  });
}
