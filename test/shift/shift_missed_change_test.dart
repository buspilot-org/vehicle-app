import 'dart:async';

import 'package:buspilot_vehicle/src/setup/setup_store.dart';
import 'package:buspilot_vehicle/src/shift/shift_api.dart';
import 'package:buspilot_vehicle/src/shift/shift_controller.dart';
import 'package:buspilot_vehicle/src/shift/shift_models.dart';
import 'package:buspilot_vehicle/src/shift/shift_stream.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../helpers/shift_fakes.dart';
import 'shift_poll_test.dart' show FakeShiftStream;

class _SlowApi extends FakeShiftApi {
  Completer<void>? gate;

  @override
  Future<String> endTripEarly(String tripInstanceId, {String? reason}) async {
    await gate?.future;
    return super.endTripEarly(tripInstanceId, reason: reason);
  }
}

/// The stream says "changed" while the shift is read or an action runs, for
/// example two assistants joining one after the other (server#35).
void main() {
  late _SlowApi api;
  late FakeShiftStream stream;
  late ShiftController c;
  var disposed = false;

  setUp(() async {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    api = _SlowApi()..open = MyShift(testShift(), CrewRole.driver);
    api.shifts[shiftId] = api.open!.shift;
    api.crew[shiftId] = CrewRole.driver;
    stream = FakeShiftStream();
    disposed = false;
    c = ShiftController(api: api, store: SetupStore(), setup: testSetup, tracking: FakeTracking(), stream: stream);
    addTearDown(() {
      if (!disposed) c.dispose();
    });
    await c.init();
    await pumpEventQueue();
  });

  Future<void> settle() => pumpEventQueue(times: 200);
  void changed() => stream.say(ShiftStreamEvent.changed, live: true);

  test('during a read: one more read, no loop', () async {
    final before = api.shiftChecks;
    api.duringShiftCall = () async {
      changed();
      changed();
    };
    await c.checkShift();
    await settle();
    expect(api.shiftChecks - before, 2);
  });

  test('during an action: read after it, once', () async {
    final gate = api.gate = Completer<void>();
    final action = c.endTripEarly('t');
    final before = api.shiftChecks;
    changed();
    await settle();
    expect(api.shiftChecks, before);
    gate.complete();
    await action;
    await settle();
    expect(api.shiftChecks - before, 1);
    await c.endTripEarly('t');
    await settle();
    expect(api.shiftChecks - before, 1);
  });

  test('the app went to the background meanwhile: read when it comes back', () async {
    final gate = api.gate = Completer<void>();
    final action = c.endTripEarly('t');
    final before = api.shiftChecks;
    changed();
    c.pause();
    gate.complete();
    await action;
    await settle();
    expect(api.shiftChecks, before);
    c.resume();
    await settle();
    expect(api.shiftChecks - before, 1);
  });

  test('disposed meanwhile: no read', () async {
    final gate = api.gate = Completer<void>();
    final action = c.endTripEarly('t');
    final before = api.shiftChecks;
    changed();
    c.dispose();
    disposed = true;
    gate.complete();
    await action;
    await settle();
    expect(api.shiftChecks, before);
  });
}
