import 'package:buspilot_vehicle/src/setup/setup_store.dart';
import 'package:buspilot_vehicle/src/shift/shift_api.dart';
import 'package:buspilot_vehicle/src/shift/shift_controller.dart';
import 'package:buspilot_vehicle/src/shift/shift_models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../helpers/shift_fakes.dart';

/// The mark that a person opened the operator themself (vehicle-app#203):
/// the office can make a staff card only after it.
void main() {
  late FakeShiftApi api;

  setUp(() {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    api = FakeShiftApi();
  });

  ShiftController make({String? busScreenDeviceId}) =>
      ShiftController(api: api, store: SetupStore(), setup: testSetup, tracking: FakeTracking(), busScreenDeviceId: busScreenDeviceId);

  test('after every sign-in, once', () async {
    api.user = null;
    final c = make();
    await c.init();
    expect(api.ownSignIns, isEmpty);
    await c.verifyCode('a@example.org', '123456');
    await c.retry();
    expect(api.ownSignIns, ['u1 $operatorId']);
    await c.signOut();
    await c.verifyCode('a@example.org', '123456');
    expect(api.ownSignIns, hasLength(2));
  });

  test('also for someone who is still signed in when the app starts', () async {
    await make().init();
    expect(api.ownSignIns, ['u1 $operatorId']);
  });

  test('without signal it is tried again at the next load and never in the way', () async {
    api.markOwnSignInError = const ShiftApiException(ShiftApiError.network);
    final c = make();
    await c.init();
    expect(c.phase, ShiftPhase.checkIn);
    expect(c.loadError, isNull);
    await c.retry();
    await c.retry();
    expect(api.ownSignIns, hasLength(2));
  });

  test('without signal it is also tried again when the check-in is refreshed, and only until it worked', () async {
    api.markOwnSignInError = const ShiftApiException(ShiftApiError.network);
    final c = make();
    await c.init();
    await c.refreshCheckIn();
    await c.refreshCheckIn();
    expect(api.ownSignIns, hasLength(2));
  });

  test('a server without it is not asked again and again', () async {
    api.markOwnSignInError = const ShiftApiException(ShiftApiError.other);
    final c = make();
    await c.init();
    await c.retry();
    expect(c.phase, ShiftPhase.checkIn);
    expect(api.ownSignIns, hasLength(1));
  });

  test('not for people who are not staff here, nor on a bus screen', () async {
    api.role = null;
    await make().init();
    api.role = StaffRole.driver;
    await make(busScreenDeviceId: 'bps-1').init();
    expect(api.ownSignIns, isEmpty);
  });
}
