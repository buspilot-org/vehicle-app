// Today's vehicle booking on the start screen (vehicle-app#114, server#156):
// the card, starting the drive on the booked vehicle, the optional trip log
// after the drive, and the booking kept on the phone for a load without a
// connection (only for the person it was loaded for).
import 'dart:async';
import 'dart:convert';

import 'package:buspilot_vehicle/src/setup/setup_store.dart';
import 'package:buspilot_vehicle/src/shift/booking_log_screen.dart';
import 'package:buspilot_vehicle/src/shift/shift_api.dart';
import 'package:buspilot_vehicle/src/shift/shift_controller.dart';
import 'package:buspilot_vehicle/src/shift/shift_home.dart';
import 'package:buspilot_vehicle/src/shift/shift_models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../helpers/ja_text.dart';
import '../helpers/localized_app.dart';
import '../helpers/shift_fakes.dart';

/// 2026-11-30 (Mon) 9:00: the booking below has started.
DateTime _now = DateTime(2026, 11, 30, 9);

VehicleBooking _booking({String id = 'b1', Vehicle vehicle = bus2, int startHour = 7, String purpose = 'Away game, Kobe'}) => VehicleBooking(
  id: id,
  startsAt: DateTime(2026, 11, 30, startHour, 30),
  endsAt: DateTime(2026, 11, 30, 18),
  purpose: purpose,
  vehicleId: vehicle.id,
  vehicleName: vehicle.name,
);

const _offline = ShiftApiException(ShiftApiError.network);

/// Bookings as the phone keeps them for [operator].
String _kept(List<VehicleBooking> list, {String operator = operatorId}) => jsonEncode({
  'operator': operator,
  'bookings': [for (final b in list) b.toKept()],
});

void main() {
  late FakeShiftApi api;
  late FakeTracking tracking;
  late ShiftController controller;

  setUp(() {
    _now = DateTime(2026, 11, 30, 9);
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    api = FakeShiftApi()..bookingList = [_booking()];
    tracking = FakeTracking();
  });

  ShiftController make() => ShiftController(api: api, store: SetupStore(), setup: testSetup, tracking: tracking, clock: () => _now);

  Future<void> pumpHome(WidgetTester tester, {Locale locale = const Locale('en')}) async {
    tester.view.physicalSize = const Size(1080, 4000);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    controller = make();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      localizedApp(
        ShiftHome(controller: controller, permissions: const GrantedPermissions()),
        locale: locale,
        branded: true,
      ),
    );
    await tester.pumpAndSettle();
  }

  group('controller', () {
    test("loads today's bookings and keeps them for this person", () async {
      final c = make();
      addTearDown(c.dispose);
      await c.init();
      expect(c.bookings.single.id, 'b1');
      expect(c.bookingsKept, isFalse);
      expect(await SetupStore().keptBookings('u1'), contains('"b1"'));
      expect(await SetupStore().keptBookings('u2'), isNull);
    });

    test('offline: the bookings from the last load stand in, shown as kept', () async {
      final first = make();
      await first.init();
      first.dispose();
      api.failNext = _offline;
      final c = make();
      addTearDown(c.dispose);
      await c.init();
      expect(c.loadError?.error, ShiftApiError.network);
      expect(c.bookings.single.purpose, 'Away game, Kobe');
      expect(c.bookingsKept, isTrue);
      expect(c.bookingToLog('v2'), isNull, reason: 'nothing to log from a kept booking');
    });

    test('the bookings cannot be read, the rest can: the check-in loads with the kept ones', () async {
      final first = make();
      await first.init();
      first.dispose();
      api.bookingsError = _offline;
      final c = make();
      addTearDown(c.dispose);
      await c.init();
      expect(c.loadError, isNull);
      expect(c.phase, ShiftPhase.checkIn);
      expect(c.vehicles, isNotEmpty);
      expect(c.bookingsKept, isTrue);
    });

    test("never another person's: a shared phone shows the next one nothing kept", () async {
      await SetupStore().setKeptBookings('u1', _kept([_booking()]));
      api
        ..user = 'u2'
        ..failNext = _offline;
      final c = make();
      addTearDown(c.dispose);
      await c.init();
      expect(c.bookings, isEmpty);
    });

    test('sign-out, not staff and a lost session forget the kept bookings', () async {
      final c = make();
      addTearDown(c.dispose);
      await c.init();
      await c.signOut();
      expect(c.bookings, isEmpty);
      expect(await SetupStore().keptBookings('u1'), isNull);

      api.user = 'u1';
      await c.retry();
      expect(await SetupStore().keptBookings('u1'), isNotNull);
      api.role = null;
      await c.retry();
      expect(c.phase, ShiftPhase.notStaff);
      expect(await SetupStore().keptBookings('u1'), isNull);

      api.role = StaffRole.driver;
      await c.retry();
      api.failNext = const ShiftApiException(ShiftApiError.signedOut);
      await c.retry();
      expect(c.bookings, isEmpty);
      expect(await SetupStore().keptBookings('u1'), isNull);
    });

    test('kept for another operator (the phone was set up again): not shown', () async {
      await SetupStore().setKeptBookings('u1', _kept([_booking()], operator: 'another-operator'));
      api.failNext = _offline;
      final c = make();
      addTearDown(c.dispose);
      await c.init();
      expect(c.bookings, isEmpty);
    });

    test('a sign-out while the bookings load: nothing kept or shown afterwards', () async {
      final c = make();
      addTearDown(c.dispose);
      final gate = api.bookingsGate = Completer<void>();
      final loading = c.init();
      await pumpEventQueue();
      final signingOut = c.signOut();
      gate.complete();
      await loading;
      await signingOut;
      expect(c.bookings, isEmpty);
      expect(await SetupStore().keptBookings('u1'), isNull);
    });

    test('a booking over several days is on each of them', () {
      final b = VehicleBooking(
        id: 'b2',
        startsAt: DateTime(2026, 11, 29, 8),
        endsAt: DateTime(2026, 12, 1, 12),
        purpose: 'Training camp',
        vehicleId: 'v2',
        vehicleName: 'Bus 2',
      );
      expect(b.isOn(DateTime(2026, 11, 30, 23, 59)), isTrue);
      expect(b.isOn(DateTime(2026, 12, 1, 0, 1)), isTrue);
      expect(b.isOn(DateTime(2026, 12, 2, 9)), isFalse);
      expect(b.isOn(DateTime(2026, 11, 28, 23)), isFalse);
    });

    test('two bookings of one bus: the later one that has started gets the log', () async {
      _now = DateTime(2026, 11, 30, 18, 30);
      api.bookingList = [
        VehicleBooking(
          id: 'am',
          startsAt: DateTime(2026, 11, 30, 7, 30),
          endsAt: DateTime(2026, 11, 30, 10),
          purpose: 'Morning',
          vehicleId: 'v2',
          vehicleName: 'Bus 2',
        ),
        VehicleBooking(
          id: 'pm',
          startsAt: DateTime(2026, 11, 30, 13),
          endsAt: DateTime(2026, 11, 30, 18),
          purpose: 'Afternoon',
          vehicleId: 'v2',
          vehicleName: 'Bus 2',
        ),
      ];
      final c = make();
      addTearDown(c.dispose);
      await c.init();
      expect(c.bookingToLog('v2')?.id, 'pm');
    });

    test('a kept booking of another day is not shown', () async {
      final first = make();
      await first.init();
      first.dispose();
      _now = DateTime(2026, 12, 1, 9);
      api.failNext = _offline;
      final c = make();
      addTearDown(c.dispose);
      await c.init();
      expect(c.bookings, isEmpty);
    });

    test('a refresh that fails keeps the bookings just loaded', () async {
      final c = make();
      addTearDown(c.dispose);
      await c.init();
      api.bookingsError = _offline;
      await c.refreshCheckIn();
      expect(c.bookings.single.id, 'b1');
      expect(c.bookingsKept, isFalse);
    });

    test('ending a drive on the booked vehicle offers the trip log once; another vehicle does not', () async {
      final c = make();
      addTearDown(c.dispose);
      await c.init();
      await c.requestStart(bus2);
      await c.endShift();
      expect(c.logPending, isTrue);
      expect(c.takeLogPending()?.id, 'b1');
      expect(c.takeLogPending(), isNull);

      await c.requestStart(bus1);
      await c.endShift();
      expect(c.logPending, isFalse);
    });

    test('no trip log offered before the booking starts, or once it has one', () async {
      api.bookingList = [_booking(startHour: 10)];
      final c = make();
      addTearDown(c.dispose);
      await c.init();
      expect(c.bookingToLog('v2'), isNull);
      api.bookingList = [_booking().withLog(km: 12, at: _now)];
      await c.retry();
      expect(c.bookingToLog('v2'), isNull);
    });

    test('saving the trip log calls the server and shows it as logged', () async {
      final c = make();
      addTearDown(c.dispose);
      await c.init();
      await c.logBooking(c.bookings.single, km: 42.5, fuelLitres: null, notes: '  left mirror scratched ');
      expect(api.logs.single, ('b1', 42.5, null, 'left mirror scratched'));
      expect(c.bookings.single.logged, isTrue);
      expect(c.bookings.single.logKm, 42.5);
    });
  });

  group('kept form', () {
    test('a booking survives being kept on the phone, without its trip log', () {
      final b = _booking().withLog(km: 3, notes: 'x', at: _now);
      final back = VehicleBooking.fromJson(jsonDecode(jsonEncode(b.toKept())) as Map<String, dynamic>)!;
      expect(back.id, 'b1');
      expect(back.startsAt, b.startsAt);
      expect(back.endsAt, b.endsAt);
      expect(back.vehicleId, 'v2');
      expect(back.vehicleName, 'Bus 2');
      expect(back.purpose, 'Away game, Kobe');
      expect(back.logged, isFalse);
    });

    test('a server row with the vehicle embedded', () {
      final b = VehicleBooking.fromJson({
        'id': 'b9',
        'starts_at': '2026-11-29T22:30:00+00:00',
        'ends_at': '2026-11-30T09:00:00+00:00',
        'purpose': 'アウェイ戦（神戸）',
        'vehicle_id': 'v2',
        'log_km': 12.5,
        'log_fuel_litres': '30',
        'log_notes': null,
        'logged_at': '2026-11-30T09:10:00+00:00',
        'vehicle': {'id': 'v2', 'name': '2号車'},
      })!;
      expect(b.vehicleName, '2号車');
      expect(b.logKm, 12.5);
      expect(b.logFuelLitres, 30);
      expect(b.logged, isTrue);
    });
  });

  group('log numbers', () {
    test('digits with at most one decimal, full-width and comma too', () {
      expect(parseLogNumber('42'), 42);
      expect(parseLogNumber(' 42.5 '), 42.5);
      expect(parseLogNumber('４２．５'), 42.5);
      expect(parseLogNumber('42,5'), 42.5);
      expect(parseLogNumber('42.55'), isNull);
      expect(parseLogNumber('-1'), isNull);
      expect(parseLogNumber(''), isNull);
      expect(parseLogNumber('abc'), isNull);
    });
  });

  group('start screen', () {
    testWidgets("today's booking in Japanese, and the drive starts on that vehicle", (tester) async {
      api.vehicleList = [bus1, bus2];
      api.bookingList = [_booking(purpose: 'アウェイ戦（神戸）')];
      await pumpHome(tester, locale: const Locale('ja'));
      expect(findText('本日の予約'), findsOneWidget);
      expect(findText('7:30–18:00'), findsOneWidget);
      expect(findText('アウェイ戦（神戸）'), findsOneWidget);
      // The other vehicle is still there to pick instead.
      expect(findText('別の車両'), findsOneWidget);
      expect(findText('Bus 1'), findsOneWidget);
      await tester.tap(findText('Bus 2で運行を始める'));
      await tester.pumpAndSettle();
      expect(api.startCalls.single.vehicleId, 'v2');
      expect(api.startCalls.single.plannedShiftId, isNull);
    });

    testWidgets('the driver can still pick another vehicle', (tester) async {
      await pumpHome(tester);
      await tester.tap(findText('Bus 1'));
      await tester.pumpAndSettle();
      expect(api.startCalls.single.vehicleId, 'v1');
    });

    testWidgets('a booked vehicle the person may not drive: a calm line, no start button', (tester) async {
      api.vehicleList = [bus1];
      await pumpHome(tester);
      expect(findText('Bus 2'), findsOneWidget);
      expect(findTextContaining('not on your list yet'), findsOneWidget);
      expect(findText('Start the drive on Bus 2'), findsNothing);
    });

    testWidgets('no countdown or hurry: only the time span and the purpose', (tester) async {
      api.bookingList = [_booking(startHour: 10)];
      await pumpHome(tester);
      expect(findText("Today's booking"), findsOneWidget);
      expect(findText('10:30 AM–6:00 PM'), findsOneWidget);
      expect(findTextContaining(RegExp(r'\bin \d|minutes?|hurry|late', caseSensitive: false)), findsNothing);
      // Not started yet: no trip log.
      expect(findTextContaining('After the trip'), findsNothing);
    });

    testWidgets('after the drive: the trip log opens once, and saves', (tester) async {
      await pumpHome(tester);
      await tester.tap(findText('Start the drive on Bus 2'));
      await tester.pumpAndSettle();
      await tester.tap(findText('End the drive'));
      await tester.pumpAndSettle();
      await tester.tap(findWidgetWithText(FilledButton, 'End the drive'));
      await tester.pumpAndSettle();
      expect(find.byType(BookingLogScreen), findsOneWidget);
      expect(findText('All of this is optional. Fill in only what you know.'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('booking-log-km')), '42.5');
      await tester.enterText(find.byKey(const Key('booking-log-fuel')), '30');
      await tester.enterText(find.byKey(const Key('booking-log-notes')), 'left mirror scratched');
      await tester.tap(findText('Save record'));
      await tester.pumpAndSettle();
      expect(api.logs.single, ('b1', 42.5, 30.0, 'left mirror scratched'));
      expect(find.byType(BookingLogScreen), findsNothing);
      expect(findText('Recorded after the trip'), findsOneWidget);
    });

    testWidgets('the trip log can be skipped, and added later from the card', (tester) async {
      await pumpHome(tester);
      await tester.tap(findText('Start the drive on Bus 2'));
      await tester.pumpAndSettle();
      await tester.tap(findText('End the drive'));
      await tester.pumpAndSettle();
      await tester.tap(findWidgetWithText(FilledButton, 'End the drive'));
      await tester.pumpAndSettle();
      await tester.tap(findText('Not now'));
      await tester.pumpAndSettle();
      expect(api.logs, isEmpty);
      expect(find.byType(BookingLogScreen), findsNothing);
      await tester.tap(findText('After the trip: add a record (optional)'));
      await tester.pumpAndSettle();
      expect(find.byType(BookingLogScreen), findsOneWidget);
    });

    testWidgets('a wrong number is pointed out; nothing is sent', (tester) async {
      await pumpHome(tester);
      await tester.tap(findText('After the trip: add a record (optional)'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('booking-log-km')), '1.25');
      await tester.tap(findText('Save record'));
      await tester.pumpAndSettle();
      expect(findTextContaining('at most one decimal'), findsOneWidget);
      expect(api.logs, isEmpty);
    });

    testWidgets('the server refuses the log: a plain message, the screen stays', (tester) async {
      api.logError = const ShiftApiException(ShiftApiError.refused, 'the booking is cancelled');
      await pumpHome(tester);
      await tester.tap(findText('After the trip: add a record (optional)'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('booking-log-km')), '10');
      await tester.tap(findText('Save record'));
      await tester.pumpAndSettle();
      expect(findTextContaining('cannot get a record yet'), findsOneWidget);
      expect(find.byType(BookingLogScreen), findsOneWidget);
    });

    testWidgets('a booking that is over: no start button, the log still', (tester) async {
      _now = DateTime(2026, 11, 30, 19);
      await pumpHome(tester);
      expect(findText('Bus 2'), findsNWidgets(2), reason: 'the card, and the vehicle under the other vehicles');
      expect(findText('Start the drive on Bus 2'), findsNothing);
      expect(findText('After the trip: add a record (optional)'), findsOneWidget);
    });

    testWidgets('a multi-day booking shows its dates', (tester) async {
      api.bookingList = [
        VehicleBooking(
          id: 'b2',
          startsAt: DateTime(2026, 11, 29, 8),
          endsAt: DateTime(2026, 12, 1, 12),
          purpose: 'Training camp',
          vehicleId: 'v2',
          vehicleName: 'Bus 2',
        ),
      ];
      await pumpHome(tester);
      expect(findText('11/29 8:00 AM–12/1 12:00 PM'), findsOneWidget);
    });

    testWidgets('notes the server would find too long: said plainly, nothing sent', (tester) async {
      await pumpHome(tester);
      await tester.tap(findText('After the trip: add a record (optional)'));
      await tester.pumpAndSettle();
      // 500 characters on screen, 2500 code points.
      await tester.enterText(find.byKey(const Key('booking-log-notes')), '👨‍👩‍👧' * 500);
      await tester.tap(findText('Save record'));
      await tester.pumpAndSettle();
      expect(findText('The notes are too long. Please shorten them a little.'), findsOneWidget);
      expect(api.logs, isEmpty);
    });

    testWidgets('offline: the kept booking is shown, without buttons', (tester) async {
      await SetupStore().setKeptBookings('u1', _kept([_booking()]));
      api.failNext = _offline;
      await pumpHome(tester);
      expect(findText('Bus 2'), findsOneWidget);
      expect(findText('Last loaded on this device; it may have changed since.'), findsOneWidget);
      expect(findText('Start the drive on Bus 2'), findsNothing);
      expect(findTextContaining('After the trip'), findsNothing);
    });
  });
}
