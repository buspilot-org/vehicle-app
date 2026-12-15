import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../car/car_screen.dart';
import '../ui/captcha_view.dart';
import 'shift_api.dart';

/// Gets a Turnstile token before a sign-in request (vehicle-app#92) for the
/// email code form and the review sign-in. Supabase Auth checks the token
/// when captcha is on for the project; while it is off, the token is
/// ignored. Checking the code and refreshing a session need no token.
///
/// The state shows [captchaSlot] in its build: empty, except while a token
/// is wanted, when it holds the (invisible) [TurnstileView], which shows a
/// box to tick only when Cloudflare asks for one.
mixin CaptchaHost<T extends StatefulWidget> on State<T> {
  /// The site key; empty: no captcha.
  String get captchaSiteKey;

  CaptchaViewBuilder get captchaView;

  Completer<String?>? _pending;
  int _attempt = 0;
  bool _offline = false;

  /// True while the captcha waits for a token: nothing has been sent yet,
  /// so leaving the screen is safe.
  bool get captchaWaiting => _pending != null;

  /// Runs [request] with a fresh token. A token works only once, so each
  /// try gets its own; a refused one is replaced once (it may have expired
  /// while the box waited). Throws [ShiftApiError.captchaFailed] when no
  /// token can be had or Supabase refuses the second one too, and
  /// [ShiftApiError.captchaNotSetUp] when Supabase wants a token and this
  /// build has no site key.
  Future<void> withCaptcha(Future<void> Function(String? captchaToken) request) async {
    // No web view on a car screen: sent without a token (vehicle-app#150).
    if (captchaSiteKey.isEmpty || carScreen) {
      try {
        return await request(null);
      } on ShiftApiException catch (e) {
        if (e.error == ShiftApiError.captchaFailed) throw const ShiftApiException(ShiftApiError.captchaNotSetUp);
        rethrow;
      }
    }
    // The keyboard would hide the box when Cloudflare asks for a tick.
    FocusManager.instance.primaryFocus?.unfocus();
    for (var attempt = 0; ; attempt++) {
      final token = await _token();
      if (token == null) {
        throw ShiftApiException(_offline ? ShiftApiError.network : ShiftApiError.captchaFailed);
      }
      try {
        return await request(token);
      } on ShiftApiException catch (e) {
        if (e.error != ShiftApiError.captchaFailed || attempt > 0) rethrow;
      }
    }
  }

  Future<String?> _token() {
    // Gone (the person left during the first request): no new captcha.
    if (!mounted) return Future.value();
    _offline = false;
    final pending = Completer<String?>();
    setState(() {
      _pending = pending;
      _attempt++;
    });
    return pending.future;
  }

  void _done(Completer<String?> pending, String? token) {
    if (pending.isCompleted) return;
    if (mounted && identical(_pending, pending)) setState(() => _pending = null);
    pending.complete(token);
  }

  @override
  void dispose() {
    final pending = _pending;
    _pending = null;
    if (pending != null && !pending.isCompleted) pending.complete(null);
    super.dispose();
  }

  /// The captcha while a token is wanted; nothing otherwise.
  Widget captchaSlot(BuildContext context) {
    final pending = _pending;
    if (pending == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Usually the only sign of the (invisible) check: it can take a
          // few seconds before the request is even sent.
          const LinearProgressIndicator(),
          const SizedBox(height: 16),
          KeyedSubtree(
            key: ValueKey(_attempt),
            child: captchaView(
              context,
              siteKey: captchaSiteKey,
              language: Localizations.localeOf(context).languageCode,
              dark: Theme.of(context).brightness == Brightness.dark,
              onToken: (token) => _done(pending, token),
              onFailed: ({offline = false}) {
                _offline = offline;
                _done(pending, null);
              },
            ),
          ),
        ],
      ),
    );
  }
}
