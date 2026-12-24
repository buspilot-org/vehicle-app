import 'package:buspilot_vehicle/src/setup/setup_payload.dart';
import 'package:buspilot_vehicle/src/setup/setup_store.dart';
import 'package:buspilot_vehicle/src/shift/shift_api.dart';
import 'package:buspilot_vehicle/src/shift/shift_controller.dart';
import 'package:buspilot_vehicle/src/shift/shift_outbox.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../helpers/shift_fakes.dart';

/// A note to the office with and without signal (vehicle-app#215).
void main() {
  late FakeShiftApi api;
  late DateTime now;
  late ShiftController c;

  setUp(() async {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    api = FakeShiftApi();
    now = DateTime(2026, 11, 30, 8);
    c = ShiftController(api: api, store: SetupStore(), setup: testSetup, tracking: FakeTracking(), clock: () => now);
    await c.init();
    await c.requestStart(bus2);
    await Future<void>.delayed(Duration.zero);
  });
  tearDown(() => c.dispose());

  test('with signal it is there at once, and nothing stays on the phone', () async {
    expect(await c.sendNote(shiftId, 'hello'), isTrue);
    expect(api.notes.values.single, (shiftId: shiftId, body: 'hello', writtenAt: now));
    expect(await c.waitingNotes(shiftId), isEmpty);
    expect(c.noteWaiting, isFalse);
  });

  test('without signal it waits, then goes out once with the time it was written', () async {
    final written = now;
    api.offline = true;
    expect(await c.sendNote(shiftId, 'later'), isFalse);
    expect(c.noteWaiting, isTrue);
    expect((await c.waitingNotes(shiftId)).single.body, 'later');
    // Not told as a shift end that waits.
    expect(c.endWaiting, isFalse);
    api.offline = false;
    now = now.add(const Duration(minutes: 30));
    c.resume();
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(api.notes.values.single.writtenAt, written);
    expect(c.noteWaiting, isFalse);
  });

  test('an answer lost on the way: sent again with the same ID', () async {
    api.loseNextReply = true;
    expect(await c.sendNote(shiftId, 'once'), isFalse);
    c.resume();
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(api.notes, hasLength(1));
    expect(c.noteWaiting, isFalse);
  });

  test('refused while the text is on the screen: said there, nothing queued', () async {
    api.noteError = const ShiftApiException(ShiftApiError.limitReached);
    await expectLater(c.sendNote(shiftId, 'no'), throwsA(isA<ShiftApiException>()));
    expect(c.noteWaiting, isFalse);
    expect(c.noteUndelivered, isFalse);
  });

  test('refused later: told until closed; the text does not stay on the phone', () async {
    api.offline = true;
    await c.sendNote(shiftId, 'a secret');
    api
      ..offline = false
      ..noteError = const ShiftApiException(ShiftApiError.other);
    // "other" may be passing; a refusal is final.
    api.noteError = const ShiftApiException(ShiftApiError.notAllowed);
    c.resume();
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(c.noteUndelivered, isTrue);
    expect(c.endCheckUndelivered, isFalse);
    final all = await SharedPreferencesAsync().getAll();
    expect(all.values.join(), isNot(contains('a secret')));
    await c.dismissUndeliveredNote();
    expect(c.noteUndelivered, isFalse);
  });

  test('the server is too busy for a note: the shift end goes out all the same', () async {
    api.offline = true;
    await c.sendNote(shiftId, 'x');
    api
      ..offline = false
      ..noteError = const ShiftApiException(ShiftApiError.serverBusy);
    await c.endShift();
    expect(api.endShiftTries, 1);
    expect(c.endWaiting, isFalse);
    expect(c.noteWaiting, isTrue);
    api.noteError = null;
    await c.sendWaiting();
    expect(c.noteWaiting, isFalse);
    expect(api.notes, hasLength(1));
  });

  test('a shared phone signs out after the shift, also when only a note waits', () async {
    final s = ShiftController(
      api: api, store: SetupStore(), setup: testSetup.copyWith(phone: PhoneKind.shelf), tracking: FakeTracking(), clock: () => now,
    );
    addTearDown(s.dispose);
    await s.init();
    api.offline = true;
    await s.sendNote(shiftId, 'x');
    api
      ..offline = false
      ..noteError = const ShiftApiException(ShiftApiError.serverBusy);
    await s.endShift();
    expect(s.phase, ShiftPhase.signedOut);
    expect(s.noteWaitsForSignIn, isTrue);
  });

  test('refused after its page had closed: said on the shift screen', () async {
    await c.noteRefused(api.user);
    expect(c.noteUndelivered, isTrue);
  });

  test('a note of someone who never comes back goes after 7 days, whoever is signed in', () async {
    final o = ShiftOutbox(null, () => now);
    await o.add(OutboxItem(kind: OutboxKind.note, userId: 'gone', shiftId: 's', clientId: 'c', at: now, text: 'a secret'));
    expect(await o.anyNoteWaits(), isTrue);
    now = now.add(const Duration(days: 8));
    expect(await o.anyNoteWaits(), isFalse);
    await c.retry();
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect((await SharedPreferencesAsync().getAll()).values.join(), isNot(contains('a secret')));
  });

  test('signed out with a note waiting: the sign-in screen says so, without a name', () async {
    api.offline = true;
    await c.sendNote(shiftId, 'x');
    await c.signOut();
    expect(c.noteWaitsForSignIn, isTrue);
    expect(c.endWaitsForSignIn, isFalse);
  });

  test('kept in the queue as JSON; one without a text is dropped', () {
    final item = OutboxItem(kind: OutboxKind.note, userId: 'u', shiftId: 's', clientId: 'c', at: now, text: 'x');
    expect(OutboxItem.fromJson(item.toJson())!.text, 'x');
    expect(OutboxItem.fromJson({...item.toJson()}..remove('text')), isNull);
  });
}
