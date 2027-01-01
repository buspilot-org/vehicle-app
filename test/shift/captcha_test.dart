import 'dart:async';

import 'package:buspilot_vehicle/src/shift/review_sign_in_screen.dart';
import 'package:buspilot_vehicle/src/shift/shift_api.dart';
import 'package:buspilot_vehicle/src/shift/sign_in_screen.dart';
import 'package:buspilot_vehicle/src/ui/captcha_view.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show AuthApiException;

import '../helpers/ja_text.dart';
import '../helpers/localized_app.dart';

/// The captcha before the email code request and the review sign-in
/// (vehicle-app#92).
void main() {
  const siteKey = '1x00000000000000000000AA';

  /// A stand-in for [TurnstileView]: answers each new box with the next of
  /// [outcomes] (a token, null for "no token", 'offline' for a page that
  /// could not load, 'wait' for never), after one frame.
  late List<String?> outcomes;
  late List<String> seen;
  Widget fakeCaptcha(
    BuildContext context, {
    required String siteKey,
    required String language,
    required bool dark,
    required void Function(String token) onToken,
    required void Function({bool offline}) onFailed,
  }) {
    return _FakeCaptcha(
      onStart: () {
        seen.add('$siteKey $language');
        final next = outcomes.removeAt(0);
        switch (next) {
          case null:
            onFailed();
          case 'offline':
            onFailed(offline: true);
          case 'wait':
            break;
          default:
            onToken(next);
        }
      },
    );
  }

  setUp(() {
    outcomes = [];
    seen = [];
  });

  /// Sends a code from [EmailCodeForm] with [sendCode].
  Future<void> send(
    WidgetTester tester,
    Future<void> Function(String email, {String? captchaToken}) sendCode, {
    String key = siteKey,
    Locale locale = const Locale('en'),
    bool settle = true,
  }) async {
    await tester.pumpWidget(
      localizedApp(
        Scaffold(
          body: EmailCodeForm(
            sendCode: sendCode,
            verifyCode: (_, _) async {},
            captchaSiteKey: key,
            captchaView: fakeCaptcha,
          ),
        ),
        locale: locale,
        branded: true,
      ),
    );
    await tester.enterText(find.byType(TextField), 'driver@example.org');
    await tester.pump();
    await tester.tap(find.byType(FilledButton));
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump();
      await tester.pump();
    }
  }

  testWidgets('without a site key: no captcha, no token', (tester) async {
    final tokens = <String?>[];
    await send(tester, (email, {captchaToken}) async => tokens.add(captchaToken), key: '');
    expect(seen, isEmpty);
    expect(tokens, [null]);
    expect(find.text('Code from the email'), findsOneWidget);
  });

  testWidgets('with a site key: the code request carries a fresh token', (tester) async {
    outcomes = ['t1'];
    final tokens = <String?>[];
    await send(tester, (email, {captchaToken}) async => tokens.add(captchaToken));
    expect(seen, ['$siteKey en']);
    expect(tokens, ['t1']);
    // On to the code; the captcha is gone.
    expect(find.byType(_FakeCaptcha), findsNothing);
    expect(find.text('Code from the email'), findsOneWidget);
  });

  testWidgets('a refused token is replaced once', (tester) async {
    outcomes = ['t1', 't2'];
    final tokens = <String?>[];
    await send(tester, (email, {captchaToken}) async {
      tokens.add(captchaToken);
      if (tokens.length == 1) throw const ShiftApiException(ShiftApiError.captchaFailed);
    });
    expect(tokens, ['t1', 't2']);
    expect(find.text('Code from the email'), findsOneWidget);
  });

  testWidgets('refused twice: says so plainly and stays on the address', (tester) async {
    outcomes = ['t1', 't2'];
    final tokens = <String?>[];
    await send(tester, locale: const Locale('ja'), (email, {captchaToken}) async {
      tokens.add(captchaToken);
      throw const ShiftApiException(ShiftApiError.captchaFailed);
    });
    expect(tokens, ['t1', 't2']);
    expect(findTextContaining('確認がうまくいきませんでした'), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
    expect(find.text('driver@example.org'), findsOneWidget);
  });

  testWidgets('no token at all (offline, blocked): no request, a plain message', (tester) async {
    outcomes = [null];
    final tokens = <String?>[];
    await send(tester, (email, {captchaToken}) async => tokens.add(captchaToken));
    expect(tokens, isEmpty);
    expect(find.text('The check did not work. Please press the button again.'), findsOneWidget);
  });

  testWidgets('the captcha page cannot load: the no-connection message', (tester) async {
    outcomes = ['offline'];
    final tokens = <String?>[];
    await send(tester, (email, {captchaToken}) async => tokens.add(captchaToken));
    expect(tokens, isEmpty);
    expect(find.text("No connection right now. Please check the device's signal and try again."), findsOneWidget);
  });

  testWidgets('while the check runs: a progress line, and the keyboard is closed', (tester) async {
    outcomes = ['wait'];
    await send(tester, settle: false, (email, {captchaToken}) async {});
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    expect(FocusManager.instance.primaryFocus?.context?.widget, isNot(isA<EditableText>()));
  });

  testWidgets('captcha on for the project but no site key in this build: update the app or ask the office', (tester) async {
    await send(tester, key: '', (email, {captchaToken}) async {
      throw const ShiftApiException(ShiftApiError.captchaFailed);
    });
    expect(find.textContaining('You cannot sign in with this version of the app'), findsOneWidget);
  });

  testWidgets('the form is gone when the first token is refused: no new captcha, no error', (tester) async {
    outcomes = ['t1', 't2'];
    final answer = Completer<void>();
    await send(tester, (email, {captchaToken}) => answer.future);
    await tester.pumpWidget(const SizedBox());
    answer.completeError(const ShiftApiException(ShiftApiError.captchaFailed));
    await tester.pumpAndSettle();
    expect(seen, hasLength(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('the review screen can be left while the check waits', (tester) async {
    outcomes = ['wait'];
    await tester.pumpWidget(
      localizedApp(
        Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => ReviewSignInScreen(
                    signIn: (email, password, {captchaToken}) async {},
                    captchaSiteKey: siteKey,
                    captchaView: fakeCaptcha,
                  ),
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
        branded: true,
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('review-email')), 'review@example.org');
    await tester.enterText(find.byKey(const Key('review-password')), 'pw');
    await tester.pump();
    await tester.tap(find.byType(FilledButton));
    await tester.pump();
    await tester.pump();
    expect(find.byType(_FakeCaptcha), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('open'), findsOneWidget);
  });

  group('Supabase Auth errors', () {
    test('captcha_failed is not a wrong code', () {
      expect(
        SupabaseShiftApi.authError(const AuthApiException('captcha protection: request disallowed', statusCode: '400', code: 'captcha_failed')).error,
        ShiftApiError.captchaFailed,
      );
    });

    test('an expired code and a plain 400 are a wrong code; 429 is a wait', () {
      expect(SupabaseShiftApi.authError(const AuthApiException('x', statusCode: '403', code: 'otp_expired')).error, ShiftApiError.invalidCode);
      expect(SupabaseShiftApi.authError(const AuthApiException('x', statusCode: '400')).error, ShiftApiError.invalidCode);
      expect(SupabaseShiftApi.authError(const AuthApiException('x', statusCode: '429')).error, ShiftApiError.rateLimited);
    });
  });

  testWidgets('other errors keep the same next step for every address', (tester) async {
    outcomes = ['t1'];
    await send(tester, (email, {captchaToken}) async {
      throw const ShiftApiException(ShiftApiError.invalidCode);
    });
    expect(find.text('Code from the email'), findsOneWidget);
  });

  testWidgets('review sign-in sends a token with the password', (tester) async {
    outcomes = ['t1'];
    final tokens = <String?>[];
    await tester.pumpWidget(
      localizedApp(
        ReviewSignInScreen(
          signIn: (email, password, {captchaToken}) async => tokens.add(captchaToken),
          captchaSiteKey: siteKey,
          captchaView: fakeCaptcha,
        ),
        branded: true,
      ),
    );
    await tester.enterText(find.byKey(const Key('review-email')), 'review@example.org');
    await tester.enterText(find.byKey(const Key('review-password')), 'pw');
    await tester.pump();
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();
    expect(tokens, ['t1']);
  });

  test('the Turnstile page reports through the channel and never retries unseen', () {
    final html = turnstileHtml(siteKey: siteKey, language: 'ja', dark: true);
    expect(html, contains('"sitekey":"$siteKey"'));
    expect(html, contains('"appearance":"interaction-only"'));
    expect(html, contains('"language":"ja"'));
    expect(html, contains('"theme":"dark"'));
    expect(html, contains('"retry":"never"'));
    expect(html, contains("send('token:'+t)"));
  });
}

class _FakeCaptcha extends StatefulWidget {
  const _FakeCaptcha({required this.onStart});

  final VoidCallback onStart;

  @override
  State<_FakeCaptcha> createState() => _FakeCaptchaState();
}

class _FakeCaptchaState extends State<_FakeCaptcha> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => widget.onStart());
  }

  @override
  Widget build(BuildContext context) => const SizedBox(width: 10, height: 10);
}
