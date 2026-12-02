import 'dart:async';
import 'dart:convert';

import 'package:buspilot_vehicle/src/setup/account_sign_in_screen.dart';
import 'package:buspilot_vehicle/src/setup/service_config.dart';
import 'package:buspilot_vehicle/src/setup/setup_payload.dart';
import 'package:buspilot_vehicle/src/setup/setup_screen.dart';
import 'package:buspilot_vehicle/src/shift/shift_api.dart';
import 'package:buspilot_vehicle/src/shift/shift_models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/localized_app.dart';
import '../helpers/shift_fakes.dart';

/// Sign in first; the setup code only for shared phones (vehicle-app#82).
void main() {
  group('service config', () {
    final text = jsonEncode({
      'supabaseUrl': 'https://example.supabase.co/',
      'supabaseKey': 'sb_publishable_test',
      'positionsUrl': 'https://engine.example.org/v1/positions',
    });

    test('none without a build value, or with an invalid one', () {
      expect(parseService('', allowHttp: false), isNull);
      expect(parseService('not json', allowHttp: false), isNull);
      expect(parseService('[]', allowHttp: false), isNull);
      expect(parseService(jsonEncode({'supabaseUrl': 'https://example.supabase.co'}), allowHttp: false), isNull);
      final secret = jsonEncode({
        'supabaseUrl': 'https://example.supabase.co',
        'supabaseKey': 'sb_secret_x',
        'positionsUrl': 'https://engine.example.org/v1/positions',
      });
      expect(parseService(secret, allowHttp: false), isNull);
    });

    test('http only where allowed (debug builds, a local stack)', () {
      final local = jsonEncode({
        'supabaseUrl': 'http://10.0.2.2:54321',
        'supabaseKey': 'sb_publishable_test',
        'positionsUrl': 'http://10.0.2.2:8080/v1/positions',
      });
      expect(parseService(local, allowHttp: false), isNull);
      expect(parseService(local, allowHttp: true)!.supabaseUrl, 'http://10.0.2.2:54321');
    });

    test('the setup for an operator is that of its setup code, for a personal phone', () {
      final s = parseService(text, allowHttp: false)!;
      final p = s.setupFor(operatorId: operatorId.toUpperCase(), operatorName: 'Kita Bus');
      expect(
        p,
        const SetupPayload(
          supabaseUrl: 'https://example.supabase.co',
          supabaseKey: 'sb_publishable_test',
          traccarUrl: 'https://engine.example.org/v1/positions',
          operatorId: operatorId,
          operatorName: 'Kita Bus',
        ),
      );
    });
  });

  group('staff operators', () {
    test('a row with its operator; the name in the language, else ja, en, any', () {
      final op = StaffOperator.fromRow({
        'role': 'driver',
        'operator': {
          'id': operatorId,
          'name': {'ja': '北野バス', 'en': 'Kitano Bus', 'de': ' '},
        },
      })!;
      expect(op.role, StaffRole.driver);
      expect(op.name('en'), 'Kitano Bus');
      expect(op.name('ja'), '北野バス');
      expect(op.name('vi'), '北野バス');
      expect(op.names.containsKey('de'), isFalse);
      final onlyEn = StaffOperator.fromRow({
        'role': 'owner',
        'operator': {
          'id': operatorId,
          'name': {'en': 'Kitano Bus'},
        },
      })!;
      expect(onlyEn.name('ja'), 'Kitano Bus');
    });

    test('rows without a known role or operator are left out', () {
      expect(StaffOperator.fromRow({'role': 'rider', 'operator': {'id': operatorId}}), isNull);
      expect(StaffOperator.fromRow({'role': 'driver', 'operator': null}), isNull);
    });
  });

  group('first screen', () {
    Future<List<String>> pump(WidgetTester tester, {required bool service}) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.75;
      addTearDown(tester.view.reset);
      final taps = <String>[];
      await tester.pumpWidget(
        localizedApp(
          SetupScreen(
            allowHttp: false,
            onSetUp: (_) async {},
            onFixed: (_) async {},
            onDedicated: () async {},
            onSignIn: service ? () async => taps.add('email') : null,
            scan: (_) async => null,
          ),
          branded: true,
        ),
      );
      await tester.pump();
      return taps;
    }

    testWidgets('with a service: sign in with email first, the QR code for shared phones', (tester) async {
      final taps = await pump(tester, service: true);
      expect(find.text('Sign in to start'), findsOneWidget);
      final signIn = find.widgetWithText(FilledButton, 'Sign in with email');
      expect(signIn, findsOneWidget);
      // The QR code is the second way, not a filled button.
      expect(find.widgetWithText(FilledButton, 'Scan QR code'), findsNothing);
      expect(find.byKey(const Key('setup-scan')), findsOneWidget);
      expect(find.text('A phone for several drivers'), findsOneWidget);
      // The email way comes first on the screen.
      expect(tester.getTopLeft(signIn).dy, lessThan(tester.getTopLeft(find.byKey(const Key('setup-scan'))).dy));
      await tester.tap(signIn);
      await tester.pump();
      expect(taps, ['email']);
    });

    testWidgets('while a sign-in starts, its buttons are off (no second screen)', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.75;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        localizedApp(
          SetupScreen(
            allowHttp: false,
            onSetUp: (_) async {},
            onFixed: (_) async {},
            onDedicated: () async {},
            onSignIn: () async {},
            onReviewSignIn: () async {},
            busy: true,
          ),
          branded: true,
        ),
      );
      await tester.pump();
      expect(tester.widget<ButtonStyleButton>(find.byKey(const Key('setup-sign-in'))).onPressed, isNull);
      // The code from Office stays usable.
      expect(tester.widget<ButtonStyleButton>(find.byKey(const Key('setup-scan'))).onPressed, isNotNull);
      await tester.scrollUntilVisible(find.byKey(const Key('setup-app-review')), 100);
      expect(tester.widget<ButtonStyleButton>(find.byKey(const Key('setup-app-review'))).onPressed, isNull);
    });

    testWidgets('without a service: the QR code from Office, as before', (tester) async {
      await pump(tester, service: false);
      expect(find.text('Sign in with email'), findsNothing);
      expect(find.text('Sign in to start'), findsNothing);
      expect(find.widgetWithText(FilledButton, 'Scan QR code'), findsOneWidget);
      expect(find.text('Connect to your bus company or school'), findsOneWidget);
      await tester.scrollUntilVisible(find.byKey(const Key('setup-dedicated')), 100);
      expect(find.byKey(const Key('setup-dedicated')), findsOneWidget);
    });
  });

  group('account sign-in', () {
    late FakeShiftApi api;
    late List<Object?> results;

    const kita = StaffOperator(id: operatorId, names: {'ja': '北野バス', 'en': 'Kitano Bus'}, role: StaffRole.driver);
    const minato = StaffOperator(
      id: '22222222-2222-4222-8222-222222222222',
      names: {'ja': 'みなと学園', 'en': 'Minato School'},
      role: StaffRole.editor,
    );

    setUp(() {
      api = FakeShiftApi()..user = null;
      results = [];
    });

    Future<void> open(WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.75;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        localizedApp(
          Builder(
            builder: (context) => TextButton(
              onPressed: () async => results.add(
                await Navigator.of(context).push<StaffOperator>(MaterialPageRoute(builder: (_) => AccountSignInScreen(api: api))),
              ),
              child: const Text('open'),
            ),
          ),
          branded: true,
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    Future<void> signIn(WidgetTester tester) async {
      await tester.enterText(find.byType(TextField), 'driver@example.org');
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Send code'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '123456');
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
      await tester.pumpAndSettle();
    }

    testWidgets('one operator: straight in', (tester) async {
      api.operators = [kita];
      await open(tester);
      await signIn(tester);
      expect(api.calls, ['sendCode driver@example.org', 'verify driver@example.org 123456', 'myOperators']);
      expect(results, [kita]);
      expect(find.byType(AccountSignInScreen), findsNothing);
      expect(api.user, 'u1');
    });

    testWidgets('several operators: the person picks one', (tester) async {
      api.operators = [kita, minato];
      await open(tester);
      await signIn(tester);
      expect(find.text('Choose your bus company or school'), findsOneWidget);
      // Sorted by name, the same order at every start.
      expect(tester.getTopLeft(find.text('Kitano Bus')).dy, lessThan(tester.getTopLeft(find.text('Minato School')).dy));
      await tester.tap(find.text('Minato School'));
      await tester.pumpAndSettle();
      expect(results, [minato]);
      expect(api.user, 'u1');
      expect(api.calls, isNot(contains('signOut')));
    });

    testWidgets('no operator: ask the office, or use another address', (tester) async {
      await open(tester);
      await signIn(tester);
      expect(find.text('Not registered yet'), findsOneWidget);
      expect(find.textContaining('driver@example.org is not registered with a bus company'), findsOneWidget);
      await tester.tap(find.byKey(const Key('account-other')));
      await tester.pumpAndSettle();
      expect(api.user, isNull);
      expect(find.widgetWithText(FilledButton, 'Send code'), findsOneWidget);
      expect(results, isEmpty);
    });

    testWidgets('leaving without an operator signs out again', (tester) async {
      api.operators = [kita, minato];
      await open(tester);
      await signIn(tester);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(results, [null]);
      expect(api.user, isNull);
    });

    testWidgets('back while the operators load: nothing below closes', (tester) async {
      api
        ..user = 'u1'
        ..operators = [kita]
        ..operatorsGate = Completer<void>();
      await open(tester);
      expect(find.text('Loading…'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pump();
      api.operatorsGate!.complete();
      await tester.pumpAndSettle();
      expect(results, [null]);
      expect(find.text('open'), findsOneWidget);
      expect(api.user, isNull);
    });

    testWidgets('still signed in from before: straight to the operators', (tester) async {
      api
        ..user = 'u1'
        ..operators = [kita, minato];
      await open(tester);
      expect(find.text('Choose your bus company or school'), findsOneWidget);
      expect(api.calls, ['myOperators']);
    });

    testWidgets('no connection while loading the operators: try again', (tester) async {
      api.operators = [kita];
      api.user = 'u1';
      api.failNext = const ShiftApiException(ShiftApiError.network);
      await open(tester);
      expect(find.widgetWithText(FilledButton, 'Try again'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Try again'));
      await tester.pumpAndSettle();
      expect(results, [kita]);
    });
  });
}
