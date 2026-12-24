import 'package:buspilot_vehicle/src/setup/setup_payload.dart';
import 'package:buspilot_vehicle/src/setup/setup_store.dart';
import 'package:buspilot_vehicle/src/shift/shift_api.dart';
import 'package:buspilot_vehicle/src/shift/shift_controller.dart';
import 'package:buspilot_vehicle/src/shift/shift_models.dart';
import 'package:buspilot_vehicle/src/shift/shift_outbox.dart';
import 'package:buspilot_vehicle/src/tracking/shift_watch.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../helpers/shift_fakes.dart';

/// A session lost or refused during a shift never signs the driver out
/// (vehicle-app#186, item 2).
void main() {
  late FakeShiftApi api;
  late FakeTracking tracking;
  late SetupStore store;
  late DateTime now;
  ShiftWatchResult Function()? watch;
  final endCheck = alcoholCheck(moment: ChecklistMoment.shiftEnd, id: 'c2');

  setUp(() {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    api = FakeShiftApi()..checklists = [endCheck];
    tracking = FakeTracking();
    store = SetupStore();
    now = DateTime(2026, 11, 30, 8);
    watch = null;
  });

  ShiftController make({SetupPayload setup = testSetup, String? busScreenDeviceId}) {
    final ask = watch;
    final c = ShiftController(
      askShiftOpen: ask == null ? null : () async => ask(),
      api: api, store: store, setup: setup, tracking: tracking, busScreenDeviceId: busScreenDeviceId, clock: () => now);
    addTearDown(c.dispose);
    return c;
  }

  Future<ShiftController> inShift({SetupPayload setup = testSetup}) async {
    final c = make(setup: setup);
    await c.init();
    await c.requestStart(bus2);
    await pumpEventQueue();
    return c;
  }

  test('session gone: the shift and the positions stay', () async {
    final c = await inShift();
    api.user = null;
    await c.checkShift();
    expect(c.phase, ShiftPhase.inShift);
    expect(c.shift?.id, shiftId);
    expect(tracking.running, isTrue);
  });

  test('session refused: the shift stays', () async {
    final c = await inShift();
    api.sessionRefused = true;
    await c.checkShift();
    expect(c.phase, ShiftPhase.inShift);
    expect(tracking.running, isTrue);
  });

  for (final refused in [false, true]) {
    test('app restart ${refused ? 'with a refused session' : 'without a session'}: back in the shift, sending', () async {
      await inShift();
      tracking.running = false;
      if (refused) {
        api.sessionRefused = true;
      } else {
        api.user = null;
      }
      final c = make();
      await c.init();
      expect(c.phase, ShiftPhase.inShift);
      expect(c.crewRole, CrewRole.driver);
      expect(tracking.running, isTrue);
    });
  }

  test('ending without a session: tracking stops, the end waits with its time', () async {
    final c = await inShift();
    api.user = null;
    await c.checkShift();
    now = DateTime(2026, 11, 30, 17);
    await c.endShift();
    expect(c.phase, ShiftPhase.signedOut, reason: 'now is the time to sign in');
    expect(tracking.running, isFalse);
    final waiting = (await c.outbox.items()).single;
    expect((waiting.kind, waiting.userId, waiting.shiftId, waiting.at), (OutboxKind.end, 'u1', shiftId, now));

    now = DateTime(2026, 11, 30, 18);
    await c.verifyCode('a@example.org', '123456');
    expect(api.endedAts, [DateTime(2026, 11, 30, 17)]);
    expect(c.phase, ShiftPhase.checkIn);
    expect(await c.outbox.items(), isEmpty);
  });

  test('a session taken again: no more talk of signing in', () async {
    final c = await inShift();
    api.sessionRefused = true;
    await c.checkShift();
    expect(c.signInNeeded, isTrue);
    api.sessionRefused = false;
    await c.checkShift();
    expect(c.signInNeeded, isFalse);
    expect(c.phase, ShiftPhase.inShift);
  });

  test('ended by the office meanwhile: tracking stops, then the sign-in with the notice', () async {
    var answer = ShiftWatchResult.unknown;
    watch = () => answer;
    final c = await inShift();
    api.user = null;
    await c.checkShift();
    expect(c.phase, ShiftPhase.inShift, reason: 'no clear answer: go on');
    answer = ShiftWatchResult.open;
    await c.checkShift();
    expect(tracking.running, isTrue);
    answer = ShiftWatchResult.ended;
    await c.checkShift();
    expect(c.phase, ShiftPhase.signedOut);
    expect(tracking.running, isFalse);
    expect(c.endedElsewhere?.id, shiftId);
    expect(c.endWaitsForSignIn, isFalse);
    expect(await c.outbox.items(), isEmpty);
  });

  test('signing in during the shift: back without it, and on in the same shift after it', () async {
    final c = await inShift();
    api.user = null;
    await c.checkShift();
    c.openSignIn();
    expect(c.phase, ShiftPhase.signedOut);
    expect(tracking.running, isTrue);
    c.backToShift();
    expect(c.phase, ShiftPhase.inShift);
    c.openSignIn();
    await c.verifyCode('a@example.org', '123456');
    expect(c.phase, ShiftPhase.inShift);
    expect(c.shift?.id, shiftId);
    expect(c.signInNeeded, isFalse);
    expect(tracking.running, isTrue);
    expect(api.ended, isEmpty);
  });

  test('a deliberate sign-out stays one, also after a restart', () async {
    final c = await inShift();
    await c.endShift();
    await c.signOut();
    final again = make();
    await again.init();
    expect(again.phase, ShiftPhase.signedOut);
    expect(again.shift, isNull);
    expect(tracking.running, isFalse);
    expect(again.endWaitsForSignIn, isFalse);
  });

  test('restart with an end that waits for the sign-in: said on the own phone, and on a shared one (vehicle-app#204)', () async {
    final c = await inShift();
    api.user = null;
    await c.checkShift();
    await c.endShift();
    expect(c.endWaitsForSignIn, isTrue);
    final own = make();
    await own.init();
    expect(own.phase, ShiftPhase.signedOut);
    expect(own.endWaitsForSignIn, isTrue);
    final shared = make(setup: testSetup.copyWith(phone: PhoneKind.shelf));
    await shared.init();
    expect(shared.endWaitsForSignIn, isTrue);
    // Also after someone else signed in and out again.
    api.user = 'u2';
    await shared.retry();
    await shared.signOut();
    expect(shared.endWaitsForSignIn, isTrue);
    // Not on a bus screen.
    final bus = make(setup: testSetup.copyWith(phone: PhoneKind.shelf), busScreenDeviceId: 'bps-1');
    await bus.init();
    expect(bus.endWaitsForSignIn, isFalse);
  });

  test('ending with a refused session: the sign-in says the end waits; when it works again, all goes on', () async {
    final c = await inShift();
    api.sessionRefused = true;
    await c.checkShift();
    await c.endShift();
    expect(c.phase, ShiftPhase.signedOut);
    expect(c.endWaitsForSignIn, isTrue);
    expect(tracking.running, isFalse);
    api.sessionRefused = false;
    await c.sendWaiting();
    expect(api.ended, [shiftId]);
    expect(c.phase, ShiftPhase.checkIn);
    expect(c.endWaitsForSignIn, isFalse);
  });

  test('another person cannot sign in over an open drive; after its end they can', () async {
    final c = await inShift();
    api.user = null;
    await c.checkShift();
    c.openSignIn();
    api.signInUser = 'u2';
    await expectLater(
      c.verifyCode('b@example.org', '123456'),
      throwsA(isA<ShiftApiException>().having((e) => e.error, 'error', ShiftApiError.otherPersonsShift)),
    );
    expect(api.user, isNull);
    expect(c.shift?.id, shiftId);
    expect(tracking.running, isTrue);
    c.backToShift();
    await c.endShift();
    await c.verifyCode('b@example.org', '123456');
    expect(c.phase, ShiftPhase.checkIn);
    expect(api.ended, isEmpty, reason: 'the first driver\'s end is not sent as someone else');
    expect(await c.outbox.items(), hasLength(1));
  });

  test('an old end that waits is no longer mentioned', () async {
    final c = await inShift();
    api.user = null;
    await c.checkShift();
    await c.endShift();
    now = now.add(const Duration(days: 8));
    final later = make();
    await later.init();
    expect(later.endWaitsForSignIn, isFalse);
  });

  test('restart without a session: the name for the end-of-drive check is there', () async {
    await inShift();
    api.user = null;
    final c = make();
    await c.init();
    expect(c.ownName, 'Aoki');
  });

  test('a checklist at the end, without a session: it waits with the end', () async {
    final c = await inShift();
    api.user = null;
    await c.checkShift();
    await c.submitEndChecklist(endCheck, const {}, shiftId: shiftId, vehicleId: 'v2');
    await c.endShift();
    expect([for (final i in await c.outbox.items()) i.kind], [OutboxKind.checklist, OutboxKind.end]);
    expect(tracking.running, isFalse);
  });
}
