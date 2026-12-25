import 'package:buspilot_vehicle/src/check/system_check.dart';
import 'package:buspilot_vehicle/src/check/system_check_screen.dart';
import 'package:buspilot_vehicle/src/l10n/l10n.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/localized_app.dart';
import '../helpers/ja_text.dart';

/// Engine answers in order; the last one repeats. `null` = no connection;
/// an [Object] is thrown as it is.
class FakeCheckApi implements SystemCheckApi {
  FakeCheckApi(this.answers);

  List<Object?> answers;
  int asked = 0;
  final List<(String, Map<String, Object?>)> saved = [];
  bool failSave = false;

  @override
  Future<EngineCheck> engineCheck(String vehicleId, String language) async {
    final a = answers[asked < answers.length ? asked : answers.length - 1];
    asked++;
    if (a == null) throw const EngineCheckException(null);
    if (a is EngineCheck) return a;
    throw a;
  }

  @override
  Future<void> recordResult(String shiftId, Map<String, Object?> result) async {
    if (failSave) throw Exception('offline');
    saved.add((shiftId, result));
  }
}

class FakePhone implements PhoneChecks {
  FakePhone({this.status_ = const PhoneStatus(locationOk: true, backgroundOk: true, batteryLevel: 80), this.sendOk = true});

  PhoneStatus status_;
  bool sendOk;
  int sent = 0;

  @override
  Future<PhoneStatus> status() async => status_;

  @override
  Future<bool> sendTestPosition() async {
    sent++;
    return sendOk;
  }
}

final _t0 = DateTime.utc(2026, 12, 1, 22, 30);

EngineCheck engine({
  String position = 'received',
  String? from = 'this_shift',
  DateTime? receivedAt,
  int? ageS = 0,
  String trip = 'due',
  String? reason,
  String riders = 'visible',
}) => EngineCheck(
  followed: true,
  positionStatus: position,
  positionFrom: from,
  receivedAt: receivedAt ?? _t0,
  ageS: ageS,
  tripStatus: trip,
  tripReason: reason,
  tripName: '朝便A',
  tripStartsAt: DateTime(2026, 12, 2, 7, 40),
  ridersStatus: riders,
);

SystemCheckRunner runner(FakeCheckApi api, FakePhone phone, {bool tracks = true}) => SystemCheckRunner(
  api: api,
  phone: phone,
  vehicleId: 'v1',
  shiftId: 's1',
  tracksShift: tracks,
  language: 'ja',
  clock: () => _t0,
  pollInterval: Duration.zero,
  receiveTimeout: Duration.zero,
);

Map<CheckItem, CheckState> states(SystemCheckRunner r) => {for (final row in r.rows) row.item: row.state};

void main() {
  group('engine answer', () {
    test('parses the codes; names in the phone language, then Japanese', () {
      final e = EngineCheck.fromJson({
        'v': 1,
        'vehicle': {
          'followed': true,
          'position': {'status': 'received', 'from': 'this_shift', 'receivedAt': '2026-12-01T22:30:00.000Z'},
          'trip': {'status': 'later', 'reason': null, 'kind': 'scheduled', 'routeShortName': null, 'routeName': {'ja': '朝便A', 'en': 'Morning A'}, 'startsAt': '2026-12-01T22:40:00.000Z'},
          'riders': {'status': 'visible'},
        },
      }, 'en');
      expect(e.positionStatus, 'received');
      expect(e.positionFrom, 'this_shift');
      expect(e.tripStatus, 'later');
      expect(e.tripName, 'Morning A');
      expect(e.tripStartsAt, DateTime.utc(2026, 12, 1, 22, 40).toLocal());
      expect(e.ridersStatus, 'visible');
    });

    test('a live trip shows its title; a short route name wins over the long one', () {
      expect(EngineCheck.fromJson({'vehicle': {'trip': {'kind': 'live', 'title': {'ja': '遠足'}}}}, 'en').tripName, '遠足');
      expect(EngineCheck.fromJson({'vehicle': {'trip': {'routeShortName': 'A', 'routeName': {'ja': '朝便'}}}}, 'ja').tripName, 'A');
    });

    test('engine base from the position URL', () {
      expect(engineBaseFromPositionsUrl('https://engine.buspilot.org/v1/positions'), 'https://engine.buspilot.org');
      expect(engineBaseFromPositionsUrl('http://10.0.2.2:8787/v1/positions/'), 'http://10.0.2.2:8787');
      expect(engineBaseFromPositionsUrl('https://traccar.example:5055'), '');
    });
  });

  group('runner', () {
    test('tracking phone, all fine: every row green, test position sent, result saved', () async {
      final api = FakeCheckApi([engine()]);
      final phone = FakePhone();
      final r = runner(api, phone);
      await r.run();
      expect(states(r).values, everyElement(CheckState.ok));
      expect(r.rows.map((x) => x.item), CheckItem.values);
      expect(r.allOk, isTrue);
      expect(phone.sent, 1);
      expect(r.row(CheckItem.trip).tripName, '朝便A');
      expect(api.saved.single.$1, 's1');
      expect(api.saved.single.$2, {
        'v': 1,
        'status': 'ok',
        'items': {'location': 'ok', 'connection': 'ok', 'battery': 'ok', 'received': 'ok', 'trip': 'ok', 'riders': 'ok'},
        'first': null,
      });
      expect(r.saved, isTrue);
    });

    test('problems say what to do, most important first; warnings are saved too', () async {
      final api = FakeCheckApi([engine(trip: 'none', reason: 'no_trip_left_today', riders: 'no_trip')]);
      final phone = FakePhone(status_: const PhoneStatus(locationOk: false, backgroundOk: true, batteryLevel: 10));
      final r = runner(api, phone);
      await r.run();
      expect(r.problems.map((p) => p.problem), [CheckProblem.location, CheckProblem.batteryLow, CheckProblem.noTripLeft]);
      expect(r.row(CheckItem.riders).state, CheckState.skipped);
      expect(api.saved.single.$2['status'], 'warn');
      expect(api.saved.single.$2['first'], 'location');
    });

    test('a charging phone with a low battery is fine; battery optimisation is not', () async {
      final r = runner(FakeCheckApi([engine()]), FakePhone(status_: const PhoneStatus(locationOk: true, backgroundOk: false, batteryLevel: 10, charging: true)));
      await r.run();
      expect(r.row(CheckItem.battery).problem, CheckProblem.batteryBackground);
    });

    test('no connection: connection and position warn, trip and riders cannot be told', () async {
      final api = FakeCheckApi([null]);
      final r = runner(api, FakePhone());
      await r.run();
      expect(r.row(CheckItem.connection).problem, CheckProblem.connection);
      expect(r.row(CheckItem.received).problem, CheckProblem.notReceived);
      expect(r.row(CheckItem.trip).state, CheckState.skipped);
      expect(r.row(CheckItem.riders).state, CheckState.skipped);
    });

    test('the test position does not arrive: try again or call the office', () async {
      final old = engine(position: 'old');
      final r = runner(FakeCheckApi([old]), FakePhone());
      await r.run();
      expect(r.row(CheckItem.received).problem, CheckProblem.notReceived);
    });

    test('an old position from another shift does not count', () async {
      final r = runner(FakeCheckApi([engine(from: 'other_shift')]), FakePhone());
      await r.run();
      expect(r.row(CheckItem.received).state, CheckState.warn);
    });

    test('crew mode: only the checks about the bus; no test position from this phone', () async {
      final phone = FakePhone();
      final r = runner(FakeCheckApi([engine(from: 'fixed_device', riders: 'not_visible')]), phone, tracks: false);
      await r.run();
      expect(r.rows.map((x) => x.item), [CheckItem.connection, CheckItem.received, CheckItem.trip, CheckItem.riders]);
      expect(phone.sent, 0);
      expect(r.row(CheckItem.received).state, CheckState.ok);
      expect(r.row(CheckItem.riders).problem, CheckProblem.ridersCantSee);
    });

    test('riders do not see a drive that records a line: nothing to fix (vehicle-app#228)', () async {
      for (final (known, state) in [(true, CheckState.skipped), (false, CheckState.warn)]) {
        final r = SystemCheckRunner(
          api: FakeCheckApi([
            EngineCheck.fromJson(const {
              'vehicle': {
                'trip': {'status': 'due', 'tripInstanceId': 't1'},
                'riders': {'status': 'not_visible'},
              },
            }, 'ja'),
          ]),
          phone: FakePhone(),
          vehicleId: 'v1',
          tracksShift: false,
          language: 'ja',
          recording: (id) async => known && id == 't1',
        );
        await r.run();
        expect(r.row(CheckItem.riders).state, state);
      }
    });

    test('crew mode, the bus phone is quiet: ask the driver', () async {
      final r = runner(FakeCheckApi([engine(position: 'none', from: null)]), FakePhone(), tracks: false);
      await r.run();
      expect(r.row(CheckItem.received).problem, CheckProblem.busPhoneNotSending);
    });

    test('never while driving: a running trip with a fresh position stops the check', () async {
      final api = FakeCheckApi([engine(trip: 'running')]);
      final phone = FakePhone();
      final r = runner(api, phone);
      await r.run();
      expect(r.state, CheckRunState.onTrip);
      expect(phone.sent, 0);
      expect(api.saved, isEmpty);
    });

    test('an unexpected error never leaves rows spinning', () async {
      final r = runner(FakeCheckApi([const FormatException('<html>')]), FakePhone());
      await r.run();
      expect(r.state, CheckRunState.done);
      expect(r.rows.where((x) => x.state == CheckState.running || x.state == CheckState.waiting), isEmpty);
    });

    test('Buspilot answers but cannot check: tell the office, not "move to signal"', () async {
      final r = runner(FakeCheckApi([const EngineCheckException(503)]), FakePhone());
      await r.run();
      expect(r.row(CheckItem.connection).problem, CheckProblem.service);
    });

    test('the test position counts by the engine\'s clock, not the phone\'s', () async {
      // receivedAt far from the phone's time, but the engine says 2 s ago.
      final r = runner(FakeCheckApi([engine(receivedAt: DateTime.utc(2030), ageS: 2)]), FakePhone());
      await r.run();
      expect(r.row(CheckItem.received).state, CheckState.ok);
      // An hour-old position is not the test position.
      final old = runner(FakeCheckApi([engine(ageS: 3600)]), FakePhone());
      await old.run();
      expect(old.row(CheckItem.received).state, CheckState.warn);
    });

    test('crew mode: a bus standing still (heartbeat only) is fine', () async {
      final r = runner(FakeCheckApi([engine(position: 'old', ageS: 600)]), FakePhone(), tracks: false);
      await r.run();
      expect(r.row(CheckItem.received).state, CheckState.ok);
    });

    test('closed mid-run: nothing saved', () async {
      final api = FakeCheckApi([engine(position: 'none', from: null)]);
      final r = SystemCheckRunner(api: api, phone: FakePhone(), vehicleId: 'v1', shiftId: 's1', tracksShift: true, language: 'ja', clock: () => _t0, pollInterval: const Duration(milliseconds: 10), receiveTimeout: const Duration(seconds: 5));
      final done = r.run();
      await Future<void>.delayed(const Duration(milliseconds: 30));
      r.dispose();
      await done;
      expect(api.saved, isEmpty);
    });

    test('saving offline does not change what was shown', () async {
      final api = FakeCheckApi([engine()])..failSave = true;
      final r = runner(api, FakePhone());
      await r.run();
      expect(r.allOk, isTrue);
      expect(r.saved, isFalse);
    });
  });

  group('screen', () {
    // A tall phone, so the whole list is built.
    setUp(() {
      final view = TestWidgetsFlutterBinding.instance.platformDispatcher.views.first;
      view.physicalSize = const Size(393 * 3, 1600 * 3);
      view.devicePixelRatio = 3;
    });
    tearDown(() {
      final view = TestWidgetsFlutterBinding.instance.platformDispatcher.views.first;
      view.resetPhysicalSize();
      view.resetDevicePixelRatio();
    });

    for (final (locale, allSet, fix) in [
      (const Locale('ja'), '準備ができました。利用者からバスが見えています。', '確認することが1つあります'),
      (const Locale('en'), 'All set. Riders can see your bus.', 'One thing to fix'),
    ]) {
      testWidgets('runs by itself and shows one result line (${locale.languageCode})', (tester) async {
        final r = runner(FakeCheckApi([engine()]), FakePhone());
        await tester.pumpWidget(localizedApp(SystemCheckScreen(runner: r), locale: locale, branded: true));
        await tester.pumpAndSettle();
        expect(findText(allSet), findsOneWidget);

        (r.api as FakeCheckApi).answers = [engine(riders: 'not_visible')];
        await tester.tap(find.byKey(const Key('check-again')));
        await tester.pumpAndSettle();
        expect(findTextContaining(fix), findsOneWidget);
        final l = lookupAppLocalizations(locale);
        // The most important action is in the result line and on its row.
        expect(findTextContaining(l.checkFixRiders), findsNWidgets(2));
        expect(find.byKey(const Key('check-done')), findsOneWidget);
      });
    }

    testWidgets('location not allowed: a button to the settings', (tester) async {
      final r = runner(FakeCheckApi([engine()]), FakePhone(status_: const PhoneStatus(locationOk: false, backgroundOk: true)));
      await tester.pumpWidget(localizedApp(SystemCheckScreen(runner: r), branded: true));
      await tester.pumpAndSettle();
      expect(findTextContaining('Allow Buspilot to use your location all the time.'), findsNWidgets(2));
      expect(findText('Open settings'), findsOneWidget);
    });

    testWidgets('on a trip: a calm note instead of the rows', (tester) async {
      final r = runner(FakeCheckApi([engine(trip: 'running')]), FakePhone());
      await tester.pumpWidget(localizedApp(SystemCheckScreen(runner: r), branded: true));
      await tester.pumpAndSettle();
      expect(findText('The bus is on a trip. Check again when it has stopped.'), findsOneWidget);
      expect(find.byKey(const Key('check-location')), findsNothing);
    });
  });
}
