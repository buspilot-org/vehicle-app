// A setup code in a build with a service must be for that service, and the
// person's access token goes only to the service's engine (vehicle-app#161).
import 'dart:convert';

import 'package:buspilot_vehicle/src/check/system_check.dart';
import 'package:buspilot_vehicle/src/check/system_check_api.dart';
import 'package:buspilot_vehicle/src/road/road_api.dart';
import 'package:buspilot_vehicle/src/setup/fixed_phone_payload.dart';
import 'package:buspilot_vehicle/src/setup/service_config.dart';
import 'package:buspilot_vehicle/src/setup/setup_payload.dart';
import 'package:buspilot_vehicle/src/setup/setup_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import '../helpers/ja_text.dart';
import '../helpers/localized_app.dart';

const _op = '6f1c2d3e-4a5b-4c6d-8e7f-001122334455';
const _supabase = 'https://abc.supabase.co';
const _positions = 'https://engine.example.org/v1/positions';
const _service = ServiceConfig(supabaseUrl: _supabase, supabaseKey: 'sb_publishable_abc123', positionsUrl: _positions);

SetupPayload _setup({String supabaseUrl = _supabase, String traccarUrl = _positions}) =>
    SetupPayload.validated(supabaseUrl: supabaseUrl, supabaseKey: 'sb_publishable_abc123', traccarUrl: traccarUrl, operatorId: _op, allowHttp: false);

String _code({String supabaseUrl = _supabase, String traccarUrl = _positions}) => jsonEncode({
  't': 'buspilot-setup',
  'v': 1,
  'supabaseUrl': supabaseUrl,
  'supabaseKey': 'sb_publishable_abc123',
  'traccarUrl': traccarUrl,
  'operatorId': _op,
  'operatorName': 'さくら幼稚園',
});

String _fixedCode(String positionsUrl) =>
    jsonEncode({'t': 'buspilot-fixed', 'v': 1, 'positionsUrl': positionsUrl, 'deviceId': 'bpv-0123456789abcdef0123456789abcdef'});

SetupException? _refusal(SetupPayload p, ServiceConfig? s) {
  try {
    checkSetupForService(p, s);
    return null;
  } on SetupException catch (e) {
    return e;
  }
}

void main() {
  group('origins', () {
    test('scheme, host and port; the default port and case do not matter', () {
      expect(originOf('https://Engine.Example.org:443/v1/positions'), 'https://engine.example.org');
      expect(originOf('https://engine.example.org:8443/v1/positions'), 'https://engine.example.org:8443');
      expect(originOf('http://10.0.2.2:8787/v1/positions'), 'http://10.0.2.2:8787');
      expect(originOf('ftp://engine.example.org'), '');
      expect(originOf('not a url'), '');
      expect(sameOrigin('https://engine.example.org/a', 'https://ENGINE.example.org/b'), isTrue);
      expect(sameOrigin('http://engine.example.org', 'https://engine.example.org'), isFalse);
      expect(sameOrigin('https://engine.example.org.evil.example', 'https://engine.example.org'), isFalse);
      expect(sameOrigin('https://engine.example.org:8443', 'https://engine.example.org'), isFalse);
      expect(sameOrigin('', ''), isFalse);
    });

    test('a look-alike with user info or a backslash is the other host', () {
      expect(originOf('https://engine.example.org@collector.example.net/v1/positions'), 'https://collector.example.net');
      expect(sameOrigin('https://engine.example.org@collector.example.net/v1/positions', _positions), isFalse);
      expect(sameOrigin(r'https://collector.example.net\@engine.example.org/v1/positions', _positions), isFalse);
      expect(trustedEngineBase('https://engine.example.org@collector.example.net/v1/positions', _service), '');
    });

    test('IPv6 hosts keep their brackets, apart from the port', () {
      expect(originOf('https://[::1]:8080/v1/positions'), 'https://[::1]:8080');
      expect(sameOrigin('https://[::1:8080]/v1/positions', 'https://[::1]:8080/v1/positions'), isFalse);
    });
  });

  group('checkSetupForService', () {
    test('a code for the service of the build is taken', () {
      expect(_refusal(_setup(), _service), isNull);
      expect(_refusal(_setup(traccarUrl: 'https://engine.example.org/v1/positions/'), _service), isNull);
    });

    test('the real project with another positions host is refused, at the positions field', () {
      final e = _refusal(_setup(traccarUrl: 'https://collector.example.net/v1/positions'), _service);
      expect(e?.error, SetupError.otherService);
      expect(e?.field, 'traccarUrl');
    });

    test('another project is refused, at the project field', () {
      final e = _refusal(_setup(supabaseUrl: 'https://other.supabase.co'), _service);
      expect(e?.error, SetupError.otherService);
      expect(e?.field, 'supabaseUrl');
    });

    test('a self-hosted build (no service) takes any code, as before', () {
      expect(_refusal(_setup(supabaseUrl: 'https://db.example.net', traccarUrl: 'https://engine.example.net/v1/positions'), null), isNull);
    });

    test('the bus\'s code: its positions host must be the service\'s engine', () {
      expect(() => checkPositionsForService(_positions, _service), returnsNormally);
      expect(
        () => checkPositionsForService('https://collector.example.net/v1/positions', _service),
        throwsA(isA<SetupException>().having((e) => e.error, 'error', SetupError.otherService)),
      );
      expect(() => checkPositionsForService('https://collector.example.net/v1/positions', null), returnsNormally);
    });

    test('the operator\'s code with an engine behind user info is refused', () {
      expect(_refusal(_setup(traccarUrl: 'https://engine.example.org@collector.example.net/v1/positions'), _service)?.field, 'traccarUrl');
    });
  });

  group('the access token goes only to the service\'s engine', () {
    test('trustedEngineBase', () {
      expect(trustedEngineBase(_positions, _service), 'https://engine.example.org');
      expect(trustedEngineBase('https://collector.example.net/v1/positions', _service), '');
      expect(trustedEngineBase('https://collector.example.net/v1/positions', null), 'https://collector.example.net');
      expect(trustedEngineBase('https://traccar.example:5055', null), '');
    });

    // A forged code: the real Supabase project, another positions host.
    const forged = 'https://collector.example.net/v1/positions';

    ({EngineRoadApi api, List<http.Request> sent}) road(String positionsUrl, ServiceConfig? service) {
      final sent = <http.Request>[];
      final api = EngineRoadApi(
        SupabaseClient(_supabase, 'sb_publishable_abc123'),
        positionsUrl: positionsUrl,
        service: service,
        httpClient: MockClient((req) async {
          sent.add(req);
          return http.Response('{}', 404);
        }),
        accessToken: ({required bool refresh}) async => 'person-token',
      );
      return (api: api, sent: sent);
    }

    test('a forged positions URL in a service build: no request, the token stays on the phone', () async {
      final r = road(forged, _service);
      await expectLater(r.api.trip('trip-1'), throwsA(isA<EngineCheckException>()));
      await expectLater(r.api.line('trip-1'), throwsA(isA<EngineCheckException>()));
      await expectLater(r.api.check('bus-1', 'ja'), throwsA(isA<EngineCheckException>()));
      expect(r.sent, isEmpty);
    });

    test('the service\'s engine gets the token, and only its origin', () async {
      final r = road(_positions, _service);
      expect(await r.api.trip('trip-1'), isNull);
      expect(r.sent.single.url.origin, 'https://engine.example.org');
      expect(r.sent.single.headers['Authorization'], 'Bearer person-token');
    });

    test('the system check alone also refuses a foreign engine', () async {
      final sent = <http.Request>[];
      final api = SupabaseSystemCheckApi(
        SupabaseClient(_supabase, 'sb_publishable_abc123'),
        positionsUrl: forged,
        service: _service,
        httpClient: MockClient((req) async {
          sent.add(req);
          return http.Response('{}', 200);
        }),
        tokens: EngineTokens(current: () => 'person-token', expired: () => false, refresh: () async => 'person-token'),
      );
      await expectLater(api.engineCheck('bus-1', 'ja'), throwsA(isA<EngineCheckException>()));
      expect(sent, isEmpty);
    });

    test('a self-hosted build sends it to the engine of the setup, as before', () async {
      final r = road('https://engine.example.net/v1/positions', null);
      await r.api.trip('trip-1');
      expect(r.sent.single.url.origin, 'https://engine.example.net');
    });
  });

  group('setup screen', () {
    Future<({List<SetupPayload> setUp, List<FixedPhonePayload> fixed})> pump(
      WidgetTester tester,
      String code, {
      ServiceConfig? service,
      Locale locale = const Locale('ja'),
    }) async {
      final setUp = <SetupPayload>[];
      final fixed = <FixedPhonePayload>[];
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        localizedApp(
          SetupScreen(
            allowHttp: false,
            service: service,
            onSetUp: (p) async => setUp.add(p),
            onFixed: (p) async => fixed.add(p),
            onSignIn: service == null ? null : () async {},
            scan: (_) async => code,
          ),
          locale: locale,
          branded: true,
        ),
      );
      // The scan button: the main one without a service, the second one with.
      await tester.tap(find.byIcon(Icons.qr_code_scanner));
      await tester.pumpAndSettle();
      return (setUp: setUp, fixed: fixed);
    }

    testWidgets('a forged code in a service build: refused calmly, nothing set up', (tester) async {
      final r = await pump(tester, _code(traccarUrl: 'https://collector.example.net/v1/positions'), service: _service);
      expect(findTextContaining('このコードは、このアプリでは使えません。'), findsOneWidget);
      expect(findTextContaining('事務所に新しいコードをもらってください。'), findsOneWidget);
      expect(find.byType(AlertDialog), findsNothing, reason: 'no confirmation for a refused code');
      expect(r.setUp, isEmpty);
    });

    testWidgets('a bus\'s code for another engine in a service build: refused', (tester) async {
      final r = await pump(tester, _fixedCode('https://collector.example.net/v1/positions'), service: _service, locale: const Locale('en'));
      expect(findTextContaining('It is for another service.'), findsOneWidget);
      expect(r.fixed, isEmpty);
    });

    testWidgets('"use without sign-in", then the operator\'s code of another service: refused before sign-in is offered', (tester) async {
      final setUp = <SetupPayload>[];
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        localizedApp(
          SetupScreen(
            allowHttp: false,
            service: _service,
            onSetUp: (p) async => setUp.add(p),
            onFixed: (p) async {},
            onSignIn: () async {},
            scan: (_) async => _code(traccarUrl: 'https://collector.example.net/v1/positions'),
          ),
          locale: const Locale('en'),
          branded: true,
        ),
      );
      await tester.tap(find.byKey(const Key('setup-dedicated')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('fixed-scan')));
      await tester.pumpAndSettle();
      expect(findTextContaining('It is for another service.'), findsOneWidget);
      expect(find.byType(AlertDialog), findsNothing, reason: 'no "use with sign-in instead" for a code of another service');
      expect(setUp, isEmpty);
    });

    testWidgets('the service\'s own code: the usual confirmation, without addresses', (tester) async {
      final r = await pump(tester, _code(), service: _service);
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(find.byKey(const Key('setup-confirm-addresses')), findsNothing);
      await tester.tap(findWidgetWithText(FilledButton, '設定する'));
      await tester.pumpAndSettle();
      expect(r.setUp.single.traccarUrl, _positions);
    });

    testWidgets('a self-hosted build: the confirmation says where the code connects', (tester) async {
      final r = await pump(tester, _code(supabaseUrl: 'https://db.example.net', traccarUrl: 'https://engine.example.net/v1/positions'));
      final addresses = find.byKey(const Key('setup-confirm-addresses'));
      expect(addresses, findsOneWidget);
      expect(findTextContaining('db.example.net\nengine.example.net'), findsOneWidget);
      expect(findTextContaining('知らない接続先の場合は'), findsOneWidget);
      await tester.tap(findWidgetWithText(FilledButton, '設定する'));
      await tester.pumpAndSettle();
      expect(r.setUp.single.supabaseUrl, 'https://db.example.net');
    });

    testWidgets('typed by hand in a service build: the other engine is marked at its field', (tester) async {
      final setUp = <SetupPayload>[];
      await tester.pumpWidget(
        localizedApp(
          ManualSetupScreen(allowHttp: false, service: _service, onSetUp: (p) async => setUp.add(p)),
          locale: const Locale('en'),
        ),
      );
      final fields = find.byType(TextField);
      await tester.enterText(fields.at(0), _supabase);
      await tester.enterText(fields.at(1), 'sb_publishable_abc123');
      await tester.enterText(fields.at(2), 'https://collector.example.net/v1/positions');
      await tester.enterText(fields.at(3), _op);
      await tester.tap(findWidgetWithText(FilledButton, 'Save'));
      await tester.pumpAndSettle();
      expect(findText('This address cannot be used with this app. Please check with your office.'), findsOneWidget);
      expect(find.byType(AlertDialog), findsNothing);
      expect(setUp, isEmpty);
    });
  });

  test('setupHosts: one line per host, the engine only when it differs', () {
    expect(setupHosts(_setup()), 'abc.supabase.co\nengine.example.org');
    expect(setupHosts(_setup(supabaseUrl: 'https://bp.example.net', traccarUrl: 'https://bp.example.net/v1/positions')), 'bp.example.net');
    expect(setupHosts(_setup(traccarUrl: 'https://engine.example.org:8443/v1/positions')), 'abc.supabase.co\nengine.example.org:8443');
  });
}
