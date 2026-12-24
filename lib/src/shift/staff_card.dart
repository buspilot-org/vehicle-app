import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// The staff card (vehicle-app#204): on a registered shared phone a driver
/// signs in with the QR code of their printed card and a 4-digit PIN. The
/// `card-sign-in` Edge Function (buspilot-org/server#392) checks both and
/// opens the person's session. The same function changes the PIN
/// (vehicle-app#205).
///
/// The card's content, the PIN, the start code, the phone's secret and the
/// session's tokens are in no error, no `toString` and no log.
class StaffCard {
  const StaffCard._(this.secret);

  /// What identifies the card at the server. Never shown or logged.
  final String secret;

  static final _form = RegExp(r'^[A-HJ-NP-Z2-9]{26}$');

  /// The card in the QR code [text], or null when it is another code.
  static StaffCard? tryParse(String text) {
    try {
      final j = jsonDecode(text);
      if (j is! Map || j['t'] != 'buspilot-card' || j['v'] != 1) return null;
      final c = j['c'];
      return c is String && _form.hasMatch(c) ? StaffCard._(c) : null;
    } on FormatException {
      return null;
    }
  }
}

/// What to ask the driver for after the scan.
enum CardNext { pin, startCode }

/// Why a card sign-in did not work.
enum CardError {
  /// No connection: nothing was sent, so trying again counts no try twice.
  notSent,

  /// Sent, but no answer that can be read came back: the try may have
  /// counted. Never sent again by itself.
  lost,
  phoneNotRegistered,
  cardNotValid,
  locked,
  wrongPin,
  wrongStartCode,
  startCodeEnded,

  /// This account cannot use a card now; the email code works.
  useEmail,
  pinNeeded,
  startCodeNeeded,
  pinTooEasy,

  /// Too many wrong tries: [CardException.wait].
  waiting,

  /// The right PIN or start code, but no session this time.
  busy,
  failed,
}

class CardException implements Exception {
  const CardException(this.error, [this.wait]);

  final CardError error;

  /// With [CardError.waiting]: how long.
  final Duration? wait;

  @override
  String toString() => 'CardException($error)';
}

/// The tokens of the session a card opened.
class CardSession {
  const CardSession({required this.accessToken, required this.refreshToken});

  final String accessToken;
  final String refreshToken;
}

/// The calls of the card sign-in; widget tests use a fake. All throw
/// [CardException] and nothing else.
abstract class StaffCardApi {
  /// What to ask for with this card. Counts as no try.
  Future<CardNext> next({required String phoneSecret, required String cardSecret});

  /// Signs in with [pin], or on the first use with [startCode] and the PIN
  /// chosen, [newPin]. [mayGo] is asked once there is a connection, right
  /// before anything is sent; false: not sent ([CardError.notSent]).
  Future<CardSession> signIn({
    required String phoneSecret,
    required String cardSecret,
    String? pin,
    String? startCode,
    String? newPin,
    required bool Function() mayGo,
  });

  /// Changes [pin] to [newPin]. The server ends the card's sessions but the
  /// one of [sessionToken], a valid access token. [mayGo]: as in [signIn].
  Future<void> changePin({
    required String phoneSecret,
    required String cardSecret,
    required String pin,
    required String newPin,
    required String sessionToken,
    required bool Function() mayGo,
  });
}

/// The `card-sign-in` Edge Function of the service at [supabaseUrl].
///
/// With `dart:io` directly: its `openUrl` tells "no connection, nothing
/// sent" from "sent, but no answer", which decides whether a PIN may be sent
/// again.
class HttpStaffCardApi implements StaffCardApi {
  HttpStaffCardApi({
    required String supabaseUrl,
    required this.publishableKey,
    this.connectTimeout = const Duration(seconds: 10),
    this.answerTimeout = const Duration(seconds: 30),
  }) : _uri = Uri.parse('${supabaseUrl.replaceFirst(RegExp(r'/+$'), '')}/functions/v1/card-sign-in');

  final Uri _uri;
  final String publishableKey;
  final Duration connectTimeout;

  /// The function answers slowly on purpose, and opening a session takes it
  /// several steps.
  final Duration answerTimeout;

  @override
  Future<CardNext> next({required String phoneSecret, required String cardSecret}) async {
    final Map<String, dynamic> j;
    try {
      j = await _post({'phone_secret': phoneSecret, 'card_secret': cardSecret}, () => true);
    } on _GatewayAnswer {
      // There is signal, and nothing was counted.
      throw const CardException(CardError.busy);
    }
    return switch (j['next']) {
      'pin' => CardNext.pin,
      'start_code' => CardNext.startCode,
      _ => throw const CardException(CardError.failed),
    };
  }

  @override
  Future<CardSession> signIn({
    required String phoneSecret,
    required String cardSecret,
    String? pin,
    String? startCode,
    String? newPin,
    required bool Function() mayGo,
  }) async {
    final j = await _post({
      'phone_secret': phoneSecret,
      'card_secret': cardSecret,
      'pin': ?pin,
      'start_code': ?startCode,
      'new_pin': ?newPin,
    }, mayGo);
    final s = j['session'];
    final access = s is Map ? s['access_token'] : null;
    final refresh = s is Map ? s['refresh_token'] : null;
    if (access is! String || access.isEmpty || refresh is! String || refresh.isEmpty) throw const CardException(CardError.lost);
    return CardSession(accessToken: access, refreshToken: refresh);
  }

  @override
  Future<void> changePin({
    required String phoneSecret,
    required String cardSecret,
    required String pin,
    required String newPin,
    required String sessionToken,
    required bool Function() mayGo,
  }) async {
    final j = await _post({'phone_secret': phoneSecret, 'card_secret': cardSecret, 'pin': pin, 'new_pin': newPin}, mayGo, sessionToken: sessionToken);
    if (j['changed'] != true) throw const CardException(CardError.lost);
  }

  Future<Map<String, dynamic>> _post(Map<String, String> body, bool Function() mayGo, {String? sessionToken}) async {
    // A new connection each time: one kept open may be dead by now, and
    // that would show only after sending.
    final client = HttpClient()..connectionTimeout = connectTimeout;
    try {
      final HttpClientRequest req;
      try {
        // With its own limit: the secure connection comes after the plain one.
        req = await client.postUrl(_uri).timeout(connectTimeout * 2);
      } on Object {
        throw const CardException(CardError.notSent);
      }
      if (!mayGo()) {
        req.abort();
        throw const CardException(CardError.notSent);
      }
      final int status;
      final String text;
      try {
        final bytes = utf8.encode(jsonEncode(body));
        req.headers
          ..set('apikey', publishableKey)
          ..contentType = ContentType.json
          ..contentLength = bytes.length;
        if (sessionToken != null) req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $sessionToken');
        req.add(bytes);
        (status, text) = await () async {
          final res = await req.close();
          return (res.statusCode, await utf8.decodeStream(res));
        }().timeout(answerTimeout);
      } on Object {
        throw const CardException(CardError.lost);
      }
      return _read(status, text);
    } finally {
      client.close(force: true);
    }
  }

  static Map<String, dynamic> _read(int status, String text) {
    Object? j;
    try {
      j = jsonDecode(text);
    } on FormatException {
      // A gateway's page, not the function's answer.
      throw status == 429 ? const CardException(CardError.busy) : const _GatewayAnswer();
    }
    if (status == 200 && j is Map<String, dynamic>) return j;
    final retry = j is Map ? j['retry_after'] : null;
    throw switch (j is Map ? j['error'] : null) {
      'phone_not_registered' => const CardException(CardError.phoneNotRegistered),
      'card_not_valid' => const CardException(CardError.cardNotValid),
      'locked' => const CardException(CardError.locked),
      'wrong_pin' => const CardException(CardError.wrongPin),
      'wrong_start_code' => const CardException(CardError.wrongStartCode),
      'start_code_ended' => const CardException(CardError.startCodeEnded),
      'use_email' => const CardException(CardError.useEmail),
      'pin_needed' => const CardException(CardError.pinNeeded),
      'start_code_needed' => const CardException(CardError.startCodeNeeded),
      'pin_too_easy' => const CardException(CardError.pinTooEasy),
      'waiting' => CardException(CardError.waiting, Duration(seconds: retry is num ? retry.ceil() : 0)),
      'busy' => const CardException(CardError.busy),
      _ when status == 429 || status == 503 => const CardException(CardError.busy),
      _ when status > 500 => const _GatewayAnswer(),
      _ => const CardException(CardError.failed),
    };
  }
}

/// Something before the function answered: whether the function got the
/// request is not known.
class _GatewayAnswer extends CardException {
  const _GatewayAnswer() : super(CardError.lost);
}

/// Whether [pin] is one the server refuses as too easy (the same rule, said
/// before the driver types it a second time): one digit four times, a run up
/// or down, a repeated pair, a year from 1940 to 2029.
bool pinTooEasy(String pin) {
  if ('01234567890123'.contains(pin) || '32109876543210'.contains(pin)) return true;
  if (pin.substring(0, 2) == pin.substring(2)) return true;
  final n = int.parse(pin);
  return n >= 1940 && n <= 2029;
}
