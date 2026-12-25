import 'dart:async';

import 'package:buspilot_vehicle/src/setup/setup_payload.dart';
import 'package:buspilot_vehicle/src/setup/setup_store.dart';
import 'package:buspilot_vehicle/src/shift/shift_api.dart';
import 'package:buspilot_vehicle/src/shift/shift_controller.dart';
import 'package:buspilot_vehicle/src/shift/shift_models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../helpers/shift_fakes.dart';

void main() {
  late FakeShiftApi api;
  late FakeTracking tracking;
  late SetupStore store;

  setUp(() {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    api = FakeShiftApi();
    tracking = FakeTracking();
    store = SetupStore();
  });

  ShiftController make({SetupPayload setup = testSetup}) =>
      ShiftController(api: api, store: store, setup: setup, tracking: tracking, clock: () => DateTime(2026, 11, 30, 7));

  test('signed out shows the sign-in', () async {
    api.user = null;
    final c = make();
    await c.init();
    expect(c.phase, ShiftPhase.signedOut);
  });

  test('not staff of the operator', () async {
    api.role = null;
    final c = make();
    await c.init();
    expect(c.phase, ShiftPhase.notStaff);
  });

  test('sign-in loads the check-in, last vehicle first', () async {
    api.user = null;
    await store.setLastVehicleId('v2');
    final c = make();
    await c.init();
    await c.verifyCode('a@b.c', '123456');
    expect(api.calls, contains('verify a@b.c 123456'));
    expect(c.phase, ShiftPhase.checkIn);
    expect(c.vehicles.map((v) => v.id), ['v2', 'v1']);
  });

  test('a start tracks with the phone ID and remembers the shift', () async {
    final c = make();
    await c.init();
    final r = await c.requestStart(bus2);
    expect(r, isA<ShiftStarted>());
    final id = await store.deviceId();
    expect(api.startCalls.single.deviceId, id);
    expect(tracking.log, ['start $id']);
    expect(c.phase, ShiftPhase.inShift);
    expect(c.tracksShift, isTrue);
    expect(await store.currentShiftId(), shiftId);
    expect(await store.lastVehicleId(), 'v2');
  });

  test('back from the background: the plan is read again, but its late answer never undoes a start (vehicle-app#219)', () async {
    final c = make();
    addTearDown(c.dispose);
    await c.init();
    api.plans = [PlannedShift(id: 'p1', startsAt: DateTime(2026, 11, 30, 8), endsAt: DateTime(2026, 11, 30, 12))];
    c.pause();
    c.resume();
    await pumpEventQueue();
    expect(c.plans, hasLength(1));
    final gate = api.bookingsGate = Completer<void>();
    final read = c.refreshCheckIn();
    await c.requestStart(bus2);
    expect(c.phase, ShiftPhase.inShift);
    gate.complete();
    await read;
    expect(c.phase, ShiftPhase.inShift);
  });

  test('a plan read while the person signs out is not kept (vehicle-app#219)', () async {
    final c = make();
    addTearDown(c.dispose);
    await c.init();
    api.plans = [PlannedShift(id: 'p1', startsAt: DateTime(2026, 11, 30, 8), endsAt: DateTime(2026, 11, 30, 12))];
    final gate = api.bookingsGate = Completer<void>();
    final read = c.refreshCheckIn();
    await c.signOut();
    gate.complete();
    await read;
    expect(c.phase, ShiftPhase.signedOut);
    expect(c.plans, isEmpty);
  });

  test('a vehicle with its own tracker: check-in without positions', () async {
    final c = make();
    await c.init();
    await c.requestStart(trackerBus);
    expect(api.startCalls.single.deviceId, isNull);
    expect(tracking.log, isEmpty);
    expect(c.tracksShift, isFalse);
    expect(c.phase, ShiftPhase.inShift);
  });

  test('a lost race is retried once', () async {
    api.startAnswers = [
      (_) => const ShiftConflict(deviceInShift: false),
      (call) => ShiftStarted(testShift(device: call.deviceId)),
    ];
    final c = make();
    await c.init();
    expect(await c.requestStart(bus2), isA<ShiftStarted>());
    expect(api.startCalls, hasLength(2));
  });

  test('a conflict is returned for the takeover question, not started', () async {
    api.startAnswers = [
      (_) => ShiftConflict(
        deviceInShift: false,
        openShift: OpenShift(id: 's0', vehicleName: 'Bus 2', startedAt: DateTime(2026, 11, 30, 7, 40), driverName: 'Tanaka'),
      ),
    ];
    final c = make();
    await c.init();
    expect(await c.requestStart(bus2), isA<ShiftConflict>());
    expect(c.phase, ShiftPhase.checkIn);
    expect(tracking.log, isEmpty);
  });

  test('tracking that does not start is shown, the shift still runs', () async {
    tracking.startOk = false;
    final c = make();
    await c.init();
    await c.requestStart(bus2);
    expect(c.phase, ShiftPhase.inShift);
    expect(c.trackingError, 'no permission');
    tracking.startOk = true;
    await c.retryTracking();
    expect(c.trackingError, isNull);
  });

  test('a shift ended by the server stops tracking and says so', () async {
    final c = make();
    await c.init();
    await c.requestStart(bus2);
    api.shifts[shiftId] = testShift(device: await store.deviceId(), endedAt: DateTime(2026, 11, 30, 17, 40), how: EndedHow.automatic);
    await c.checkShift();
    expect(tracking.running, isFalse);
    expect(tracking.log.last, 'stop');
    expect(c.phase, ShiftPhase.checkIn);
    expect(c.endedElsewhere?.endedHow, EndedHow.automatic);
    expect(await store.currentShiftId(), isNull);
  });

  group('the shift poll (vehicle-app#132)', () {
    late DateTime now;
    late ShiftController c;

    setUp(() async {
      now = DateTime(2026, 11, 30, 7);
      c = ShiftController(api: api, store: store, setup: testSetup, tracking: tracking, clock: () => now);
      await c.init();
      await c.requestStart(bus2);
      api.shiftChecks = 0;
    });

    Future<void> tick(Duration after) async {
      now = now.add(after);
      c.pollTick();
      await pumpEventQueue();
    }

    test('without the engine: every minute, one request each', () async {
      await tick(ShiftController.pollInterval);
      await tick(ShiftController.pollInterval);
      expect(api.shiftChecks, 2);
    });

    test('the engine vouches for the shift: read only every 5 minutes', () async {
      await tick(ShiftController.pollInterval);
      expect(api.shiftChecks, 1);
      for (var i = 0; i < 4; i++) {
        c.engineSawShift(shiftId);
        await tick(ShiftController.pollInterval);
      }
      expect(api.shiftChecks, 1);
      c.engineSawShift(shiftId);
      await tick(ShiftController.pollInterval);
      expect(api.shiftChecks, 2);
    });

    test("the engine's word runs out after 4 minutes", () async {
      await tick(ShiftController.pollInterval);
      c.engineSawShift(shiftId);
      await tick(const Duration(minutes: 3));
      expect(api.shiftChecks, 1);
      await tick(const Duration(minutes: 1));
      expect(api.shiftChecks, 2);
    });

    test('another shift or none on the bus: read now, at most once a minute', () async {
      api.shifts[shiftId] = testShift(device: await store.deviceId(), endedAt: DateTime(2026, 11, 30, 7, 30), how: EndedHow.byHand);
      c.engineSawShift(null);
      await pumpEventQueue();
      expect(api.shiftChecks, 1);
      expect(c.phase, ShiftPhase.checkIn);
      expect(tracking.running, isFalse);
    });

    test('a mismatch right after a read waits for the next tick', () async {
      await tick(ShiftController.pollInterval);
      c.engineSawShift('other');
      await pumpEventQueue();
      expect(api.shiftChecks, 1);
      now = now.add(ShiftController.pollInterval);
      c.engineSawShift('other');
      await pumpEventQueue();
      expect(api.shiftChecks, 2);
    });

    test('the engine refuses its check: its word no longer counts, the shift is read', () async {
      await tick(ShiftController.pollInterval);
      c.engineSawShift(shiftId);
      now = now.add(ShiftController.pollInterval);
      c.engineCannotVouch();
      await pumpEventQueue();
      expect(api.shiftChecks, 2);
      await tick(const Duration(seconds: 10));
      expect(api.shiftChecks, 3, reason: 'no word, recent read: the tick still reads (every minute)');
    });

    test('the background service hears that the app watches only after a real answer (vehicle-app#135)', () async {
      tracking.appWatches = 0;
      await tick(ShiftController.pollInterval);
      expect(tracking.appWatches, 1, reason: 'a read: the shift is open');
      c.engineSawShift(shiftId);
      expect(tracking.appWatches, 2, reason: "the engine's word");
      await tick(ShiftController.pollInterval);
      expect(tracking.appWatches, 2, reason: 'a skipped tick is no answer');
    });

    test('signed out or failing in front: the background service is not held off', () async {
      tracking.appWatches = 0;
      api.failNext = const ShiftApiException(ShiftApiError.signedOut);
      await tick(ShiftController.pollInterval);
      expect(c.phase, ShiftPhase.inShift);
      expect(c.signInNeeded, isTrue);
      c.engineSawShift(shiftId);
      await tick(ShiftController.pollInterval);
      expect(tracking.appWatches, 0);
      api.failNext = const ShiftApiException(ShiftApiError.network);
      await tick(ShiftController.pollInterval);
      expect(tracking.appWatches, 0);
    });

    test('paused: no poll; back after a while: one read; back at once: none', () async {
      c.pause();
      expect(c.polling, isFalse);
      now = now.add(const Duration(minutes: 10));
      c.resume();
      await pumpEventQueue();
      expect(api.shiftChecks, 1);
      expect(c.polling, isTrue);
      c.pause();
      now = now.add(const Duration(seconds: 10));
      c.resume();
      await pumpEventQueue();
      expect(api.shiftChecks, 1);
      expect(c.polling, isTrue);
    });
  });

  test('a shift entered in the background does not poll there (vehicle-app#132)', () async {
    final c = make();
    await c.init();
    c.pause();
    await c.requestStart(bus2);
    expect(c.phase, ShiftPhase.inShift);
    expect(c.polling, isFalse);
    c.resume();
    expect(c.polling, isTrue);
  });

  test('offline during the shift: keeps tracking', () async {
    final c = make();
    await c.init();
    await c.requestStart(bus2);
    api.failNext = const ShiftApiException(ShiftApiError.network);
    await c.checkShift();
    expect(c.phase, ShiftPhase.inShift);
    expect(tracking.running, isTrue);
  });

  test('ending by hand stops tracking without a notice', () async {
    final c = make();
    await c.init();
    await c.requestStart(bus2);
    await c.endShift();
    expect(api.ended, [shiftId]);
    expect(tracking.running, isFalse);
    expect(c.endedElsewhere, isNull);
    expect(c.phase, ShiftPhase.checkIn);
  });

  test('a shelf phone signs out at the end of the shift', () async {
    final c = make(setup: testSetup.copyWith(phone: PhoneKind.shelf));
    await c.init();
    await c.requestStart(bus2);
    await c.endShift();
    expect(api.calls, contains('signOut'));
    expect(c.phase, ShiftPhase.signedOut);
  });

  test('restores a tracking shift after an app restart', () async {
    final first = make();
    await first.init();
    await first.requestStart(bus2);
    tracking.log.clear();
    final c = make();
    await c.init();
    expect(c.phase, ShiftPhase.inShift);
    expect(tracking.log, ['resume ${await store.deviceId()}']);
  });

  test('a shift that ended while the app was closed: notice, tracking off', () async {
    final first = make();
    await first.init();
    await first.requestStart(bus2);
    api.shifts[shiftId] = testShift(endedAt: DateTime(2026, 11, 30, 9), how: EndedHow.takeover);
    final c = make();
    await c.init();
    expect(c.phase, ShiftPhase.checkIn);
    expect(c.endedElsewhere?.endedHow, EndedHow.takeover);
    expect(tracking.running, isFalse);
  });

  test('an open shift found on the server without local state', () async {
    api.open = MyShift(testShift(device: 'bpv-${'0' * 32}'), CrewRole.driver);
    api.shifts[shiftId] = api.open!.shift;
    final c = make();
    await c.init();
    expect(c.phase, ShiftPhase.inShift);
    // Another phone's ID: this phone does not track it.
    expect(c.tracksShift, isFalse);
  });

  test('an assistant joins without positions and leaves', () async {
    final c = make();
    await c.init();
    await c.join(shiftId);
    expect(c.crewRole, CrewRole.assistant);
    expect(c.tracksShift, isFalse);
    expect(tracking.log, isEmpty);
    await c.endShift();
    expect(c.phase, ShiftPhase.checkIn);
  });

  test('offline at start: retry button, a stored shift keeps tracking', () async {
    await store.setCurrentShiftId(shiftId);
    api.failNext = const ShiftApiException(ShiftApiError.network);
    final c = make();
    await c.init();
    expect(c.phase, ShiftPhase.checkIn);
    expect(c.loadError?.error, ShiftApiError.network);
    expect(tracking.log.single, startsWith('resume'));
  });

  group('offline restart in a shift (vehicle-app#187)', () {
    test('shows the kept shift, then the server takes over', () async {
      final first = make();
      await first.init();
      await first.requestStart(bus2);
      first.dispose();
      // The app is killed; it starts again without connection.
      api.offline = true;
      tracking.log.clear();
      final c = make();
      addTearDown(c.dispose);
      await c.init();
      expect(c.phase, ShiftPhase.inShift);
      expect(c.shift?.id, shiftId);
      expect(c.shift?.vehicleName, first.shift?.vehicleName);
      expect(c.crewRole, CrewRole.driver);
      expect(c.shiftKept, isTrue);
      expect(c.loadError, isNull);
      expect(c.tracksShift, isTrue);
      expect(tracking.log.first, startsWith('resume'));
      // Still offline: the poll keeps the shift.
      await c.checkShift();
      expect(c.phase, ShiftPhase.inShift);
      expect(c.shiftKept, isTrue);
      // Back online: the server's shift, and the person's details.
      api.offline = false;
      await c.checkShift();
      await pumpEventQueue();
      expect(c.shiftKept, isFalse);
      expect(c.staff, isNotNull);
      expect(c.phase, ShiftPhase.inShift);
    });

    test('a shift that ended meanwhile ends when the server answers', () async {
      final first = make();
      await first.init();
      await first.requestStart(bus2);
      first.dispose();
      api.offline = true;
      final c = make();
      addTearDown(c.dispose);
      await c.init();
      expect(c.phase, ShiftPhase.inShift);
      api.offline = false;
      api.shifts[shiftId] = testShift(device: await store.deviceId(), endedAt: DateTime(2026, 11, 30, 9), how: EndedHow.automatic);
      await c.checkShift();
      expect(c.phase, ShiftPhase.checkIn);
      expect(c.endedElsewhere?.id, shiftId);
      // The check-in loads although the start never read the person.
      expect(c.vehicles, isNotEmpty);
      expect(c.staff, isNotNull);
      expect(await store.keptShift('u1'), isNull);
    });

    test('a kept shift from long ago is not shown', () async {
      final first = make();
      await first.init();
      await first.requestStart(bus2);
      first.dispose();
      api.offline = true;
      final c = ShiftController(
        api: api,
        store: store,
        setup: testSetup,
        tracking: tracking,
        clock: () => DateTime(2026, 11, 30, 7, 41).add(ShiftController.keptShiftFor),
      );
      addTearDown(c.dispose);
      await c.init();
      expect(c.phase, ShiftPhase.checkIn);
      expect(c.shift, isNull);
    });

    test("another person's kept shift is not used", () async {
      final first = make();
      await first.init();
      await first.requestStart(bus2);
      first.dispose();
      api.user = 'u2';
      api.offline = true;
      final c = make();
      addTearDown(c.dispose);
      await c.init();
      expect(c.phase, ShiftPhase.checkIn);
      expect(c.shift, isNull);
    });

    test('nothing is kept after the shift ended here or after sign-out', () async {
      final c = make();
      addTearDown(c.dispose);
      await c.init();
      await c.requestStart(bus2);
      expect(await store.keptShift('u1'), isNotNull);
      await c.endShift();
      expect(await store.keptShift('u1'), isNull);
      await c.requestStart(bus2);
      await c.signOut();
      expect(await store.keptShift('u1'), isNull);
    });
  });

  test('a slow poll does not end the next shift', () async {
    final c = make();
    await c.init();
    await c.requestStart(bus2);
    final device = await store.deviceId();
    api.shifts[shiftId] = testShift(device: device, endedAt: DateTime(2026, 11, 30, 9), how: EndedHow.automatic);
    // While the poll waits, the driver ends the shift and starts a new one.
    api.duringShiftCall = () async {
      api.startAnswers = [(call) => ShiftStarted(testShift(id: 'next', device: call.deviceId))];
      await c.endShift();
      await c.requestStart(bus2);
    };
    await c.checkShift();
    expect(c.shift?.id, 'next');
    expect(c.phase, ShiftPhase.inShift);
    expect(tracking.running, isTrue);
    expect(await store.currentShiftId(), 'next');
  });

  test("a shared phone: the previous person's shift is not the new person's", () async {
    final first = make(setup: testSetup.copyWith(phone: PhoneKind.shelf));
    await first.init();
    await first.requestStart(bus2);
    // Their session is lost; someone else signs in.
    api.user = 'u2';
    api.crew.remove(shiftId);
    final c = make(setup: testSetup.copyWith(phone: PhoneKind.shelf));
    await c.init();
    expect(c.phase, ShiftPhase.checkIn);
    expect(c.endedElsewhere, isNull);
    expect(api.calls, isNot(contains('signOut')));
    expect(tracking.running, isFalse);
  });

  test('after a restart: tracking that never started is started, not reported as on', () async {
    final first = make();
    await first.init();
    await first.requestStart(bus2);
    tracking.running = false;
    tracking.resumeStarts = false;
    tracking.log.clear();
    final c = make();
    await c.init();
    expect(tracking.log.last, startsWith('start'));
    expect(c.trackingRunning, isTrue);
    tracking.running = false;
    tracking.startOk = false;
    final d = make();
    await d.init();
    expect(d.trackingRunning, isFalse);
    expect(d.trackingError, isNotNull);
  });

  test('an assistant who left on another phone is out of the shift here too', () async {
    final c = make();
    await c.init();
    await c.join(shiftId);
    api.crew.remove(shiftId);
    await c.checkShift();
    expect(c.phase, ShiftPhase.checkIn);
  });

  test('the driver scanning their own code stays the driver', () async {
    final c = make();
    await c.init();
    await c.requestStart(bus2);
    await c.join(shiftId);
    expect(c.crewRole, CrewRole.driver);
    expect(c.tracksShift, isTrue);
  });

  for (final offline in [false, true]) {
    test("a shared phone: the next person (${offline ? 'offline' : 'not staff'}) signs in after the open drive has ended, and never gets its end", () async {
      final c = make(setup: testSetup.copyWith(phone: PhoneKind.shelf));
      await c.init();
      await c.requestStart(bus2);
      // A's session is lost while the app runs; B signs in on the same screen.
      api.user = null;
      await c.checkShift();
      api.signInUser = 'u3';
      await expectLater(c.verifyCode('b@example.org', '123456'), throwsA(isA<ShiftApiException>()));
      expect(c.shift, isNotNull, reason: "A's drive goes on");
      await c.endShift();
      if (offline) {
        api.failNext = const ShiftApiException(ShiftApiError.network);
      } else {
        api.role = null;
      }
      await c.verifyCode('b@example.org', '123456');
      expect(c.phase, offline ? ShiftPhase.checkIn : ShiftPhase.notStaff);
      await c.checkShift();
      expect(c.shift, isNull);
      expect(c.endedElsewhere, isNull);
      expect(api.ended, isEmpty);
      expect((await c.outbox.items()).single.userId, 'u1');
    });
  }
}
