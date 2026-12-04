import 'dart:convert';
import 'dart:math';

import 'package:buspilot_vehicle/src/setup/setup_payload.dart';
import 'package:buspilot_vehicle/src/config/tracking_config.dart';
import 'package:buspilot_vehicle/src/setup/setup_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

const _op = '6f1c2d3e-4a5b-4c6d-8e7f-001122334455';

Map<String, Object?> _code([Map<String, Object?> extra = const {}]) => {
  't': 'buspilot-setup',
  'v': 1,
  'supabaseUrl': 'https://abc.supabase.co/',
  'supabaseKey': 'sb_publishable_abc123',
  'traccarUrl': 'https://engine.example.org/v1/positions',
  'operatorId': _op.toUpperCase(),
  ...extra,
};

String _jwt(Map<String, Object?> claims) =>
    'eyJhbGciOiJIUzI1NiJ9.${base64Url.encode(utf8.encode(jsonEncode(claims))).replaceAll('=', '')}.sig';

SetupError? _errorOf(Map<String, Object?> code, {bool allowHttp = false}) {
  try {
    SetupPayload.parse(jsonEncode(code), allowHttp: allowHttp);
    return null;
  } on SetupException catch (e) {
    return e.error;
  }
}

void main() {
  group('SetupPayload', () {
    test('parses a v1 code and normalises it', () {
      final p = SetupPayload.parse(jsonEncode(_code({'operatorName': ' さくら幼稚園 ', 'phone': 'shelf', 'future': 1})), allowHttp: false);
      expect(p.supabaseUrl, 'https://abc.supabase.co');
      expect(p.supabaseKey, 'sb_publishable_abc123');
      expect(p.traccarUrl, 'https://engine.example.org/v1/positions');
      expect(p.operatorId, _op);
      expect(p.operatorName, 'さくら幼稚園');
      expect(p.phone, PhoneKind.shelf);
    });

    test('defaults to a personal phone without a name', () {
      final p = SetupPayload.parse(jsonEncode(_code()), allowHttp: false);
      expect(p.phone, PhoneKind.personal);
      expect(p.operatorName, isNull);
    });

    test('round-trips through encode', () {
      final p = SetupPayload.parse(jsonEncode(_code({'operatorName': 'A'})), allowHttp: false);
      expect(SetupPayload.parse(p.encode(), allowHttp: false), p);
    });

    test('refuses other QR codes', () {
      expect(_errorOf({'t': 'something'}), SetupError.notSetupCode);
      expect(() => SetupPayload.parse('https://example.org', allowHttp: false), throwsA(isA<SetupException>()));
      expect(() => SetupPayload.parse('[1,2]', allowHttp: false), throwsA(isA<SetupException>()));
    });

    test('asks for an update on a newer version', () {
      expect(_errorOf(_code({'v': 2})), SetupError.newerVersion);
    });

    test('refuses missing or invalid values', () {
      expect(_errorOf(_code({'operatorId': 'nope'})), SetupError.invalidValue);
      expect(_errorOf(_code({'supabaseUrl': ''})), SetupError.invalidValue);
      expect(_errorOf(_code({'traccarUrl': 'ftp://x'})), SetupError.invalidValue);
      expect(_errorOf(_code({'supabaseKey': ''})), SetupError.invalidValue);
    });

    test('never accepts a secret key', () {
      expect(_errorOf(_code({'supabaseKey': 'sb_secret_abc'})), SetupError.secretKey);
      expect(_errorOf(_code({'supabaseKey': _jwt({'role': 'service_role'})})), SetupError.secretKey);
      expect(_errorOf(_code({'supabaseKey': _jwt({'role': 'anon'})})), isNull);
    });

    test('http only in debug builds', () {
      final local = _code({'supabaseUrl': 'http://10.0.2.2:55321'});
      expect(_errorOf(local), SetupError.insecureUrl);
      expect(_errorOf(local, allowHttp: true), isNull);
    });

    test('cuts a long operator name', () {
      final p = SetupPayload.parse(jsonEncode(_code({'operatorName': 'x' * 300})), allowHttp: false);
      expect(p.operatorName!.length, SetupPayload.maxOperatorNameLength);
    });
  });

  group('SetupStore', () {
    setUp(() => SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty());

    test('makes a long, stable phone ID', () async {
      final store = SetupStore();
      final id = await store.deviceId();
      expect(isShiftDeviceId(id), isTrue);
      // The server wants 16 to 64 characters.
      expect(id.length, inInclusiveRange(16, 64));
      expect(await store.deviceId(), id);
      expect(generateShiftDeviceId(Random(1)), isNot(generateShiftDeviceId(Random(2))));
    });

    test('saves the setup and the mode; clear keeps the phone ID', () async {
      final store = SetupStore();
      expect(await store.mode(), isNull);
      expect(await store.load(), isNull);
      final p = SetupPayload.parse(jsonEncode(_code({'operatorName': 'A', 'phone': 'shelf'})), allowHttp: false);
      await store.save(p);
      expect(await store.mode(), AppMode.shifts);
      // Everything but the operator's name (vehicle-app#108).
      expect(
        await store.load(),
        SetupPayload(supabaseUrl: p.supabaseUrl, supabaseKey: p.supabaseKey, traccarUrl: p.traccarUrl, operatorId: p.operatorId, phone: p.phone),
      );
      final id = await store.deviceId();
      await store.setCurrentShiftId('s1');
      await store.setLastVehicleId('v1');
      await store.clear();
      expect(await store.load(), isNull);
      expect(await store.currentShiftId(), isNull);
      expect(await store.lastVehicleId(), isNull);
      expect(await store.deviceId(), id);
    });
  });

  group('dedicatedConfig', () {
    const shiftId = 'bpv-00000000000000000000000000000001';
    const base = TrackingConfig(serverUrl: 'https://engine.example.org/v1/positions', deviceId: shiftId);

    test('after shifts: the shift ID and address are replaced', () {
      final next = dedicatedConfig(base, shiftId)!;
      expect(next.serverUrl, '');
      expect(next.deviceId, isNot(shiftId));
      expect(next.deviceId, matches(RegExp(r'^bpv-[0-9a-f]{32}$')));
    });

    test('a dedicated phone set up again keeps its ID (entered in Office)', () {
      expect(dedicatedConfig(base.copyWith(deviceId: 'bpv-0000000000000000000000000000000a'), shiftId), isNull);
      expect(dedicatedConfig(base.copyWith(deviceId: '12345678'), shiftId), isNull);
    });
  });
}
