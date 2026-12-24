import 'dart:convert';
import 'dart:io';

import 'package:buspilot_vehicle/src/shift/staff_card.dart';
import 'package:flutter_test/flutter_test.dart';

final _phone = 'ab' * 32;
const _card = 'ABCDEFGHJKLMNPQRSTUVWXYZ23';

/// The card's QR code and the calls to `card-sign-in` (vehicle-app#204),
/// against a real local server: what counts as sent decides whether a PIN
/// may be sent again.
void main() {
  test('reads a staff card and nothing else', () {
    String code([Map<String, Object?> extra = const {}]) => jsonEncode({'t': 'buspilot-card', 'v': 1, 'c': _card, ...extra});
    expect(StaffCard.tryParse(code())!.secret, _card);
    expect('${StaffCard.tryParse(code())}', isNot(contains(_card)));
    for (final other in ['', 'x', '[]', '"a"', code({'t': 'buspilot-setup'}), code({'v': 2}), code({'c': 'short'}), code({'c': '${_card.substring(1)}I'}), code({'c': 1})]) {
      expect(StaffCard.tryParse(other), isNull, reason: other);
    }
  });

  test('PINs the server refuses are known before the second time', () {
    for (final easy in ['0000', '1234', '7890', '8901', '9876', '1098', '1212', '1940', '1999', '2029']) {
      expect(pinTooEasy(easy), isTrue, reason: easy);
    }
    for (final fine in ['1939', '2030', '4071', '1221', '0123'.replaceFirst('0', '5')]) {
      expect(pinTooEasy(fine), isFalse, reason: fine);
    }
  });

  group('card-sign-in', () {
    late HttpServer server;
    late HttpStaffCardApi api;
    late List<Map<String, dynamic>> bodies;
    late Future<void> Function(HttpRequest req) answer;

    /// Only a PIN change sends the person's session.
    late String? authorization;

    Future<void> reply(HttpRequest r, int status, Object body) async {
      r.response.statusCode = status;
      r.response.write(body is String ? body : jsonEncode(body));
      await r.response.close();
    }

    setUp(() async {
      // Not the test framework's stand-in client.
      HttpOverrides.global = null;
      bodies = [];
      authorization = null;
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((r) async {
        expect(r.uri.path, '/functions/v1/card-sign-in');
        expect(r.headers.value('apikey'), 'sb_publishable_test');
        expect(r.headers.value('authorization'), authorization);
        bodies.add(jsonDecode(await utf8.decodeStream(r)) as Map<String, dynamic>);
        await answer(r);
      });
      api = HttpStaffCardApi(
        supabaseUrl: 'http://127.0.0.1:${server.port}/',
        publishableKey: 'sb_publishable_test',
        answerTimeout: const Duration(seconds: 2),
      );
    });
    tearDown(() => server.close(force: true));

    Future<CardSession> pin({bool Function()? mayGo}) => api.signIn(phoneSecret: _phone, cardSecret: _card, pin: '4071', mayGo: mayGo ?? () => true);
    Future<CardException> refused(Future<Object?> f) async {
      try {
        await f;
      } on CardException catch (e) {
        expect('$e', isNot(anyOf(contains(_card), contains(_phone), contains('4071'))));
        return e;
      }
      throw StateError('no error');
    }

    test('asks what to type', () async {
      answer = (r) => reply(r, 200, {'next': 'start_code'});
      expect(await api.next(phoneSecret: _phone, cardSecret: _card), CardNext.startCode);
      answer = (r) => reply(r, 200, {'next': 'pin'});
      expect(await api.next(phoneSecret: _phone, cardSecret: _card), CardNext.pin);
      expect(bodies.last, {'phone_secret': _phone, 'card_secret': _card});
    });

    test('signs in with the PIN, or the start code and the new PIN', () async {
      answer = (r) => reply(r, 200, {'session': {'access_token': 'a', 'refresh_token': 'r', 'expires_at': 1}});
      final s = await pin();
      expect((s.accessToken, s.refreshToken), ('a', 'r'));
      expect(bodies.last, {'phone_secret': _phone, 'card_secret': _card, 'pin': '4071'});
      await api.signIn(phoneSecret: _phone, cardSecret: _card, startCode: '123456', newPin: '4071', mayGo: () => true);
      expect(bodies.last, {'phone_secret': _phone, 'card_secret': _card, 'start_code': '123456', 'new_pin': '4071'});
    });

    test('changes the PIN with the session of the person signed in', () async {
      Future<void> change(String token) => api.changePin(phoneSecret: _phone, cardSecret: _card, pin: '4071', newPin: '8260', sessionToken: token, mayGo: () => true);
      answer = (r) => reply(r, 200, {'changed': true});
      authorization = 'Bearer x.y.z';
      await change('x.y.z');
      expect(bodies.last, {'phone_secret': _phone, 'card_secret': _card, 'pin': '4071', 'new_pin': '8260'});
      answer = (r) => reply(r, 403, {'error': 'wrong_pin'});
      expect((await refused(change('x.y.z'))).error, CardError.wrongPin);
      // An answer that does not say so: it is not known.
      answer = (r) => reply(r, 200, {});
      expect((await refused(change('x.y.z'))).error, CardError.lost);
    });

    test('every answer of the server', () async {
      final answers = {
        'phone_not_registered': (403, CardError.phoneNotRegistered),
        'card_not_valid': (403, CardError.cardNotValid),
        'locked': (403, CardError.locked),
        'wrong_pin': (403, CardError.wrongPin),
        'wrong_start_code': (403, CardError.wrongStartCode),
        'start_code_ended': (403, CardError.startCodeEnded),
        'use_email': (403, CardError.useEmail),
        'pin_needed': (409, CardError.pinNeeded),
        'start_code_needed': (409, CardError.startCodeNeeded),
        'pin_too_easy': (422, CardError.pinTooEasy),
        'busy': (503, CardError.busy),
        'failed': (500, CardError.failed),
        'invalid_request': (400, CardError.failed),
      };
      for (final MapEntry(key: name, value: (status, error)) in answers.entries) {
        answer = (r) => reply(r, status, {'error': name});
        expect((await refused(pin())).error, error, reason: name);
      }
      answer = (r) => reply(r, 429, {'error': 'waiting', 'retry_after': 840});
      final e = await refused(pin());
      expect((e.error, e.wait), (CardError.waiting, const Duration(minutes: 14)));
    });

    test('no connection: nothing was sent', () async {
      await server.close(force: true);
      expect((await refused(pin())).error, CardError.notSent);
    });

    test('not wanted any more once connected: nothing is sent', () async {
      answer = (r) => reply(r, 200, {});
      expect((await refused(pin(mayGo: () => false))).error, CardError.notSent);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(bodies, isEmpty);
    });

    test('a page of a proxy while only asking: there is signal, so busy', () async {
      answer = (r) => reply(r, 502, '<html>');
      expect((await refused(api.next(phoneSecret: 'p', cardSecret: 'c'))).error, CardError.busy);
    });

    test('sent, but the connection breaks, nothing comes, or a page of a proxy: lost', () async {
      answer = (r) async => (await r.response.detachSocket(writeHeaders: false)).destroy();
      expect((await refused(pin())).error, CardError.lost);
      answer = (r) => reply(r, 502, '<html>');
      expect((await refused(pin())).error, CardError.lost);
      answer = (r) => reply(r, 200, '<html>');
      expect((await refused(pin())).error, CardError.lost);
      answer = (_) async {};
      expect((await refused(pin())).error, CardError.lost);
      expect(bodies, hasLength(4));
    });
  });
}
