import 'dart:convert';

import '../config/tracking_config.dart' show isEnginePositionsUrl;
import 'setup_payload.dart';

/// The code Office shows for a phone that stays in one bus ("Connect a phone
/// that stays in this bus", vehicle-app#34, server#50). It sets the engine's
/// position URL and the vehicle's own device ID in one step: no sign-in, no
/// Supabase key.
///
/// Format v1: `{"t":"buspilot-fixed","v":1,"positionsUrl":…,"deviceId":…,
/// "vehicleName":…,"operatorName":…}`. The names are for display only. The
/// device ID is the credential for the bus's location (Office makes it with
/// `issue_vehicle_phone_id`; "replace code" there makes a new one).
class FixedPhonePayload {
  const FixedPhonePayload({required this.positionsUrl, required this.deviceId, this.vehicleName, this.operatorName});

  static const type = 'buspilot-fixed';
  static const version = 1;
  static const maxVehicleNameLength = 60;

  final String positionsUrl;
  final String deviceId;
  final String? vehicleName;
  final String? operatorName;

  /// True if [text] is a code of this kind (any version), so a scan can be
  /// routed before it is checked.
  static bool isFixedCode(String text) => _typeOf(text) == type;

  static String? _typeOf(String text) {
    try {
      final json = jsonDecode(text.trim());
      return json is Map && json['t'] is String ? json['t'] as String : null;
    } on FormatException {
      return null;
    }
  }

  /// Parses the text of a scanned QR code. Throws [SetupException]:
  /// [SetupError.shiftCode] for the operator's setup code, so the screen can
  /// say which code to scan instead.
  factory FixedPhonePayload.parse(String text, {required bool allowHttp}) {
    Object? json;
    try {
      json = jsonDecode(text.trim());
    } on FormatException {
      throw const SetupException(SetupError.notSetupCode);
    }
    if (json is! Map<String, Object?>) throw const SetupException(SetupError.notSetupCode);
    if (json['t'] == SetupPayload.type) throw const SetupException(SetupError.shiftCode);
    if (json['t'] != type) throw const SetupException(SetupError.notSetupCode);
    final v = json['v'];
    if (v is! int || v < 1) throw const SetupException(SetupError.invalidValue, 'v');
    if (v > version) throw const SetupException(SetupError.newerVersion);
    String? str(String key) => json is Map && json[key] is String ? (json[key] as String).trim() : null;

    final url = str('positionsUrl') ?? '';
    checkSetupUrl(url, 'positionsUrl', allowHttp: allowHttp);
    // The engine's position route only; anything else would be refused by
    // the settings check and leave the phone asking for the code again.
    if (!isEnginePositionsUrl(url)) throw const SetupException(SetupError.invalidValue, 'positionsUrl');
    final id = str('deviceId') ?? '';
    if (!isFixedDeviceId(id)) throw const SetupException(SetupError.invalidValue, 'deviceId');
    return FixedPhonePayload(
      positionsUrl: url,
      deviceId: id,
      vehicleName: _name(str('vehicleName'), maxVehicleNameLength),
      operatorName: _name(str('operatorName'), SetupPayload.maxOperatorNameLength),
    );
  }

  String encode() =>
      jsonEncode({'t': type, 'v': version, 'positionsUrl': positionsUrl, 'deviceId': deviceId, 'vehicleName': ?vehicleName, 'operatorName': ?operatorName});
}

final _fixedDeviceId = RegExp(r'^[A-Za-z0-9._-]{16,64}$');

/// An ID the engine takes on its position route and the settings accept:
/// 16 to 64 letters, digits, `.`, `_` or `-` (Office makes `bpv-` and 32
/// hex characters).
bool isFixedDeviceId(String id) => _fixedDeviceId.hasMatch(id);

String? _name(String? value, int max) {
  if (value == null || value.isEmpty) return null;
  final chars = value.runes.toList();
  return chars.length > max ? String.fromCharCodes(chars.take(max)) : value;
}
