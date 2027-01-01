import 'dart:convert';
import 'dart:io';

import 'package:buspilot_vehicle/src/check/system_check_api.dart';
import 'package:buspilot_vehicle/src/l10n/l10n.dart';
import 'package:buspilot_vehicle/src/map/map_theme.dart';
import 'package:buspilot_vehicle/src/setup/setup_payload.dart';
import 'package:buspilot_vehicle/src/setup/setup_screen.dart';
import 'package:buspilot_vehicle/src/setup/setup_store.dart';
import 'package:buspilot_vehicle/src/shift/bus_screen.dart';
import 'package:buspilot_vehicle/src/shift/bus_screen_api.dart';
import 'package:buspilot_vehicle/src/shift/shift_api.dart';
import 'package:buspilot_vehicle/src/shift/shift_controller.dart';
import 'package:buspilot_vehicle/src/shift/shift_home.dart';
import 'package:buspilot_vehicle/src/shift/shift_models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../helpers/ja_text.dart';
import '../helpers/localized_app.dart';
import '../helpers/shift_fakes.dart';

const busId = 'b1000000-0000-4000-8000-000000000001';
const screenUser = 'b5000000-0000-4000-8000-000000000001';
const deviceId = 'bps-0123456789abcdef0123456789abcdef';
const hana = 'u1000000-0000-4000-8000-000000000001';
const ken = 'u1000000-0000-4000-8000-000000000002';
const busShiftId = 's1000000-0000-4000-8000-000000000001';

/// The bus screen's server: `bus_*` RPCs answered from fields; every call
/// is recorded with its parameters.
class FakeBusServer {
  final calls = <(String, Map<String, dynamic>)>[];
  Map<String, dynamic>? openShift;
  Map<String, dynamic>? shiftRow;
  List<Map<String, dynamic>> crew = [
    {
      'user_id': hana,
      'name': 'Hana',
      'planned_shift_id': 'p1',
      'starts_at': '2026-12-15T07:40:00+09:00',
      'ends_at': '2026-12-15T12:00:00+09:00',
    },
    {'user_id': ken, 'name': null, 'planned_shift_id': null, 'starts_at': null, 'ends_at': null},
  ];
  List<Map<String, dynamic>> checklists = [];
  bool active = true;

  /// An error for the next RPC: (code, message).
  (String, String)? fail;

  Map<String, dynamic> status() => {
    'device_id': deviceId,
    'vehicle': {'id': busId, 'name': '2号車', 'sign_in_required': true, 'active': active},
    'operator': {
      'id': operatorId,
      'name': {'ja': 'さくら交通'},
      'timezone': 'Asia/Tokyo',
    },
    'crew': crew,
    'open_shift': openShift,
  };

  Future<http.Response> handle(http.Request req) async {
    final m = RegExp(r'/rest/v1/rpc/(\w+)$').firstMatch(req.url.path);
    if (m == null) return http.Response('{}', 404, request: req);
    final name = m[1]!;
    final decoded = req.body.isEmpty ? null : jsonDecode(req.body);
    final params = decoded is Map ? decoded.cast<String, dynamic>() : <String, dynamic>{};
    calls.add((name, params));
    final f = fail;
    if (f != null) {
      fail = null;
      return http.Response(jsonEncode({'code': f.$1, 'message': f.$2}), 403, headers: {'content-type': 'application/json'}, request: req);
    }
    final Object? body = switch (name) {
      'bus_screen_status' => status(),
      'bus_shift' => params['p_shift_id'] == shiftRow?['id'] ? shiftRow : null,
      'bus_checklists' => checklists,
      'bus_trips_today' => {'vehicles': <Object>[], 'unassigned_trips': 0},
      'bus_end_trip_early' => {'status': 'cancelled'},
      'bus_end_shift' => {'status': 'ended'},
      'bus_shift_join_code' => joinCodeText,
      'bus_start_shift' => {'status': 'checklists_required', 'checklists': <String>[]},
      'bus_submit_checklist' => {'id': 'r1', 'passed': true, 'blocking_failed': false, 'failed_items': <Object>[]},
      _ => null,
    };
    return http.Response.bytes(utf8.encode(jsonEncode(body)), 200, headers: {'content-type': 'application/json; charset=utf-8'}, request: req);
  }
}

/// A client signed in as the bus screen, without a network.
Future<SupabaseClient> busClient(FakeBusServer server, {bool signedIn = true}) async {
  final client = SupabaseClient(
    'https://db.example.org',
    'key',
    httpClient: MockClient(server.handle),
    authOptions: const AuthClientOptions(autoRefreshToken: false),
  );
  if (signedIn) {
    await client.auth.recoverSession(
      jsonEncode({
        'access_token': 'access',
        'refresh_token': 'refresh',
        'token_type': 'bearer',
        'expires_in': 3600,
        'expires_at': DateTime.now().add(const Duration(hours: 1)).millisecondsSinceEpoch ~/ 1000,
        'user': {'id': screenUser, 'aud': 'authenticated', 'app_metadata': {}, 'user_metadata': {}, 'created_at': '2026-12-15T00:00:00Z'},
      }),
    );
  }
  return client;
}

void main() {
  group('normalizeBusScreenCode', () {
    test('takes the code with or without dashes and in any case', () {
      expect(normalizeBusScreenCode('abcd-ef23-4567'), 'ABCD-EF23-4567');
      expect(normalizeBusScreenCode(' ABCD EF23 4567 '), 'ABCD-EF23-4567');
      expect(normalizeBusScreenCode('ABCDー EF23－4567'), 'ABCD-EF23-4567');
    });

    test('refuses anything else', () {
      expect(normalizeBusScreenCode(''), isNull);
      expect(normalizeBusScreenCode('ABCD-EF23-456'), isNull);
      expect(normalizeBusScreenCode('ABCD-EF23-4567-8'), isNull);
      expect(normalizeBusScreenCode('ABCD-EF23-456!'), isNull);
    });
  });

  group('redeemBusScreenCode', () {
    Future<BusScreenSignIn> redeem(http.Client client) =>
        redeemBusScreenCode(supabaseUrl: 'https://db.example.org/', publishableKey: 'key', code: 'ABCD-EF23-4567', client: client);

    test('posts the code to the sign-in function and reads its answer', () async {
      late http.Request sent;
      final r = await redeem(
        MockClient((req) async {
          sent = req;
          return http.Response.bytes(
            utf8.encode(
              jsonEncode({
                'session': {'access_token': 'a', 'refresh_token': 'r', 'expires_at': 1},
                'device_id': deviceId,
                'vehicle': {'id': busId, 'name': '2号車'},
                'operator': {
                  'id': operatorId,
                  'name': {'ja': 'さくら交通'},
                },
              }),
            ),
            200,
          );
        }),
      );
      expect(sent.url.toString(), 'https://db.example.org/functions/v1/bus-screen-sign-in');
      expect(sent.headers['apikey'], 'key');
      expect(jsonDecode(sent.body), {'code': 'ABCD-EF23-4567'});
      expect((r.refreshToken, r.deviceId, r.vehicleName, r.operatorId), ('r', deviceId, '2号車', operatorId));
    });

    Future<BusScreenCodeError?> errorOf(MockClient client) async {
      try {
        await redeem(client);
        return null;
      } on BusScreenCodeException catch (e) {
        return e.error;
      }
    }

    test('says why a code did not work', () async {
      expect(await errorOf(MockClient((_) async => http.Response('{"error":"invalid_code"}', 400))), BusScreenCodeError.invalidCode);
      expect(await errorOf(MockClient((_) async => http.Response('{"error":"failed"}', 500))), BusScreenCodeError.failed);
      expect(await errorOf(MockClient((_) async => http.Response('<html>login</html>', 200))), BusScreenCodeError.failed);
      expect(await errorOf(MockClient((_) async => throw const SocketException('offline'))), BusScreenCodeError.network);
    });
  });

  group('BusScreenShiftApi', () {
    late FakeBusServer server;
    late BusScreenShiftApi api;

    setUp(() async {
      server = FakeBusServer();
      api = BusScreenShiftApi(await busClient(server));
    });

    test('works for nobody until a name is picked, and the bus stays signed in after', () async {
      expect(api.userId, isNull);
      api.pick(hana);
      expect(api.userId, hana);
      await api.signOut();
      expect(api.userId, isNull);
      expect(api.busSignedIn, isTrue);
    });

    test('the person picked is staff of the bus\'s operator, with the name from the list', () async {
      api.pick(hana);
      final self = await api.staffSelf(operatorId);
      expect(self?.operator.id, operatorId);
      expect(self?.operator.role, StaffRole.driver);
      expect(self?.ownName, 'Hana');
      // The screen never asks for a name.
      expect(self?.ownNameRead, isFalse);
      expect(await api.vehicles(operatorId, StaffRole.driver), [isA<Vehicle>().having((v) => v.name, 'name', '2号車')]);
      final plans = await api.plannedShifts(operatorId, DateTime(2026, 12, 15));
      expect(plans.single.id, 'p1');
      expect(plans.single.vehicle?.id, busId);
      expect(await api.bookings(operatorId, DateTime(2026, 12, 15)), isEmpty);
    });

    test('someone off today\'s list is not staff here', () async {
      api.pick('u9');
      expect(await api.staffSelf(operatorId), isNull);
    });

    test('a bus not in use offers no vehicle', () async {
      server.active = false;
      api.pick(hana);
      expect(await api.vehicles(operatorId, StaffRole.driver), isEmpty);
      expect((await api.plannedShifts(operatorId, DateTime(2026, 12, 15))).single.vehicle, isNull);
    });

    test('calls the bus functions for the person picked', () async {
      api.pick(hana);
      await api.startShift(vehicleId: busId, deviceId: deviceId, plannedShiftId: 'p1');
      await api.tripsToday(operatorId);
      expect(await api.endTripEarly('t1', reason: 'breakdown'), 'cancelled');
      expect(await api.endShift(busShiftId), 'ended');
      await api.submitChecklist(checklistId: 'c1', vehicleId: busId, answers: {'i1': true}, shiftId: busShiftId);
      expect(server.calls.map((c) => c.$1).toList(), [
        'bus_start_shift',
        'bus_trips_today',
        'bus_end_trip_early',
        'bus_end_shift',
        'bus_submit_checklist',
      ]);
      expect(server.calls[0].$2, {'p_user_id': hana, 'p_planned_shift_id': 'p1', 'p_takeover': false});
      expect(server.calls[1].$2, {'p_user_id': hana});
      expect(server.calls[2].$2, {'p_trip_instance_id': 't1', 'p_reason': 'breakdown'});
      expect(server.calls[3].$2, {'p_shift_id': busShiftId});
      expect(server.calls[4].$2, {
        'p_user_id': hana,
        'p_checklist_id': 'c1',
        'p_answers': {'i1': true},
        'p_shift_id': busShiftId,
      });
    });

    test('an end sent later: the driver\'s times and the run ID (vehicle-app#189)', () async {
      api.pick(hana);
      await api.endShift(busShiftId, endedAt: DateTime.utc(2026, 12, 15, 8, 30));
      await api.submitChecklist(
        checklistId: 'c1',
        vehicleId: busId,
        answers: {'i1': true},
        shiftId: busShiftId,
        clientId: '0f8fad5b-d9cb-469f-a165-70867728950e',
        checkedAt: DateTime.utc(2026, 12, 15, 8, 29),
      );
      expect(server.calls[0].$2, {'p_shift_id': busShiftId, 'p_ended_at': '2026-12-15T08:30:00.000Z'});
      expect(server.calls[1].$2, {
        'p_user_id': hana,
        'p_checklist_id': 'c1',
        'p_answers': {'i1': true},
        'p_shift_id': busShiftId,
        'p_client_id': '0f8fad5b-d9cb-469f-a165-70867728950e',
        'p_checked_at': '2026-12-15T08:29:00.000Z',
      });
    });

    test('nothing for a person who is not picked', () async {
      await expectLater(api.startShift(vehicleId: busId), throwsA(isA<ShiftApiException>().having((e) => e.error, 'error', ShiftApiError.signedOut)));
      expect(server.calls, isEmpty);
    });

    test('refusals read as not allowed', () async {
      api.pick(hana);
      server.fail = ('42501', 'not in this bus\'s crew today');
      await expectLater(api.tripsToday(operatorId), throwsA(isA<ShiftApiException>().having((e) => e.error, 'error', ShiftApiError.notAllowed)));
    });

    test('things done on one\'s own phone are not offered', () async {
      api.pick(hana);
      for (final call in <Future<Object?> Function()>[
        () => api.joinShift(busShiftId),
        () => api.shiftsToJoin(operatorId),
        () => api.removeAssistant(busShiftId, ken),
        () => api.changeShiftVehicle(shiftId: busShiftId, vehicleId: 'v2'),
        () => api.setOwnName('Hana'),
        () => api.sendCode('a@example.org'),
      ]) {
        await expectLater(call(), throwsA(isA<ShiftApiException>()));
      }
      expect(await api.canAnswerAgain(['r1']), isFalse);
      expect(server.calls, isEmpty);
    });

    group('with an open shift', () {
      setUp(() {
        server.openShift = {'id': busShiftId, 'driver_user_id': hana, 'driver_name': 'Hana'};
        server.shiftRow = {
          'id': busShiftId,
          'vehicle_id': busId,
          'vehicle_name': '2号車',
          'tracking_device_id': deviceId,
          'started_at': '2026-12-15T07:40:00+09:00',
          'ended_at': null,
          'crew': [
            {'user_id': hana, 'role': 'driver'},
            {'user_id': ken, 'role': 'assistant'},
          ],
        };
      });

      test('the shift and each person\'s role on it', () async {
        api.pick(hana);
        final (s, role) = (await api.shiftAndRole(busShiftId))!;
        expect(s.id, busShiftId);
        expect(role, CrewRole.driver);
        expect((await api.openShift(operatorId))?.role, CrewRole.driver);
        // An assistant uses their own phone: the shift is not theirs here
        // (its end would end it for everyone).
        api.pick(ken);
        expect(await api.crewRole(busShiftId), isNull);
        await api.loadStatus();
        expect(await api.isAssistantOnOpenShift(ken), isTrue);
        expect(await api.isAssistantOnOpenShift(hana), isFalse);
        api.pick('u9');
        expect(await api.crewRole(busShiftId), isNull);
        expect(await api.openShift(operatorId), isNull);
        expect(await api.shift('other'), isNull);
      });

      test('who rides along: how many, no names, without a read of its own', () async {
        api.pick(hana);
        await api.shiftAndRole(busShiftId);
        final before = server.calls.length;
        expect(await api.assistants(busShiftId), [const ShiftAssistant(userId: ken)]);
        expect(server.calls, hasLength(before));
      });

      test('the code for assistants through the bus\'s own function', () async {
        api.pick(hana);
        expect(await api.joinCode(busShiftId), joinCodeText);
        expect(server.calls.last.$1, 'bus_shift_join_code');
        expect(server.calls.last.$2, {'p_shift_id': busShiftId});
      });

      test('back to the shift this screen sends for, for its driver', () async {
        await api.loadStatus();
        expect(await api.ownShiftDriver(deviceId), hana);
        // Started on someone's own phone: not this screen's.
        server.shiftRow!['tracking_device_id'] = 'bpv-0123456789abcdef0123456789abcdef';
        expect(await api.ownShiftDriver(deviceId), isNull);
      });
    });

    test('the checklists for a moment and this bus', () async {
      Map<String, dynamic> list(String id, String moment, List<String> buses) => {
        'id': id,
        'name': id,
        'moment': moment,
        'sort_order': 0,
        'template': null,
        'template_kind': null,
        'checklist_item': <Object>[],
        'checklist_vehicle': [for (final b in buses) {'vehicle_id': b}],
      };
      server.checklists = [
        list('all', 'shift_start', []),
        list('this', 'shift_start', [busId]),
        list('other', 'shift_start', ['v9']),
        list('end', 'shift_end', []),
      ];
      api.pick(hana);
      expect((await api.checklistsFor(operatorId, busId, ChecklistMoment.shiftStart)).map((c) => c.id), ['all', 'this']);
      expect((await api.checklistsById(['end', 'nope'])).map((c) => c.id), ['end']);
    });
  });

  test('the phone check of a bus screen is recorded as the shift\'s driver', () async {
    final names = <String>[];
    Future<SupabaseSystemCheckApi> checkApi({required bool bus}) async {
      final server = FakeBusServer();
      final client = await busClient(server);
      names.clear();
      final api = SupabaseSystemCheckApi(service: null, client, positionsUrl: 'https://engine.example.org/v1/positions', busScreen: bus);
      await api.recordResult(busShiftId, {'ok': true});
      names.addAll(server.calls.map((c) => c.$1));
      return api;
    }

    await checkApi(bus: true);
    expect(names, ['bus_record_shift_check']);
    await checkApi(bus: false);
    expect(names, ['record_shift_check']);
  });

  group('SetupStore', () {
    setUp(() => SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty());

    test('keeps a bus screen as a shelf phone, and forgets it', () async {
      final store = SetupStore();
      await store.saveBusScreen(testSetup, deviceId: deviceId, vehicleName: '2号車');
      expect(await store.mode(), AppMode.busScreen);
      expect((await store.load())?.phone, PhoneKind.shelf);
      expect(await store.busScreen(), (deviceId: deviceId, vehicleName: '2号車'));
      await store.clearBusScreen();
      expect(await store.busScreen(), isNull);
    });
  });

  group('screens', () {
    setUp(() => SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty());

    testWidgets('the setup screen offers the bus screen in Japanese with the words Office uses', (tester) async {
      var tapped = false;
      await tester.pumpWidget(
        localizedApp(
          SetupScreen(service: null, allowHttp: false, onSetUp: (_) async {}, onSignIn: () async {}, onBusScreen: () async => tapped = true),
          locale: const Locale('ja'),
          branded: true,
        ),
      );
      final button = find.byKey(const Key('setup-bus-screen'));
      await tester.scrollUntilVisible(button, 200);
      await tester.ensureVisible(button);
      await tester.pumpAndSettle();
      expect(find.descendant(of: button, matching: findTextContaining('バス用画面として使う')), findsOneWidget);
      await tester.tap(button);
      expect(tapped, isTrue);
    });

    testWidgets('a code is checked before it is sent, and errors are said plainly', (tester) async {
      final sent = <String>[];
      var answer = BusScreenCodeError.network;
      await tester.pumpWidget(
        localizedApp(
          BusScreenCodeScreen(
            connect: (code) async {
              sent.add(code);
              throw BusScreenCodeException(answer);
            },
          ),
          branded: true,
        ),
      );
      await tester.enterText(find.byKey(const Key('bus-screen-code')), 'abc');
      await tester.tap(find.byKey(const Key('bus-screen-connect')));
      await tester.pump();
      expect(sent, isEmpty);
      expect(find.textContaining('This code does not work'), findsOneWidget);

      await tester.enterText(find.byKey(const Key('bus-screen-code')), 'abcd ef23 4567');
      await tester.tap(find.byKey(const Key('bus-screen-connect')));
      await tester.pumpAndSettle();
      expect(sent, ['ABCD-EF23-4567']);
      expect(find.textContaining('No connection'), findsOneWidget);

      answer = BusScreenCodeError.invalidCode;
      await tester.tap(find.byKey(const Key('bus-screen-connect')));
      await tester.pumpAndSettle();
      expect(find.textContaining('This code does not work'), findsOneWidget);
    });

    Future<(FakeBusServer, BusScreenShiftApi, ShiftController)> pumpBusHome(WidgetTester tester, {FakeBusServer? server, MapThemeController? mapTheme}) async {
      final s = server ?? FakeBusServer();
      late BusScreenShiftApi api;
      late ShiftController c;
      await tester.runAsync(() async {
        api = BusScreenShiftApi(await busClient(s));
      });
      c = ShiftController(
        api: api,
        store: SetupStore(),
        setup: testSetup.copyWith(phone: PhoneKind.shelf),
        tracking: FakeTracking(),
        busScreenDeviceId: deviceId,
      );
      Widget scope(Widget app) => mapTheme == null ? app : MapThemeScope(controller: mapTheme, child: app);
      await tester.pumpWidget(
        scope(localizedApp(
          ShiftHome(
            controller: c,
            permissions: GrantedPermissions(),
            roadMap: mapTheme == null ? null : (_, _) => const SizedBox(),
            busCrew: (context, menu, {required notOnList}) =>
                BusCrewScreen(api: api, controller: c, vehicleName: '2号車', menu: menu, notOnList: notOnList),
          ),
          branded: true,
        )),
      );
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pumpAndSettle();
      return (s, api, c);
    }

    testWidgets('the look of the map is in the menu, since a bus screen has no settings (vehicle-app#266)', (tester) async {
      final mapTheme = MapThemeController();
      addTearDown(mapTheme.dispose);
      await pumpBusHome(tester, mapTheme: mapTheme);
      await tester.tap(find.byIcon(Icons.more_vert));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Map'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Quiet'));
      await tester.pumpAndSettle();
      expect(mapTheme.value, MapTheme.quiet);
    });

    testWidgets('the bus screen shows its bus and today\'s crew; a name opens that person\'s check-in', (tester) async {
      final (server, api, c) = await pumpBusHome(tester);
      expect(find.byKey(const Key('bus-screen-vehicle')), findsOneWidget);
      expect(find.text('2号車'), findsOneWidget);
      expect(find.text('Hana'), findsOneWidget);
      expect(find.text('No name'), findsOneWidget);
      expect(find.textContaining('Planned'), findsOneWidget);

      await tester.tap(find.byKey(const Key('bus-crew-$hana')));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pumpAndSettle();
      expect(c.phase, ShiftPhase.checkIn);
      expect(api.userId, hana);
      expect(c.vehicles.map((v) => v.name), ['2号車']);
      expect(await c.deviceId(), deviceId);
      // No joining on the bus's own screen.
      expect(find.byIcon(Icons.qr_code_scanner), findsNothing);
      expect(server.calls.map((c) => c.$1), isNot(contains('bus_shift')));

      // Back to the names: the bus stays signed in.
      await c.signOut();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('bus-crew-$hana')), findsOneWidget);
      expect(api.busSignedIn, isTrue);
    });

    testWidgets('an assistant on the open shift is sent to their own phone', (tester) async {
      final server = FakeBusServer()
        ..openShift = {'id': busShiftId, 'driver_user_id': hana, 'driver_name': 'Hana'}
        ..shiftRow = {
          'id': busShiftId,
          'vehicle_id': busId,
          'vehicle_name': '2号車',
          'tracking_device_id': 'bpv-0123456789abcdef0123456789abcdef',
          'started_at': '2026-12-15T07:40:00+09:00',
          'ended_at': null,
          'crew': [
            {'user_id': hana, 'role': 'driver'},
            {'user_id': ken, 'role': 'assistant'},
          ],
        };
      final (_, api, c) = await pumpBusHome(tester, server: server);
      expect(find.textContaining('Hana is on a shift'), findsOneWidget);
      await tester.tap(find.byKey(const Key('bus-crew-$ken')));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pumpAndSettle();
      expect(api.userId, isNull);
      expect(c.phase, ShiftPhase.signedOut);
      expect(find.textContaining('use your own phone'), findsOneWidget);
    });

    testWidgets('after a restart during its own shift, the screen goes back to that shift', (tester) async {
      final server = FakeBusServer()
        ..openShift = {'id': busShiftId, 'driver_user_id': hana, 'driver_name': 'Hana'}
        ..shiftRow = {
          'id': busShiftId,
          'vehicle_id': busId,
          'vehicle_name': '2号車',
          'tracking_device_id': deviceId,
          'started_at': '2026-12-15T07:40:00+09:00',
          'ended_at': null,
          'crew': [
            {'user_id': hana, 'role': 'driver'},
          ],
        };
      final (_, api, c) = await pumpBusHome(tester, server: server);
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pumpAndSettle();
      expect(api.userId, hana);
      expect(c.phase, ShiftPhase.inShift);
      expect(c.shift?.id, busShiftId);
      expect(c.tracksShift, isTrue);
      c.stopPolling();
    });

    testWidgets('a screen Office disconnected says so, with the way to set it up again', (tester) async {
      final server = FakeBusServer();
      late BusScreenShiftApi api;
      await tester.runAsync(() async {
        api = BusScreenShiftApi(await busClient(server, signedIn: false));
      });
      final c = ShiftController(api: api, store: SetupStore(), setup: testSetup, tracking: FakeTracking(), busScreenDeviceId: deviceId);
      var again = false;
      await tester.pumpWidget(
        localizedApp(
          ShiftHome(
            controller: c,
            busCrew: (context, menu, {required notOnList}) =>
                BusCrewScreen(api: api, controller: c, vehicleName: '2号車', menu: menu, onSetUpAgain: () => again = true),
          ),
          branded: true,
        ),
      );
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pumpAndSettle();
      expect(find.textContaining('no longer connected'), findsOneWidget);
      expect(find.text('2号車'), findsOneWidget);
      await tester.tap(find.text(lookupAppLocalizations(const Locale('en')).setUpAgainMenu));
      expect(again, isTrue);
    });
  });
}
