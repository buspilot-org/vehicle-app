import 'dart:async';
import 'dart:convert';

import 'package:buspilot_vehicle/src/setup/review_setup.dart';
import 'package:buspilot_vehicle/src/setup/setup_payload.dart';
import 'package:buspilot_vehicle/src/setup/setup_screen.dart';
import 'package:buspilot_vehicle/src/setup/setup_store.dart';
import 'package:buspilot_vehicle/src/shift/shift_controller.dart';
import 'package:buspilot_vehicle/src/shift/review_sign_in_screen.dart';
import 'package:buspilot_vehicle/src/shift/shift_api.dart';
import 'package:buspilot_vehicle/src/shift/shift_home.dart';
import 'package:buspilot_vehicle/src/shift/shift_models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../helpers/localized_app.dart';
import '../helpers/shift_fakes.dart';

/// Sign-in for app store reviewers (server#64).
void main() {
  final reviewText = jsonEncode({
    't': 'buspilot-setup',
    'v': 1,
    'supabaseUrl': testSetup.supabaseUrl,
    'supabaseKey': testSetup.supabaseKey,
    'traccarUrl': testSetup.traccarUrl,
    'operatorId': testSetup.operatorId,
    'operatorName': 'Kitano Demo International School',
  });

  group('review setup', () {
    test('none without a build value, or with an invalid one', () {
      expect(parseReviewSetup(''), isNull);
      expect(parseReviewSetup('  '), isNull);
      expect(parseReviewSetup('not json'), isNull);
      expect(
        parseReviewSetup(jsonEncode({'t': 'buspilot-setup', 'v': 1, 'supabaseUrl': 'http://insecure.example.org'})),
        isNull,
      );
    });

    test('http only where allowed (debug builds, a local stack)', () {
      final local = jsonEncode({
        ...jsonDecode(reviewText) as Map,
        'supabaseUrl': 'http://10.0.2.2:54321',
        'traccarUrl': 'http://10.0.2.2:8080/v1/positions',
      });
      expect(parseReviewSetup(local), isNull);
      expect(parseReviewSetup(local, allowHttp: true)!.supabaseUrl, 'http://10.0.2.2:54321');
    });

    test('a setup code text', () {
      final p = parseReviewSetup(reviewText)!;
      expect(p.operatorId, testSetup.operatorId);
      expect(p.operatorName, 'Kitano Demo International School');
    });

    test('only the same project and operator count as the review setup', () {
      final review = parseReviewSetup(reviewText);
      expect(isReviewSetup(review, testSetup), isTrue);
      expect(isReviewSetup(null, testSetup), isFalse);
      expect(isReviewSetup(review, testSetup.copyWith(phone: PhoneKind.shelf)), isTrue);
      const otherOperator = SetupPayload(
        supabaseUrl: 'https://example.supabase.co',
        supabaseKey: 'sb_publishable_test',
        traccarUrl: 'https://engine.example.org/v1/positions',
        operatorId: '22222222-2222-4222-8222-222222222222',
      );
      expect(isReviewSetup(review, otherOperator), isFalse);
      const otherProject = SetupPayload(
        supabaseUrl: 'https://other.supabase.co',
        supabaseKey: 'sb_publishable_test',
        traccarUrl: 'https://engine.example.org/v1/positions',
        operatorId: operatorId,
      );
      expect(isReviewSetup(review, otherProject), isFalse);
    });
  });

  group('setup screen', () {
    Future<List<String>> pumpSetup(WidgetTester tester, {required bool review, bool service = true}) async {
      final taps = <String>[];
      await tester.pumpWidget(
        localizedApp(
          SetupScreen(
            service: null,
            allowHttp: false,
            onSetUp: (_) async {},
            onFixed: (_) async {},
            onDedicated: () async {},
            onSignIn: service ? () async => taps.add('email') : null,
            onReviewSignIn: review ? () async => taps.add('review') : null,
          ),
          branded: true,
        ),
      );
      await tester.pump();
      return taps;
    }

    for (final service in [true, false]) {
      testWidgets('no review entry and no menu without a review setup (service: $service)', (tester) async {
        await pumpSetup(tester, review: false, service: service);
        await tester.scrollUntilVisible(find.byKey(const Key('setup-dedicated')), 100);
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('setup-app-review')), findsNothing);
        expect(find.text('For app store reviewers only (not for drivers)'), findsNothing);
        expect(find.byTooltip('Menu'), findsNothing);
      });

      testWidgets('a visible review entry on the first screen (service: $service)', (tester) async {
        final taps = await pumpSetup(tester, review: true, service: service);
        expect(find.byTooltip('Menu'), findsNothing);
        await tester.scrollUntilVisible(find.byKey(const Key('setup-app-review')), 100);
        // Last on the screen, below the one-bus phone, and says whom it is for.
        expect(
          tester.getTopLeft(find.byKey(const Key('setup-app-review'))).dy,
          greaterThan(tester.getTopLeft(find.byKey(const Key('setup-dedicated'))).dy),
        );
        expect(find.text('For app store reviewers only (not for drivers)'), findsOneWidget);
        // Still a full tap target.
        final size = tester.getSize(find.byKey(const Key('setup-app-review')));
        expect(size.height, greaterThanOrEqualTo(48));
        await tester.ensureVisible(find.byKey(const Key('setup-app-review')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('setup-app-review')));
        await tester.pump();
        expect(taps, ['review']);
      });
    }
  });

  group('review sign-in screen alone', () {
    testWidgets('closes with true once signed in', (tester) async {
      final api = FakeShiftApi()..user = null;
      Object? result = 'open';
      await tester.pumpWidget(
        localizedApp(
          Builder(
            builder: (context) => TextButton(
              onPressed: () async => result = await Navigator.of(
                context,
              ).push<bool>(MaterialPageRoute(builder: (_) => ReviewSignInScreen(signIn: api.signInWithPassword))),
              child: const Text('open'),
            ),
          ),
          branded: true,
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('review-email')), 'play-review@example.org');
      await tester.enterText(find.byKey(const Key('review-password')), 'review-secret');
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
      await tester.pumpAndSettle();
      expect(result, isTrue);
      expect(api.user, 'u1');
    });
  });

  group('sign-in screen', () {
    late FakeShiftApi api;
    late ShiftController controller;

    setUp(() {
      SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
      api = FakeShiftApi()..user = null;
    });

    Future<void> pumpHome(WidgetTester tester, {required bool review}) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.75;
      addTearDown(tester.view.reset);
      controller = ShiftController(
        api: api,
        store: SetupStore(),
        setup: testSetup,
        tracking: FakeTracking(),
        clock: () => DateTime(2026, 11, 30, 7),
      );
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        localizedApp(
          ShiftHome(controller: controller, permissions: const GrantedPermissions(), reviewSignIn: review),
          branded: true,
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('dismissing the "ended" notice keeps the code step', (tester) async {
      await pumpHome(tester, review: false);
      controller.endedElsewhere = testShift(endedAt: DateTime(2026, 11, 30, 6), how: EndedHow.automatic);
      controller.notifyListeners();
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'driver@example.org');
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Send code'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(FilledButton, 'Sign in'), findsOneWidget);
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(controller.endedElsewhere, isNull);
      // Still the code step: the code is on its way.
      expect(find.widgetWithText(FilledButton, 'Sign in'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Send code'), findsNothing);
    });

    testWidgets('no review entry on an operator\'s own setup', (tester) async {
      await pumpHome(tester, review: false);
      await tester.tap(find.byTooltip('Menu'));
      await tester.pumpAndSettle();
      expect(find.text('Sign in for app review'), findsNothing);
    });

    Future<void> openReview(WidgetTester tester) async {
      await tester.tap(find.byTooltip('Menu'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sign in for app review'));
      await tester.pumpAndSettle();
    }

    testWidgets('a wrong password says so and stays', (tester) async {
      await pumpHome(tester, review: true);
      await openReview(tester);
      await tester.enterText(find.byKey(const Key('review-email')), 'play-review@example.org');
      await tester.enterText(find.byKey(const Key('review-password')), 'wrong');
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
      await tester.pumpAndSettle();
      expect(api.calls, ['password play-review@example.org']);
      expect(find.text('The email address or password is not right. Please check them and try again.'), findsOneWidget);
      expect(api.user, isNull);
    });

    testWidgets('the review account signs in and lands on the check-in screen', (tester) async {
      await pumpHome(tester, review: true);
      await openReview(tester);
      await tester.enterText(find.byKey(const Key('review-email')), 'play-review@example.org');
      await tester.enterText(find.byKey(const Key('review-password')), 'review-secret');
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
      await tester.pumpAndSettle();
      expect(find.byType(ReviewSignInScreen), findsNothing);
      expect(find.text('Join a driver'), findsOneWidget);
      // Signed in: the review entry is gone from the menu.
      await tester.tap(find.byTooltip('Menu'));
      await tester.pumpAndSettle();
      expect(find.text('Sign in for app review'), findsNothing);
    });

    Future<void> fillAndSubmit(WidgetTester tester) async {
      await tester.enterText(find.byKey(const Key('review-email')), 'play-review@example.org');
      await tester.enterText(find.byKey(const Key('review-password')), 'review-secret');
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
      await tester.pump();
    }

    testWidgets('too many tries: wait, without talk of a code', (tester) async {
      await pumpHome(tester, review: true);
      await openReview(tester);
      api.failNext = const ShiftApiException(ShiftApiError.rateLimited);
      await fillAndSubmit(tester);
      await tester.pumpAndSettle();
      expect(find.text('Please wait a minute, then try again.'), findsOneWidget);
    });

    testWidgets('no going back while signing in; the screen closes when done', (tester) async {
      await pumpHome(tester, review: true);
      await openReview(tester);
      api.passwordGate = Completer<void>();
      await fillAndSubmit(tester);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(ReviewSignInScreen), findsOneWidget);
      api.passwordGate!.complete();
      await tester.pumpAndSettle();
      expect(find.byType(ReviewSignInScreen), findsNothing);
      expect(find.text('Join a driver'), findsOneWidget);
    });
  });
}
