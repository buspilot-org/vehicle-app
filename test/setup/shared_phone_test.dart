import 'dart:async';
import 'dart:convert';

import 'package:buspilot_vehicle/src/app_session.dart';
import 'package:buspilot_vehicle/src/app_home.dart';
import 'package:buspilot_vehicle/src/setup/setup_payload.dart';
import 'package:buspilot_vehicle/src/setup/setup_store.dart';
import 'package:buspilot_vehicle/src/setup/shared_phone.dart';
import 'package:buspilot_vehicle/src/shift/shift_home.dart';
import 'package:buspilot_vehicle/src/tracking/tracking_controller.dart';
import 'package:buspilot_vehicle/src/update/app_version.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show Supabase;

import '../helpers/localized_app.dart';

/// Registering a phone for several drivers with its one-time code
/// (vehicle-app#203).
const _op = '6f1c2d3e-4a5b-4c6d-8e7f-001122334455';
const _phoneCode = 'ABCD-EF23-4567';
final _secret = 'ab' * 32;

String _code([Map<String, Object?> extra = const {}]) => jsonEncode({
  't': 'buspilot-setup',
  'v': 1,
  'supabaseUrl': 'https://abc.supabase.co',
  'supabaseKey': 'sb_publishable_abc123',
  'traccarUrl': 'https://engine.example.org/v1/positions',
  'operatorId': _op,
  'operatorName': 'Sakura',
  ...extra,
});

SetupPayload _parse([Map<String, Object?> extra = const {}]) => SetupPayload.parse(_code(extra), allowHttp: false);

void main() {
  setUp(() {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    SharedPreferences.setMockInitialValues({});
  });

  group('setup code', () {
    test('a shared phone\'s code has the one-time code; older codes work as before', () {
      expect(_parse({'phone': 'shelf', 'phoneCode': _phoneCode}).phoneCode, _phoneCode);
      final old = _parse({'phone': 'shelf'});
      expect(old.phone, PhoneKind.shelf);
      expect(old.phoneCode, isNull);
      expect(_parse().phoneCode, isNull);
    });

    test('only for a shared phone, also when the kind is changed on the phone', () {
      expect(_parse({'phone': 'personal', 'phoneCode': _phoneCode}).phoneCode, isNull);
      final shared = _parse({'phone': 'shelf', 'phoneCode': _phoneCode});
      expect(shared.copyWith(phone: PhoneKind.personal).phoneCode, isNull);
      expect(shared.copyWith().phoneCode, _phoneCode);
    });

    test('a damaged one-time code is refused; it never shows in an error or as text', () {
      Object? error;
      try {
        _parse({'phone': 'shelf', 'phoneCode': 'ABCD-EF23'});
      } on SetupException catch (e) {
        error = e;
      }
      expect((error! as SetupException).error, SetupError.invalidValue);
      expect('$error', isNot(contains('ABCD')));
      expect('${_parse({'phone': 'shelf', 'phoneCode': _phoneCode})}', isNot(contains('ABCD')));
    });
  });

  group('store', () {
    final shared = _parse({'phone': 'shelf', 'phoneCode': _phoneCode});

    test('keeps the secret, never the one-time code', () async {
      final store = SetupStore();
      await store.save(shared, phoneSecret: _secret);
      expect(await store.phoneSecret(), _secret);
      expect((await store.load())!.phoneCode, isNull);
      final all = await SharedPreferencesAsync().getAll();
      expect(all.values.join(' '), isNot(contains(_phoneCode)));
    });

    test('changing to a personal phone, or another setup, deletes it', () async {
      final store = SetupStore();
      await store.save(shared, phoneSecret: _secret);
      await store.save(shared.copyWith(phone: PhoneKind.personal));
      expect(await store.phoneSecret(), isNull);
      // Shared again without a new code: still none.
      await store.save(shared);
      expect(await store.phoneSecret(), isNull);
      // A personal phone never gets one.
      await store.save(shared.copyWith(phone: PhoneKind.personal), phoneSecret: _secret);
      expect(await store.phoneSecret(), isNull);
      await store.save(shared, phoneSecret: _secret);
      await store.clear();
      expect(await store.phoneSecret(), isNull);
    });
  });

  group('register-shared-phone', () {
    Future<RegisteredPhone> register(http.Client client) => registerSharedPhone(
      supabaseUrl: 'https://abc.supabase.co/',
      publishableKey: 'sb_publishable_abc123',
      code: _phoneCode,
      operatorId: _op,
      client: client,
    );

    http.Response answer(Map<String, Object?> body, [int status = 200]) =>
        http.Response.bytes(utf8.encode(jsonEncode(body)), status);

    Map<String, Object?> ok([Map<String, Object?> extra = const {}]) => {
      'phone_id': 'p1',
      'phone_secret': _secret,
      'name': '棚1',
      'operator_id': _op,
      ...extra,
    };

    Future<SharedPhoneError> errorOf(http.Client client) async {
      try {
        await register(client);
      } on SharedPhoneException catch (e) {
        expect('$e', isNot(contains('ABCD')));
        expect('$e', isNot(contains(_secret)));
        return e.error;
      }
      throw StateError('registered');
    }

    test('sends the code and returns the secret and the name', () async {
      late http.Request sent;
      final r = await register(
        MockClient((req) async {
          sent = req;
          return answer(ok());
        }),
      );
      expect(sent.url.toString(), 'https://abc.supabase.co/functions/v1/register-shared-phone');
      expect(sent.headers['apikey'], 'sb_publishable_abc123');
      expect(jsonDecode(sent.body), {'code': _phoneCode});
      expect(r.secret, _secret);
      expect(r.name, '棚1');
    });

    test('a used, expired or other operator\'s code: a new one is needed', () async {
      expect(await errorOf(MockClient((_) async => answer({'error': 'invalid_code'}, 400))), SharedPhoneError.codeEnded);
      expect(await errorOf(MockClient((_) async => answer(ok({'operator_id': 'other'})))), SharedPhoneError.codeEnded);
    });

    test('no connection, a server error, an unreadable answer', () async {
      expect(await errorOf(MockClient((_) async => throw http.ClientException('no route'))), SharedPhoneError.network);
      expect(await errorOf(MockClient((_) async => answer({'error': 'failed'}, 500))), SharedPhoneError.failed);
      expect(await errorOf(MockClient((_) async => http.Response('<html>', 200))), SharedPhoneError.failed);
      expect(await errorOf(MockClient((_) async => answer(ok({'phone_secret': 'short'})))), SharedPhoneError.failed);
    });
  });

  group('in the app', () {
    late SetupStore store;
    late List<Object> answers;
    late List<String> codes;

    setUp(() async {
      for (final name in ['messages', 'events']) {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
          MethodChannel('com.llfbandit.app_links/$name'),
          (_) async => null,
        );
      }
      store = SetupStore();
      answers = [];
      codes = [];
      await store.setMode(AppMode.none);
      await store.setWelcomeSeen();
    });

    Future<void> open(WidgetTester tester, {String scan = ''}) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.75;
      addTearDown(tester.view.reset);
      final session = AppSession(trackingController: _NoTracking(), store: store, updateCheck: (_, _) => UpdateCheck(policy: _NoPolicy()));
      addTearDown(session.dispose);
      unawaited(session.load());
      await tester.pumpWidget(
        localizedApp(
          AppHome(
            session: session,
            scan: (_) async => scan,
            registerPhone: ({required supabaseUrl, required publishableKey, required code, required operatorId}) async {
              codes.add(code);
              final a = answers.removeAt(0);
              return a is Future<RegisteredPhone> ? await a : a is RegisteredPhone ? a : throw a;
            },
          ),
          branded: true,
        ),
      );
      await _settle(tester);
    }

    /// Supabase's own timer (it runs as long as the app) ends with the test.
    Future<void> close(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox());
      Supabase.instance.client.auth.stopAutoRefresh();
    }

    Future<void> scanAndConfirm(WidgetTester tester, {String? kind}) async {
      await tester.tap(find.text('Scan QR code'));
      await _settle(tester);
      if (kind != null) {
        await tester.tap(find.text(kind));
        await _settle(tester);
      }
      await tester.tap(find.widgetWithText(FilledButton, 'Set up'));
      await _settle(tester);
    }

    final sharedCode = _code({'phone': 'shelf', 'phoneCode': _phoneCode});

    // First: the sign-out waits for Supabase's own queue, which must belong to
    // this test (one Supabase client per process).
    testWidgets('"Set up again" deletes the secret', (tester) async {
      await store.save(_parse({'phone': 'shelf'}), phoneSecret: _secret);
      await open(tester);
      await tester.tap(find.byIcon(Icons.more_vert));
      await _settle(tester);
      await tester.tap(find.text('Set up again'));
      await _settle(tester);
      expect(find.textContaining('you need a new QR code from your office'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Set up again'));
      for (var i = 0; i < 20 && find.text('Scan QR code').evaluate().isEmpty; i++) {
        await _settle(tester);
      }
      expect(await store.phoneSecret(), isNull);
      expect(await store.mode(), AppMode.none);
      await close(tester);
    });

    testWidgets('scans the code, registers, says so and shows the sign-in', (tester) async {
      answers = [RegisteredPhone(secret: _secret, name: 'Shelf 1')];
      await open(tester, scan: sharedCode);
      await scanAndConfirm(tester);
      expect(codes, [_phoneCode]);
      expect(find.text('This device is registered as “Shelf 1”.'), findsOneWidget);
      expect(find.byType(ShiftHome), findsOneWidget);
      expect(await store.phoneSecret(), _secret);
      expect((await store.load())!.phone, PhoneKind.shelf);
      await close(tester);
    });

    testWidgets('a used code: nothing is set up, and the text says what to do', (tester) async {
      answers = [const SharedPhoneException(SharedPhoneError.codeEnded)];
      await open(tester, scan: sharedCode);
      await scanAndConfirm(tester);
      expect(find.textContaining('This code no longer works.'), findsOneWidget);
      expect(find.text('Try again'), findsNothing);
      await tester.tap(find.text('Close'));
      await _settle(tester);
      expect(find.text('Scan QR code'), findsOneWidget);
      expect(await store.mode(), AppMode.none);
      expect(await store.phoneSecret(), isNull);
      await close(tester);
    });

    testWidgets('no signal: the same code is tried again on a tap', (tester) async {
      answers = [const SharedPhoneException(SharedPhoneError.network), RegisteredPhone(secret: _secret, name: 'Shelf 1')];
      await open(tester, scan: sharedCode);
      await scanAndConfirm(tester);
      expect(codes, hasLength(1));
      await tester.tap(find.text('Try again'));
      await _settle(tester);
      expect(codes, [_phoneCode, _phoneCode]);
      expect(await store.phoneSecret(), _secret);
      await close(tester);
    });

    testWidgets('two quick taps on "Try again" send the code once; the dialog cannot be left meanwhile', (tester) async {
      final answer = Completer<RegisteredPhone>();
      answers = [const SharedPhoneException(SharedPhoneError.network), answer.future];
      await open(tester, scan: sharedCode);
      await scanAndConfirm(tester);
      final again = tester.widget<FilledButton>(find.byKey(const Key('register-again'))).onPressed!;
      again();
      again();
      await _settle(tester);
      expect(codes, hasLength(2));
      await tester.binding.handlePopRoute();
      await _settle(tester);
      expect(find.text('Registering this device…'), findsOneWidget);
      answer.complete(RegisteredPhone(secret: _secret, name: 'Shelf 1'));
      await _settle(tester);
      expect(await store.phoneSecret(), _secret);
      await close(tester);
    });

    testWidgets('killed in the middle of a setup: no secret stays', (tester) async {
      await store.save(_parse({'phone': 'shelf'}), phoneSecret: _secret);
      await store.setMode(AppMode.none);
      await open(tester);
      expect(find.text('Scan QR code'), findsOneWidget);
      expect(await store.phoneSecret(), isNull);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('an older code without a one-time code: shared as before, email sign-in', (tester) async {
      await open(tester, scan: _code({'phone': 'shelf'}));
      await scanAndConfirm(tester);
      expect(codes, isEmpty);
      expect(find.byType(ShiftHome), findsOneWidget);
      expect((await store.load())!.phone, PhoneKind.shelf);
      expect(await store.phoneSecret(), isNull);
      await close(tester);
    });

    testWidgets('changed to personal before setup: the code is not used', (tester) async {
      await open(tester, scan: sharedCode);
      await scanAndConfirm(tester, kind: 'Personal device');
      expect(codes, isEmpty);
      expect((await store.load())!.phone, PhoneKind.personal);
      expect(await store.phoneSecret(), isNull);
      await close(tester);
    });

    testWidgets('changing a registered phone to personal asks first, then deletes the secret', (tester) async {
      await store.save(_parse({'phone': 'shelf'}), phoneSecret: _secret);
      await open(tester);
      Future<void> toggle() async {
        await tester.tap(find.byIcon(Icons.more_vert));
        await _settle(tester);
        await tester.tap(find.text('Shared device'));
        await _settle(tester);
      }

      await toggle();
      expect(find.text('Change to a personal device?'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await _settle(tester);
      expect(await store.phoneSecret(), _secret);
      expect((await store.load())!.phone, PhoneKind.shelf);
      await toggle();
      await tester.tap(find.byKey(const Key('personal-phone')));
      await _settle(tester);
      expect(await store.phoneSecret(), isNull);
      expect((await store.load())!.phone, PhoneKind.personal);
      // Back to shared: no question, and still no secret.
      await toggle();
      expect((await store.load())!.phone, PhoneKind.shelf);
      expect(await store.phoneSecret(), isNull);
      await close(tester);
    });
  });
}

/// Real time for the phone's storage and Supabase's start, then the frames.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Without the plugins of the background service.
class _NoTracking extends TrackingController {
  @override
  Future<void> init() async => config = await store.load();

  @override
  Future<void> stop() async {}
}

class _NoPolicy implements AppVersionPolicy {
  @override
  Future<PolicyBuilds?> builds({required String app, required String platform}) async => null;

  @override
  void close() {}
}
