import 'dart:async';

import 'package:buspilot_vehicle/src/setup/setup_payload.dart';
import 'package:buspilot_vehicle/src/setup/setup_store.dart';
import 'package:buspilot_vehicle/src/shift/shift_controller.dart';
import 'package:buspilot_vehicle/src/shift/shift_home.dart';
import 'package:buspilot_vehicle/src/shift/shift_outbox.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../helpers/localized_app.dart';
import '../helpers/shift_fakes.dart';

/// A shared phone signs out when no shift starts within 15 minutes after the
/// sign-in (vehicle-app#204), but not while a shift end waits to be sent.
void main() {
  late FakeShiftApi api;
  late SetupStore store;
  late DateTime now;

  setUp(() {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    api = FakeShiftApi()..user = null;
    store = SetupStore();
    now = DateTime.now();
  });

  ShiftController make({PhoneKind phone = PhoneKind.shelf, String? bus}) =>
      ShiftController(api: api, store: store, setup: testSetup.copyWith(phone: phone), tracking: FakeTracking(), clock: () => now, busScreenDeviceId: bus, outbox: ShiftOutbox(null, () => now));

  Future<void> pass(WidgetTester tester, Duration d) async {
    now = now.add(d);
    await tester.pump(d);
    await tester.pump();
    await tester.pump();
  }

  Future<ShiftController> signedIn(WidgetTester tester, {PhoneKind phone = PhoneKind.shelf, String? bus}) async {
    final c = make(phone: phone, bus: bus);
    await c.init();
    await c.verifyCode('a@example.org', '123456');
    expect(c.phase, ShiftPhase.checkIn);
    return c;
  }

  testWidgets('after 15 minutes without a shift, not before', (tester) async {
    final c = await signedIn(tester);
    await pass(tester, const Duration(minutes: 14, seconds: 50));
    expect(c.phase, ShiftPhase.checkIn);
    await pass(tester, const Duration(seconds: 10));
    expect(c.phase, ShiftPhase.signedOut);
    expect(api.user, isNull);
    expect(c.signedOutIdle, isTrue);
    await c.verifyCode('a@example.org', '123456');
    expect(c.signedOutIdle, isFalse);
    c.dispose();
  });

  testWidgets('not on a personal phone or a bus screen, nor during a shift', (tester) async {
    final own = await signedIn(tester, phone: PhoneKind.personal);
    await pass(tester, const Duration(hours: 1));
    expect(own.phase, ShiftPhase.checkIn);
    own.dispose();
    final bus = await signedIn(tester, bus: 'bps-1');
    await pass(tester, const Duration(hours: 1));
    expect(bus.phase, ShiftPhase.checkIn);
    bus.dispose();
    final c = await signedIn(tester);
    await c.requestStart(bus1);
    await pass(tester, const Duration(hours: 1));
    expect(c.phase, ShiftPhase.inShift);
    c.dispose();
  });

  testWidgets('the session ended at the check-in (card cancelled): the start screen, nothing of the driver stays', (tester) async {
    final c = await signedIn(tester);
    api.user = null;
    c
      ..pause()
      ..resume();
    await pass(tester, Duration.zero);
    expect(c.phase, ShiftPhase.signedOut);
    expect(c.staff, isNull);
    await c.verifyCode('a@example.org', '123456');
    expect(c.phase, ShiftPhase.checkIn);
    api.user = null;
    await pass(tester, const Duration(minutes: 15));
    expect(c.phase, ShiftPhase.signedOut);
    c.dispose();
  });

  testWidgets('two sign-outs at once are one: the next sign-in stays', (tester) async {
    final c = await signedIn(tester);
    final first = c.signOut();
    expect(identical(c.signOut(), first), isTrue);
    await first;
    await c.verifyCode('a@example.org', '123456');
    await pass(tester, const Duration(seconds: 6));
    expect(c.phase, ShiftPhase.checkIn);
    await c.signOut();
    expect(c.phase, ShiftPhase.signedOut);
    c.dispose();
  });

  testWidgets('changed to a shared phone: counts from then', (tester) async {
    final c = await signedIn(tester, phone: PhoneKind.personal);
    await pass(tester, const Duration(hours: 1));
    c.setup = c.setup.copyWith(phone: PhoneKind.shelf);
    await c.phoneKindChanged();
    expect(c.phase, ShiftPhase.checkIn);
    await pass(tester, const Duration(minutes: 15));
    expect(c.phase, ShiftPhase.signedOut);
    c.dispose();
  });

  testWidgets('the 15 minutes end while a shift is being started: it starts', (tester) async {
    final c = await signedIn(tester);
    await pass(tester, const Duration(minutes: 14, seconds: 55));
    api.startGate = Completer();
    final start = c.requestStart(bus1);
    await pass(tester, const Duration(seconds: 10));
    expect(api.user, isNotNull);
    api.startGate!.complete();
    await start;
    await pass(tester, const Duration(minutes: 1));
    expect(c.phase, ShiftPhase.inShift);
    c.dispose();
  });

  testWidgets('the app comes back later, or starts again: signed out at once', (tester) async {
    final c = await signedIn(tester);
    c.pause();
    // The timers rested with the app.
    now = now.add(const Duration(minutes: 20));
    c.resume();
    await tester.pump();
    await tester.pump();
    expect(c.phase, ShiftPhase.signedOut);
    c.dispose();

    final d = await signedIn(tester);
    d.dispose();
    now = now.add(const Duration(minutes: 20));
    api.calls.clear();
    final e = make();
    await e.init();
    expect(e.phase, ShiftPhase.signedOut);
    expect(e.signedOutIdle, isTrue);
    e.dispose();
  });

  testWidgets('a restart within the 15 minutes does not start them again', (tester) async {
    (await signedIn(tester)).dispose();
    now = now.add(const Duration(minutes: 10));
    final c = make();
    await c.init();
    expect(c.phase, ShiftPhase.checkIn);
    await pass(tester, const Duration(minutes: 5));
    expect(c.phase, ShiftPhase.signedOut);
    c.dispose();
  });

  testWidgets('also without signal', (tester) async {
    final c = await signedIn(tester);
    api.offline = true;
    await pass(tester, const Duration(minutes: 15));
    expect(c.phase, ShiftPhase.signedOut);
    c.dispose();
  });

  testWidgets('not while a shift end waits; after it is sent', (tester) async {
    final c = await signedIn(tester);
    await c.requestStart(bus1);
    api.offline = true;
    await c.endShift();
    expect(c.endWaiting, isTrue);
    await pass(tester, const Duration(hours: 1));
    expect(api.user, 'u1');
    expect(c.phase, ShiftPhase.checkIn);
    api.offline = false;
    await c.sendWaiting();
    expect(api.ended, isNotEmpty);
    expect(c.phase, ShiftPhase.signedOut);
    expect(c.endWaitsForSignIn, isFalse);
    c.dispose();
  });

  testWidgets('not in the middle of the checks before the drive, for 30 minutes at most', (tester) async {
    final c = await signedIn(tester);
    c.startInProgress = true;
    await pass(tester, const Duration(minutes: 20));
    expect(c.phase, ShiftPhase.checkIn);
    for (var i = 0; i < 21; i++) {
      await pass(tester, const Duration(seconds: 30));
    }
    expect(c.phase, ShiftPhase.signedOut);
    c.dispose();
  });

  testWidgets('what the person had open closes, and the start screen says why', (tester) async {
    final c = make();
    await tester.pumpWidget(localizedApp(ShiftHome(controller: c, permissions: const GrantedPermissions()), branded: true));
    await tester.pumpAndSettle();
    await c.verifyCode('a@example.org', '123456');
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.badge_outlined));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    await pass(tester, const Duration(minutes: 15));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.byKey(const Key('signed-out-idle')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    c.dispose();
  });
}
