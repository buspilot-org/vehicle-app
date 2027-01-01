import 'package:buspilot_vehicle/src/config/config_store.dart';
import 'package:buspilot_vehicle/src/config/tracking_config.dart';
import 'package:buspilot_vehicle/src/device/iphone.dart';
import 'package:buspilot_vehicle/src/onboarding/onboarding.dart';
import 'package:buspilot_vehicle/src/setup/setup_store.dart';
import 'package:buspilot_vehicle/src/shift/shift_controller.dart';
import 'package:buspilot_vehicle/src/shift/shift_tracking.dart';
import 'package:buspilot_vehicle/src/tracking/shift_watch.dart';
import 'package:buspilot_vehicle/src/tracking/traccar_config.dart';
import 'package:buspilot_vehicle/src/tracking/tracking_controller.dart';
import 'package:buspilot_vehicle/src/tracking/tracking_permissions.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:traccar_client_sdk/traccar_client_sdk.dart' as sdk;

import '../helpers/localized_app.dart';
import '../helpers/shift_fakes.dart';

/// Tracking on an iPhone (trial, vehicle-app#297): only the SDK, no
/// background service of our own.
class _Sdk implements sdk.TraccarClientSdk {
  bool tracking = false;
  int configs = 0;

  @override
  Future<void> init(sdk.Config config) async {}

  @override
  Future<void> setConfig(sdk.Config config) async => configs++;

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

const _precise = IphoneLocation(allowed: true, precise: true);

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

/// iOS says "refused" for every app while the main switch is off.
class _SwitchOff extends TrackingPermissions {
  final opened = <String>[];

  @override
  Future<PermissionState> check() async => const PermissionState(
    notifications: PermissionStatus.granted,
    location: PermissionStatus.permanentlyDenied,
    locationAlways: PermissionStatus.permanentlyDenied,
    activityRecognition: PermissionStatus.granted,
    locationServiceOn: false,
    batteryOptimizationOff: true,
    bluetooth: PermissionStatus.granted,
    alwaysNeeded: false,
  );

  @override
  Future<void> requestLocation() async => opened.add('app');

  @override
  Future<void> openLocationSettings() async => opened.add('location');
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
    final c = TrackingController(store: store, traccar: traccar, shiftWatch: watch, iphoneLocation: () async => _precise);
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

  testWidgets('only rough positions for a minute: said, tracking goes on; one good one ends it', (tester) async {
    final traccar = _Sdk();
    final store = ConfigStore();
    await store.save(config);
    IphoneLocation fix(double accuracy, double age) => IphoneLocation(allowed: true, precise: true, accuracy: accuracy, age: age);
    var location = fix(1400, 5);
    final c = TrackingController(store: store, traccar: traccar, shiftWatch: _Watch()..next = ShiftWatchResult.open, iphoneLocation: () async => location);
    await c.init();
    await c.start();
    Future<void> looks(int n) async {
      for (var i = 0; i < n; i++) {
        await tester.pump(const Duration(seconds: 15));
        await tester.pump();
      }
    }

    await looks(3);
    expect(c.roughLocation, isFalse, reason: 'a tunnel');
    var told = 0;
    c.addListener(() => told++);
    await looks(1);
    expect((c.roughLocation, c.running, traccar.tracking, told), (true, true, true, 1));
    await looks(2);
    expect(told, 1);

    location = fix(12, 3);
    await looks(1);
    expect((c.roughLocation, told), (false, 2));

    // One bad position, then none for a while: counted once.
    location = fix(1400, 5);
    await looks(1);
    location = fix(1400, 60);
    await looks(6);
    expect(c.roughLocation, isFalse, reason: 'an old position says nothing about now');
    location = fix(1400, 5);
    await looks(3);
    expect(c.roughLocation, isTrue);
    location = fix(1400, 600);
    await looks(6);
    expect(c.roughLocation, isTrue, reason: 'no new position is no better');
    expect(_precise.rough, isNull);

    // Location taken away: counts from the start after that.
    location = const IphoneLocation(allowed: false, precise: true, accuracy: 1400, age: 5);
    await looks(1);
    await tester.pump(const Duration(seconds: 4));
    await looks(5);
    expect((c.running, c.roughLocation), (false, false));
    location = fix(1400, 600);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await looks(3);
    expect((c.running, c.roughLocation), (true, false), reason: 'nothing counted from before');
    c.dispose();
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('location taken away during a shift: seen, still stopped at its end, and back when allowed again', (tester) async {
    final traccar = _Sdk();
    final watch = _Watch()..next = ShiftWatchResult.open;
    final store = ConfigStore();
    await store.save(config);
    var location = _precise;
    final c = TrackingController(store: store, traccar: traccar, shiftWatch: watch, iphoneLocation: () async => location);
    Future<void> tick() async {
      await tester.pump(const Duration(seconds: 15));
      await tester.pump(const Duration(seconds: 3));
      await tester.pump();
    }

    await c.init();
    await c.start();
    location = const IphoneLocation(allowed: true, precise: false);
    await tick();
    expect((c.running, c.active, traccar.tracking), (false, true, false), reason: 'nothing approximate is sent');

    location = _precise;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tick();
    expect(c.running, isFalse, reason: 'iOS may refuse a start in the background');
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tick();
    expect(c.running, isTrue);

    location = const IphoneLocation(allowed: false, precise: true);
    await tick();
    expect(c.running, isFalse);
    watch.next = ShiftWatchResult.ended;
    await tick();
    expect((c.active, await store.isTrackingEnabled()), (false, false), reason: 'the end of the shift counts also without location');
    location = _precise;
    await tick();
    expect(traccar.tracking, isFalse);
    c.dispose();
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('one wrong answer about the location does not stop tracking', (tester) async {
    final traccar = _Sdk();
    final store = ConfigStore();
    await store.save(config);
    final answers = <IphoneLocation>[];
    final c = TrackingController(
      store: store,
      traccar: traccar,
      shiftWatch: _Watch()..next = ShiftWatchResult.open,
      iphoneLocation: () async => answers.isEmpty ? _precise : answers.removeAt(0),
    );
    await c.init();
    await c.start();
    answers.add(const IphoneLocation(allowed: false, precise: false));
    await tester.pump(const Duration(seconds: 15));
    await tester.pump(const Duration(seconds: 3));
    await tester.pump();
    expect(answers, isEmpty);
    expect((c.running, traccar.tracking), (true, true));
    c.dispose();
    debugDefaultTargetPlatformOverride = null;
  });

  for (final (name, lost) in [
    ('refused', const IphoneLocation(allowed: false, precise: true)),
    ('not precise', const IphoneLocation(allowed: true, precise: false)),
  ]) {
    test('location $name: does not say it tracks, and starts anew once allowed', () async {
      final traccar = _Sdk();
      final store = ConfigStore();
      await store.save(config);
      var location = _precise;
      final c = TrackingController(store: store, traccar: traccar, shiftWatch: _Watch(), iphoneLocation: () async => location);
      await c.init();
      await c.start();
      expect(c.running, isTrue);

      location = lost;
      await c.resumeIfEnabled();
      expect((c.running, c.active, traccar.tracking), (false, true, false));

      location = _precise;
      final before = traccar.configs;
      await c.resumeIfEnabled();
      expect((c.running, traccar.configs), (true, before + 1), reason: 'the SDK does not ask iOS again by itself');
      c.dispose();
    });

    test('location $name at the start: waits, also after the app was closed, and a stop ends that', () async {
      final traccar = _Sdk();
      final store = ConfigStore();
      await store.save(config);
      TrackingController make() => TrackingController(store: store, traccar: traccar, iphoneLocation: () async => lost);
      final first = make();
      await first.init();
      await first.start();
      expect((first.running, first.active, traccar.tracking), (false, true, false));
      first.dispose();

      final c = make();
      await c.init();
      expect((c.running, c.active), (false, true));
      await TrackingShiftTracking(c).stop();
      expect((c.active, await store.isTrackingEnabled()), (false, false));
      c.dispose();
    });
  }

  for (final (name, change) in <(String, void Function(FakeShiftApi))>[
    ('someone else signs in', (api) => api.user = 'u2'),
    ('the access was removed', (api) => api.role = null),
    ('the server knows no open shift', (api) => api.crew.remove(shiftId)),
  ]) {
    test('$name while the location is away: tracking does not come back', () async {
      var location = _precise;
      final traccar = _Sdk();
      final c = TrackingController(store: ConfigStore(), traccar: traccar, iphoneLocation: () async => location);
      final api = FakeShiftApi();
      final store = SetupStore();
      ShiftController make() => ShiftController(
        api: api,
        store: store,
        setup: testSetup,
        tracking: TrackingShiftTracking(c),
        clock: () => DateTime(2026, 11, 30, 7),
      );
      final first = make();
      await first.init();
      await first.requestStart(bus2);
      expect(traccar.tracking, isTrue);
      location = const IphoneLocation(allowed: true, precise: false);
      await c.resumeIfEnabled();

      change(api);
      if (api.user == 'u2') api.crew.remove(shiftId);
      final second = make();
      await second.init();
      expect(second.shift, isNull);
      expect(c.active, isFalse);
      location = _precise;
      await c.resumeIfEnabled();
      expect((c.running, traccar.tracking), (false, false));
      first.dispose();
      second.dispose();
      c.dispose();
    });
  }

  group('permissions', () {
    final opened = <String>[];
    late Map<int, int> status;
    late Map<String, Object> access;
    const whenInUse = 5, always = 4;
    setUp(() {
      opened.clear();
      status = {whenInUse: 1, always: 0};
      access = {'allowed': true, 'precise': true};
      messenger.setMockMethodCallHandler(const MethodChannel('flutter.baseflow.com/permissions/methods'), (call) async {
        switch (call.method) {
          case 'checkPermissionStatus':
            return status[call.arguments as int];
          case 'checkServiceStatus':
            return 1;
          case 'requestPermissions':
            status[whenInUse] = 4; // refused
            return {for (final p in call.arguments as List) p: 4};
          case 'openAppSettings':
            opened.add('settings');
            return true;
        }
        return null;
      });
      messenger.setMockMethodCallHandler(const MethodChannel('org.buspilot.vehicle/device'), (call) async => call.method == 'locationAccess' ? access : null);
    });

    test('"while using" is enough; without "precise", or locked, only the settings help', () async {
      const p = TrackingPermissions();
      expect((await p.check()).requiredGranted, isTrue);
      access['precise'] = false;
      var s = await p.check();
      expect((s.requiredGranted, s.locationDeniedForever), (false, true));
      access['precise'] = true;
      status[whenInUse] = 2;
      s = await p.check();
      expect((s.requiredGranted, s.locationDeniedForever), (false, true));
    });

    test('a refusal does not open the settings, the next tap does', () async {
      const p = TrackingPermissions();
      status[whenInUse] = 0;
      await p.requestLocation();
      expect(opened, isEmpty);
      await p.requestLocation();
      expect(opened, ['settings']);
    });

    test('"always" asked before: the settings are offered', () async {
      const p = TrackingPermissions();
      expect((await p.check()).locationAlways.isPermanentlyDenied, isFalse);
      access['alwaysAsked'] = true;
      expect((await p.check()).locationAlways.isPermanentlyDenied, isTrue);
    });
  });

  testWidgets('welcome, with the main location switch off: says where it is and goes there', (tester) async {
    final p = _SwitchOff();
    await tester.pumpWidget(localizedApp(AfterSignInIntro(name: null, showPrivacy: false, permissions: p, onDone: () {}), branded: true));
    await tester.pumpAndSettle();
    expect(find.textContaining('Privacy & Security'), findsOneWidget);
    await tester.tap(find.text('Open settings'));
    await tester.pumpAndSettle();
    expect(p.opened, ['location']);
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
