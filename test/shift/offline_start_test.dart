import 'dart:async';
import 'dart:convert';

import 'package:buspilot_vehicle/src/setup/setup_payload.dart';
import 'package:buspilot_vehicle/src/setup/setup_store.dart';
import 'package:buspilot_vehicle/src/shift/kept_check_in.dart';
import 'package:buspilot_vehicle/src/shift/shift_api.dart';
import 'package:buspilot_vehicle/src/shift/shift_controller.dart';
import 'package:buspilot_vehicle/src/shift/shift_models.dart';
import 'package:buspilot_vehicle/src/shift/shift_outbox.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../helpers/shift_fakes.dart';

/// Starting a shift without signal (vehicle-app#220): the kept check-in, the
/// order of sending, restarts, doubles and refusals.
void main() {
  late FakeShiftApi api;
  late FakeTracking tracking;
  late SetupStore store;
  late DateTime now;
  bool? followed;
  late int asked;
  const real = 'https://engine.example.org/v1/positions';
  const hold = ShiftControllerStart.holdAddress;
  final startCheck = alcoholCheck();
  final endCheck = alcoholCheck(moment: ChecklistMoment.shiftEnd, id: 'c2');
  const good = <String, Object?>{'i1': false, 'i2': 0};
  const bad = <String, Object?>{'i1': true, 'i2': 0.2};

  setUp(() {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    api = FakeShiftApi()
      ..strict = true
      ..checklists = [startCheck, endCheck];
    tracking = FakeTracking();
    store = SetupStore();
    now = DateTime(2026, 11, 30, 7);
    followed = true;
    asked = 0;
  });

  final made = <ShiftController>[];
  tearDown(() {
    for (final c in made) {
      c.dispose();
    }
    made.clear();
  });

  ShiftController make({SetupPayload setup = testSetup}) {
    final c = ShiftController(
      api: api,
      store: store,
      setup: setup,
      tracking: tracking,
      clock: () => now,
      shiftFollowed: (_, _) async {
        asked++;
        return followed;
      },
    );
    made.add(c);
    return c;
  }

  Future<void> settle() async {
    for (var i = 0; i < 20; i++) {
      await Future<void>.delayed(Duration.zero);
    }
  }

  /// The app closed and opened again.
  Future<ShiftController> restart(ShiftController old, {SetupPayload setup = testSetup}) async {
    old.dispose();
    made.remove(old);
    tracking.running = false;
    final c = make(setup: setup);
    await c.init();
    await settle();
    return c;
  }

  /// Loaded with signal, which is gone then.
  Future<ShiftController> loadedThenOffline({SetupPayload setup = testSetup}) async {
    final c = make(setup: setup);
    await c.init();
    await settle();
    api.offline = true;
    return c;
  }

  /// What the start flow does without signal.
  Future<String> startOffline(ShiftController c, {Vehicle vehicle = bus2, String? plan}) async {
    final a = StartAttempt();
    await expectLater(c.requestStart(vehicle, plannedShiftId: plan, attempt: a), throwsA(isA<ShiftApiException>().having((e) => e.unreachable, 'unreachable', isTrue)));
    a.withoutSignal = true;
    for (final l in (await c.keptStartChecklists(vehicle))!) {
      final r = await c.submitStartChecklist(a, l, good, vehicle: vehicle, deviceId: await c.deviceId());
      expect(r.queued, isTrue);
      expect(r.blockingFailed, isFalse);
    }
    now = now.add(const Duration(minutes: 1));
    await c.startWithoutSignal(a, vehicle, plannedShiftId: plan);
    await settle();
    return a.shiftId;
  }

  group('the kept check-in', () {
    test('an app start without signal shows the vehicles, plans and role of the last load', () async {
      api.plans = [
        PlannedShift(id: 'p1', startsAt: DateTime(2026, 11, 30, 7, 30), endsAt: DateTime(2026, 11, 30, 12), vehicle: bus1, note: 'n'),
        PlannedShift(id: 'p0', startsAt: DateTime(2026, 11, 30, 1), endsAt: DateTime(2026, 11, 30, 6), vehicle: bus1),
      ];
      final c = await restart(await loadedThenOffline());
      expect(c.phase, ShiftPhase.checkIn);
      expect(c.checkInKept, isTrue);
      expect(c.role, StaffRole.driver);
      expect([for (final v in c.vehicles) v.id], ['v1', 'v2']);
      expect(c.vehicles.first.signInRequired, isTrue);
      expect(c.plans.single.id, 'p1', reason: 'one that is over is not shown');
      expect(c.plans.single.vehicle?.id, 'v1');
      // Signal again: the real one.
      api.offline = false;
      api.vehicleList = [bus1];
      await c.retry();
      expect(c.checkInKept, isFalse);
      expect(c.vehicles.single.id, 'v1');
    });

    test('the app comes back with signal: everything is read, also a shift open on the server (vehicle-app#219)', () async {
      final c = await restart(await loadedThenOffline());
      expect(c.checkInKept, isTrue);
      expect(c.staff, isNull);
      c.pause();
      api.offline = false;
      now = now.add(const Duration(minutes: 5));
      // In the middle of a start: left alone.
      c.startInProgress = true;
      c.resume();
      await settle();
      expect(c.checkInKept, isTrue);
      c.startInProgress = false;
      api.open = MyShift(testShift(), CrewRole.driver);
      c.resume();
      await settle();
      expect(c.staff, isNotNull);
      expect(c.phase, ShiftPhase.inShift);
    });

    test('two reads at once: the newer one is shown and kept, whichever answers last (vehicle-app#219)', () async {
      PlannedShift plan(String id) =>
          PlannedShift(id: id, startsAt: DateTime(2026, 11, 30, 8), endsAt: DateTime(2026, 11, 30, 12), vehicle: bus1);
      final c = make();
      await c.init();
      api.plans = [plan('old')];
      final gate = api.bookingsGate = Completer<void>();
      final older = c.refreshCheckIn();
      await settle();
      api.plans = [plan('new')];
      api.bookingsGate = null;
      await c.refreshCheckIn();
      gate.complete();
      await older;
      expect(c.plans.single.id, 'new');
      expect(await store.keptCheckIn('u1'), allOf(contains('"new"'), isNot(contains('"old"'))));
    });

    test('the session refused when the app comes back: nothing of theirs stays (vehicle-app#219)', () async {
      final c = make();
      await c.init();
      await settle();
      expect(await store.keptCheckIn('u1'), isNotNull);
      c.pause();
      now = now.add(const Duration(minutes: 5));
      api.sessionRefused = true;
      c.resume();
      await settle();
      expect(c.phase, ShiftPhase.signedOut);
      expect(await store.keptCheckIn('u1'), isNull);
    });

    test('the next person signs in while the load of the last one hangs: theirs is loaded', () async {
      final c = make();
      await c.init();
      await settle();
      final gate = api.bookingsGate = Completer<void>();
      final hangs = c.retry();
      await settle();
      await c.signOut();
      api.bookingsGate = null;
      api.signInUser = 'u2';
      await c.verifyCode('b@example.org', '123456');
      gate.complete();
      await hangs;
      await settle();
      expect(api.user, 'u2');
      expect(c.phase, ShiftPhase.checkIn);
      expect(c.vehicles, isNotEmpty);
    });

    test('started without signal, sent, ended with signal: no old connection error', () async {
      final c = await restart(await loadedThenOffline());
      expect(c.loadError, isNotNull);
      await c.startWithoutSignal(StartAttempt(), bus2);
      api.offline = false;
      await c.sendWaiting();
      await settle();
      expect(c.startWaiting, isFalse);
      await c.endShift();
      await settle();
      expect(c.phase, ShiftPhase.checkIn);
      expect(c.loadError, isNull);
    });

    test('nothing kept: no vehicles, and no start', () async {
      api.offline = true;
      final c = make();
      await c.init();
      expect(c.checkInKept, isFalse);
      expect(c.vehicles, isEmpty);
      expect(await c.keptStartChecklists(bus2), isNull);
    });

    test('not for another person, another operator, or after 14 days', () async {
      final c = await loadedThenOffline();
      expect(await c.keptStartChecklists(bus2), hasLength(1));
      expect(await c.keptStartChecklists(const Vehicle(id: 'v9', name: 'New bus')), isNull, reason: 'its checks are not known');
      Future<KeptCheckIn?> load({String user = 'u1', String op = operatorId, Duration later = Duration.zero}) =>
          KeptCheckIn.load(store, userId: user, operatorId: op, now: now.add(later));
      expect(await load(), isNotNull);
      expect(await load(user: 'u2'), isNull);
      expect(await load(op: 'other'), isNull);
      expect(await load(later: const Duration(days: 15)), isNull);
      await c.signOut();
      expect(await load(), isNull, reason: 'forgotten at sign-out');
    });

    test('a plan on a bus the person may not drive: no start, as the server would refuse it', () async {
      api
        ..vehicleList = [bus1]
        ..plans = [PlannedShift(id: 'p1', startsAt: DateTime(2026, 11, 30, 7, 30), endsAt: DateTime(2026, 11, 30, 12), vehicle: bus2)];
      final c = await loadedThenOffline();
      expect(await c.keptStartChecklists(bus2), isNull);
      expect(await c.keptStartChecklists(bus1), hasLength(1));
    });

    test('a checklist for some vehicles counts for those only; a broken copy is none', () async {
      api.checklists = [
        startCheck,
        Checklist.fromJson({...alcoholCheck(id: 'c9').toKept(), 'checklist_vehicle': [{'vehicle_id': 'v1'}]}),
      ];
      final c = await loadedThenOffline();
      expect([for (final l in (await c.keptStartChecklists(bus1))!) l.id], ['c1', 'c9']);
      expect([for (final l in (await c.keptStartChecklists(bus2))!) l.id], ['c1']);
      await store.setKeptCheckIn(jsonEncode({'user': 'u1', 'operator': operatorId, 'at': 'x'}));
      expect(await c.keptStartChecklists(bus1), isNull);
    });
  });

  group('starting', () {
    test('the shift is on at once; the start goes first, then its check, each once, with the driver\'s times', () async {
      final c = await loadedThenOffline();
      final id = await startOffline(c, plan: 'p1');
      expect(c.phase, ShiftPhase.inShift);
      expect(c.shift?.id, id);
      expect(c.shift?.vehicleName, 'Bus 2');
      expect(c.shift?.startedAt, DateTime(2026, 11, 30, 7, 1));
      expect(c.startWaiting, isTrue);
      expect(c.checkPending, isFalse, reason: 'the phone check needs signal');
      expect(await store.currentShiftId(), id);
      expect(tracking.running, isTrue, reason: 'positions are kept from the start');
      expect(tracking.address, hold);
      expect(api.arrived, isEmpty);

      api.offline = false;
      now = DateTime(2026, 11, 30, 9);
      await c.sendWaiting();
      await settle();
      expect(api.arrived, ['start', 'check']);
      final call = api.startCalls.last;
      expect(call.clientId, id);
      expect(call.startedAt, DateTime(2026, 11, 30, 7, 1));
      expect(call.vehicleId, 'v2');
      expect(call.plannedShiftId, 'p1');
      expect(call.deviceId, await c.deviceId());
      expect(call.takeover, isFalse, reason: 'nobody is stopped');
      expect(api.submitted.single.$3, id, reason: 'the check belongs to the shift');
      expect(api.submittedRuns.single.checkedAt, DateTime(2026, 11, 30, 7));
      expect(await c.outbox.items(), isEmpty);
      expect(c.startWaiting, isFalse);
      expect(c.shift?.id, id);
      expect(c.phase, ShiftPhase.inShift);
      expect(tracking.address, real);
    });

    test('the vehicle has its own tracker: no positions, nothing held', () async {
      api.vehicleList = [trackerBus];
      final c = await loadedThenOffline();
      await startOffline(c, vehicle: trackerBus);
      expect(tracking.running, isFalse);
      expect(await store.heldPositions(), isNull);
      api.offline = false;
      await c.sendWaiting();
      expect(api.startCalls.last.deviceId, isNull);
    });

    test('a lost reply online: the same ID again, one shift', () async {
      api.checklists = [];
      final c = make();
      await c.init();
      await settle();
      api.loseNextReply = true;
      final a = StartAttempt();
      await expectLater(c.requestStart(bus2, attempt: a), throwsA(isA<ShiftApiException>()));
      expect(api.shifts.keys, [a.shiftId], reason: 'the server has it');
      await c.startWithoutSignal(a, bus2);
      await c.sendWaiting();
      await settle();
      expect(api.shifts.keys, [a.shiftId]);
      expect(api.arrived, ['start']);
      expect(await c.outbox.items(), isEmpty);
      expect(c.shift?.id, a.shiftId);
    });

    test('a lost reply of the waiting start or of its check: sent again, nothing double', () async {
      final c = await loadedThenOffline();
      final id = await startOffline(c);
      api
        ..offline = false
        ..loseNextReply = true;
      await c.sendWaiting();
      expect(api.arrived, ['start']);
      expect(await c.outbox.items(), hasLength(2), reason: 'no answer: kept');
      api.loseNextReply = true;
      await c.sendWaiting();
      await c.sendWaiting();
      await settle();
      expect(api.arrived, ['start', 'check']);
      expect(api.shifts.keys, [id]);
      expect(api.submitted, hasLength(1));
      expect(await c.outbox.items(), isEmpty);
    });

    test('a check that arrived online while its reply was lost is not sent as another', () async {
      final c = make();
      await c.init();
      await settle();
      final a = StartAttempt();
      api.loseNextReply = true;
      final r = await c.submitStartChecklist(a, startCheck, good, vehicle: bus2);
      expect(r.queued, isTrue);
      expect(a.withoutSignal, isTrue);
      expect(api.submitted, hasLength(1));
      await c.startWithoutSignal(a, bus2);
      await c.sendWaiting();
      await settle();
      expect(api.submitted, hasLength(1));
      expect(await c.outbox.items(), isEmpty);
      expect(await c.outbox.undelivered('u1'), isFalse);
    });

    test('a server that does not answer: after 10 seconds the drive can start', () {
      fakeAsync((async) {
        final c = make();
        c.init();
        async.elapse(const Duration(seconds: 1));
        ShiftApiException? error;
        api.holdStarts();
        c.requestStart(bus2, attempt: StartAttempt()).then<void>((_) {}, onError: (Object e) {
          error = e as ShiftApiException;
        });
        async.elapse(const Duration(seconds: 9));
        expect(error, isNull);
        async.elapse(const Duration(seconds: 2));
        expect(error?.unreachable, isTrue);
        expect(c.busy, isFalse);
        c.dispose();
        made.remove(c);
      });
    });
  });

  group('after a restart', () {
    test('still in the shift, still held; then sent once', () async {
      final id = await startOffline(await loadedThenOffline());
      // Far over the 20 h a kept shift shows: the driver has not ended it.
      now = now.add(const Duration(hours: 30));
      final c = await restart(made.single);
      expect(c.phase, ShiftPhase.inShift);
      expect(c.shift?.id, id);
      expect(c.shift?.vehicleName, 'Bus 2');
      expect(c.crewRole, CrewRole.driver);
      expect(c.startWaiting, isTrue);
      expect(tracking.running, isTrue);
      expect(tracking.address, hold);
      api.offline = false;
      await c.checkShift();
      await settle();
      expect(api.arrived, ['start', 'check']);
      expect(c.shift?.id, id);
      expect(tracking.address, real);
    });

    test('with signal at the restart: sent during the load', () async {
      final id = await startOffline(await loadedThenOffline());
      api.offline = false;
      final c = await restart(made.single);
      expect(api.arrived, ['start', 'check']);
      expect(c.phase, ShiftPhase.inShift);
      expect(c.shift?.id, id);
      expect(c.startWaiting, isFalse);
    });

    test('closed between the two writes: the shift comes back', () async {
      final id = await startOffline(await loadedThenOffline());
      await store.setCurrentShiftId(null);
      final c = await restart(made.single);
      expect(c.phase, ShiftPhase.inShift);
      expect(c.shift?.id, id);
      expect(await store.currentShiftId(), id);
    });
  });

  group('started and ended without signal', () {
    test('the end list comes from the check-in; all in order, positions go once the engine knows the shift', () async {
      final c = await loadedThenOffline();
      final id = await startOffline(c);
      expect((await c.keptEndChecklists())?.single.id, 'c2');
      now = DateTime(2026, 11, 30, 12);
      final r = await c.submitEndChecklist(endCheck, good, shiftId: id, vehicleId: 'v2', deviceId: await c.deviceId());
      expect(r.queued, isTrue);
      now = DateTime(2026, 11, 30, 12, 1);
      await c.endShift();
      expect(c.phase, ShiftPhase.checkIn);
      expect(c.checkInKept, isTrue);
      expect(tracking.running, isFalse);
      expect(tracking.address, hold, reason: 'the engine does not know the phone yet');
      final again = await restart(c);
      expect(again.phase, ShiftPhase.checkIn);
      expect(again.shift, isNull, reason: 'ended on this phone');
      expect(again.endWaiting, isTrue);

      api.offline = false;
      await again.sendWaiting();
      await settle();
      expect(api.arrived, ['start', 'check', 'check', 'end']);
      expect(api.submitted.map((s) => s.$1), ['c1', 'c2']);
      expect(api.endedAts.single, DateTime(2026, 11, 30, 12, 1));
      expect(tracking.address, real);
      expect(tracking.running, isFalse);
      expect(await store.heldPositions(), isNull);
    });

    test('the next drive without signal: two shifts, one after the other', () async {
      final c = await loadedThenOffline();
      final first = await startOffline(c);
      await c.endShift();
      final second = await startOffline(c, vehicle: bus1);
      expect(second, isNot(first));
      api.offline = false;
      await c.sendWaiting();
      await settle();
      expect(api.arrived, ['start', 'check', 'end', 'start', 'check']);
      expect(api.ended, [first]);
      expect(c.shift?.id, second);
    });

    test('a note written in a shift the server does not know goes out after its start', () async {
      final c = await loadedThenOffline();
      final id = await startOffline(c);
      api.offline = false;
      // Signal again, but the start was not sent yet: it goes first.
      expect(await c.sendNote(id, 'hello'), isTrue);
      expect(api.arrived, ['start', 'check', 'note']);
      expect(api.notes.values.single.shiftId, id);
    });
  });

  group('the server refuses the start', () {
    for (final (code, error) in [('42501', ShiftApiError.notAllowed), ('P0001', ShiftApiError.refused), ('22023', ShiftApiError.other)]) {
      test('$code: kept with all that belongs to it, said calmly, and sent once the office sorted it out', () async {
        final c = await loadedThenOffline();
        final id = await startOffline(c);
        api
          ..offline = false
          ..lateStartError = ShiftApiException(error);
        await c.sendWaiting();
        await settle();
        expect(api.arrived, isEmpty);
        expect(c.startRefused, isTrue);
        expect(c.phase, ShiftPhase.inShift, reason: 'the bus is on the road');
        expect(tracking.address, hold);
        await c.endShift();
        expect(await c.outbox.items(), hasLength(3));
        expect(c.phase, ShiftPhase.checkIn);
        expect(c.endWaiting, isFalse, reason: 'signal alone does not send it');
        // The next drive is not held up.
        final a = StartAttempt();
        final r = await c.requestStart(bus1, attempt: a);
        expect(r, isA<ShiftStarted>());
        expect(c.shift?.id, a.shiftId);
        await settle();
        expect(tracking.address, real, reason: 'the new drive shows live');
        api.lateStartError = null;
        await c.sendWaiting();
        await settle();
        expect(api.arrived, ['start', 'start', 'check', 'end']);
        expect(api.ended, [id]);
        expect(c.startRefused, isFalse);
        expect(c.shift?.id, a.shiftId, reason: 'the current drive goes on');
      });
    }

    test('server busy: kept and tried again, not marked', () async {
      final c = await loadedThenOffline();
      await startOffline(c);
      api
        ..offline = false
        ..lateStartError = const ShiftApiException(ShiftApiError.serverBusy);
      await c.sendWaiting();
      expect(c.startRefused, isFalse);
      expect(c.startWaiting, isTrue);
      expect(await c.outbox.items(), hasLength(2));
    });

    test('a shared phone signs out after the drive; the start waits for its person', () async {
      final setup = testSetup.copyWith(phone: PhoneKind.shelf);
      final c = await loadedThenOffline(setup: setup);
      await startOffline(c);
      api
        ..offline = false
        ..lateStartError = const ShiftApiException(ShiftApiError.notAllowed);
      await c.sendWaiting();
      await c.endShift();
      expect(c.phase, ShiftPhase.signedOut);
      expect(await c.outbox.items(), hasLength(3));
    });

    test('over 7 days old: dropped at a send, with a note until closed', () async {
      final c = await loadedThenOffline();
      await startOffline(c);
      await c.endShift();
      now = now.add(const Duration(days: 8));
      expect(await c.outbox.items(), hasLength(3), reason: 'never without the server');
      api.offline = false;
      await c.sendWaiting();
      expect(await c.outbox.items(), isEmpty);
      expect(c.startUndelivered, isTrue);
      await c.dismissUndeliveredStart();
      expect(c.startUndelivered, isFalse);
    });
  });

  group('a shared phone', () {
    final setup = testSetup.copyWith(phone: PhoneKind.shelf);

    test('signed in with signal: starts and ends without; signs out once all is sent', () async {
      final c = await loadedThenOffline(setup: setup);
      await startOffline(c);
      await c.endShift();
      expect(c.phase, ShiftPhase.checkIn);
      expect(await c.keptStartChecklists(bus2), isNull, reason: 'signed in only to send: nobody starts as them');
      api.offline = false;
      await c.sendWaiting();
      await settle();
      expect(api.arrived, ['start', 'check', 'end']);
      expect(c.phase, ShiftPhase.signedOut);
      expect(tracking.address, real);
    });

    test('the next person does not get the shift that waits; its own driver does', () async {
      final c = await loadedThenOffline(setup: setup);
      final id = await startOffline(c);
      // The session is lost and someone else signs in.
      api
        ..offline = false
        ..user = 'u2'
        ..lateStartError = null;
      await c.personPicked();
      await settle();
      expect(c.phase, ShiftPhase.checkIn);
      expect(tracking.running, isFalse);
      expect(api.arrived, isEmpty, reason: 'never with another person\'s session');
      api.user = 'u1';
      await c.personPicked();
      await settle();
      expect(api.arrived, ['start', 'check']);
      expect(c.shift?.id, id);
    });
  });

  group('failed checks', () {
    test('without signal: goes to the office alone, and holds the start for a day also after a new sign-in', () async {
      final c = await loadedThenOffline();
      final a = StartAttempt()..withoutSignal = true;
      final r = await c.submitStartChecklist(a, startCheck, bad, vehicle: bus2);
      expect(r.blockingFailed, isTrue);
      expect(await c.startHeld(), isFalse, reason: 'held, not one to answer again');
      expect((await c.outbox.items()).single.shiftId, isNull);
      final again = await restart(c);
      expect(await again.startHeld(), isFalse);
      await store.setCurrentShiftId(null);
      await again.signOut();
      api.user = 'u1';
      expect(await again.startHeld(), isFalse);
      api.user = 'u2';
      expect(await again.startHeld(), isNull, reason: 'someone else is not held');
      api.user = 'u1';
      now = now.add(const Duration(hours: 25));
      expect(await again.startHeld(), isNull);
      api.offline = false;
      await again.sendWaiting();
      expect(api.arrived, ['check']);
      expect(api.submitted.single.$3, isNull);
    });

    test('a mistaken "No" answered again: both belong to the shift, in order', () async {
      api.checklists = [shortAlcoholCheck()];
      final c = await loadedThenOffline();
      final a = StartAttempt()..withoutSignal = true;
      final list = api.checklists.single;
      expect((await c.submitStartChecklist(a, list, {'s1': false}, vehicle: bus2)).blockingFailed, isTrue);
      expect(await c.startHeld(), isTrue, reason: 'may answer again');
      now = now.add(const Duration(minutes: 1));
      expect((await c.submitStartChecklist(a, list, {'s1': true}, vehicle: bus2)).passed, isTrue);
      expect(await c.startHeld(), isNull);
      await c.startWithoutSignal(a, bus2);
      api.offline = false;
      await c.sendWaiting();
      expect(api.arrived, ['start', 'check', 'check']);
      expect(api.submitted.map((s) => (s.$2['s1'], s.$3)), [(false, a.shiftId), (true, a.shiftId)]);
    });

    test('a reading above zero is not one to answer again', () async {
      api.checklists = [shortAlcoholCheck()];
      final c = await loadedThenOffline();
      await c.submitStartChecklist(StartAttempt()..withoutSignal = true, api.checklists.single, {'s1': true, 's2': 0.1}, vehicle: bus2);
      expect(await c.startHeld(), isFalse);
    });

    test('a hold the server no longer has is lifted at the next start with signal', () async {
      final c = make();
      await c.init();
      await c.noteStartHeld(again: false);
      expect(await c.startHeld(), isFalse);
      await c.requestStart(bus2);
      expect(await c.startHeld(), isNull);
    });
  });

  group('found in the review', () {
    test('a load still reading when the drive starts leaves it alone', () async {
      for (final offline in [false, true]) {
        api.checklists = [];
        final c = make();
        await c.init();
        await settle();
        final gate = api.holdOpenShift();
        final load = c.retry();
        await settle();
        if (offline) {
          await c.startWithoutSignal(StartAttempt()..withoutSignal = true, bus2);
        } else {
          await c.requestStart(bus2);
        }
        gate.complete();
        await load;
        await settle();
        expect(c.phase, ShiftPhase.inShift);
        expect(c.shift, isNotNull);
        expect(tracking.running, isTrue);
        await c.endShift();
        c.dispose();
        made.remove(c);
      }
    });

    test('access removed while the start waits: nothing records on', () async {
      final c = await loadedThenOffline();
      await startOffline(c);
      api
        ..offline = false
        ..role = null;
      final again = await restart(c);
      expect(again.phase, ShiftPhase.notStaff);
      expect(tracking.running, isFalse);
    });

    test('a failed check the server does not have yet still holds a start with signal', () async {
      final c = await loadedThenOffline();
      await c.submitStartChecklist(StartAttempt()..withoutSignal = true, startCheck, bad, vehicle: bus2);
      api
        ..offline = false
        ..submitError = const ShiftApiException(ShiftApiError.serverBusy);
      final calls = api.startCalls.length;
      await expectLater(c.requestStart(bus2, attempt: StartAttempt()), throwsA(isA<ShiftApiException>().having((e) => e.unreachable, 'unreachable', isTrue)));
      expect(api.startCalls, hasLength(calls), reason: 'the server would let it through');
      expect(await c.startHeld(), isFalse);
      // Sent: the server decides.
      api.submitError = null;
      await c.requestStart(bus2, attempt: StartAttempt());
      expect(api.arrived.first, 'check');
      expect(api.startCalls, hasLength(calls + 1));
    });

    test('a start made for another operator is not taken up after a new setup', () async {
      await startOffline(await loadedThenOffline());
      await store.setCurrentShiftId(null);
      final c = await restart(made.single, setup: SetupPayload(
        supabaseUrl: testSetup.supabaseUrl,
        supabaseKey: testSetup.supabaseKey,
        traccarUrl: testSetup.traccarUrl,
        operatorId: '6f1c2d3e-4a5b-4c6d-8e7f-001122334455',
      ));
      expect(c.shift, isNull);
      expect(tracking.running, isFalse);
    });

    test('changing the bus before the start is sent: its own error, not the connection', () async {
      final c = await loadedThenOffline();
      await startOffline(c);
      await expectLater(c.requestChange(bus1), throwsA(isA<ShiftApiException>().having((e) => e.error, 'error', ShiftApiError.startNotSent)));
    });

    test('a shared phone signed in only to send does not promise a start', () async {
      final c = await loadedThenOffline(setup: testSetup.copyWith(phone: PhoneKind.shelf));
      await startOffline(c);
      await c.endShift();
      expect((c.checkInKept, c.keptCanStart), (true, false));
    });
  });

  group('held positions', () {
    test('wait until the engine follows the shift', () {
      fakeAsync((async) {
        followed = false;
        final c = make();
        c.init();
        async.elapse(const Duration(seconds: 1));
        api.offline = true;
        final a = StartAttempt()..withoutSignal = true;
        c.startWithoutSignal(a, bus2);
        async.elapse(const Duration(seconds: 5));
        expect(asked, 0, reason: 'nothing to ask before the start is sent');
        api.offline = false;
        async.elapse(const Duration(seconds: 60));
        expect(api.arrived, ['start']);
        expect(asked, greaterThan(1));
        expect(tracking.address, hold);
        followed = true;
        async.elapse(const Duration(seconds: 31));
        expect(tracking.address, real);
        final before = asked;
        async.elapse(const Duration(minutes: 5));
        expect(asked, before, reason: 'no more asking');
        c.dispose();
        made.remove(c);
      });
    });

    test('no answer: they go after about two minutes', () {
      fakeAsync((async) {
        followed = null;
        final c = make();
        c.init();
        async.elapse(const Duration(seconds: 1));
        c.startWithoutSignal(StartAttempt(), bus2);
        async.elapse(const Duration(seconds: 31));
        expect(api.arrived, ['start']);
        expect(tracking.address, hold);
        async.elapse(const Duration(minutes: 3));
        expect(tracking.address, real);
        c.dispose();
        made.remove(c);
      });
    });

    test('a restart after the start was sent goes on waiting', () async {
      followed = false;
      final c = await loadedThenOffline();
      await startOffline(c);
      api.offline = false;
      await c.sendWaiting();
      await settle();
      expect(tracking.address, hold);
      followed = true;
      await restart(c);
      expect(tracking.address, real);
      expect(await store.heldPositions(), isNull);
    });
  });

  group('the outbox', () {
    test('a waiting start survives the store; an unreadable one is skipped', () async {
      final o = ShiftOutbox();
      final at = DateTime(2026, 11, 30, 7);
      await o.addStart(OutboxItem(kind: OutboxKind.start, userId: 'u1', shiftId: 's', clientId: 's', at: at, vehicleId: 'v', vehicleName: 'Bus', deviceId: 'd', plannedShiftId: 'p'), []);
      final i = (await ShiftOutbox().waitingStart('s'))!;
      expect((i.vehicleId, i.vehicleName, i.deviceId, i.plannedShiftId, i.at, i.refused), ('v', 'Bus', 'd', 'p', at, false));
      expect(OutboxItem.fromJson({'kind': 'start', 'user': 'u', 'shift': 's', 'client': 's', 'at': at.toIso8601String()}), isNull);
      expect(OutboxItem.fromJson({'kind': 'end', 'user': 'u', 'client': 's', 'at': at.toIso8601String()}), isNull);
    });

    test('only this person\'s failed check of the hour before, on this bus, joins the shift', () async {
      final o = ShiftOutbox();
      final at = DateTime(2026, 11, 30, 7);
      OutboxItem check(String id, {String user = 'u1', String vehicle = 'v', Duration before = const Duration(minutes: 5)}) => OutboxItem(
        kind: OutboxKind.checklist,
        userId: user,
        shiftId: null,
        clientId: id,
        at: at.subtract(before),
        checklistId: 'c',
        vehicleId: vehicle,
        answers: const {},
      );
      for (final i in [check('mine'), check('old', before: const Duration(hours: 2)), check('other', user: 'u2'), check('bus', vehicle: 'w')]) {
        await o.add(i);
      }
      await o.addStart(OutboxItem(kind: OutboxKind.start, userId: 'u1', shiftId: 's', clientId: 's', at: at, vehicleId: 'v'), [check('new')]);
      expect([for (final i in await o.items()) (i.clientId, i.shiftId)], [('old', null), ('other', null), ('bus', null), ('s', 's'), ('mine', 's'), ('new', 's')]);
    });
  });

  test('the calls: IDs and times only when given', () {
    expect(SupabaseShiftApi.startParams(null, null), isEmpty);
    expect(SupabaseShiftApi.startParams('id', DateTime.utc(2026, 11, 30, 7)), {'p_client_id': 'id', 'p_started_at': '2026-11-30T07:00:00.000Z'});
  });
}
