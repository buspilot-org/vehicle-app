import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:traccar_client_sdk/traccar_client_sdk.dart' as sdk;

import '../device/device_channel.dart';
import '../tracking/tracking_permissions.dart';
import 'system_check.dart';

/// The engine's check (with the signed-in person's access token) and
/// `record_shift_check` in Supabase.
class SupabaseSystemCheckApi implements SystemCheckApi {
  SupabaseSystemCheckApi(this._client, {required String positionsUrl, http.Client? httpClient})
    : _engine = engineBaseFromPositionsUrl(positionsUrl),
      _http = httpClient ?? http.Client();

  final SupabaseClient _client;
  final String _engine;
  final http.Client _http;

  @override
  Future<EngineCheck> engineCheck(String vehicleId, String language) async {
    if (_engine.isEmpty) throw const EngineCheckException(null);
    var res = await _get(vehicleId, await _token(refresh: false));
    // An access token that expired while the app was in the background.
    if (res.statusCode == 401) res = await _get(vehicleId, await _token(refresh: true));
    if (res.statusCode != 200) throw EngineCheckException(res.statusCode);
    try {
      final body = jsonDecode(utf8.decode(res.bodyBytes));
      if (body is! Map) throw const FormatException('not an object');
      return EngineCheck.fromJson(body.cast<String, Object?>(), language);
    } on Object {
      // Not the engine's answer (for example a Wi-Fi login page): no connection.
      throw const EngineCheckException(null);
    }
  }

  Future<String?> _token({required bool refresh}) => engineAccessToken(_client, refresh: refresh);

  Future<http.Response> _get(String vehicleId, String? token) async {
    if (token == null) throw const EngineCheckException(401);
    try {
      return await _http
          .get(Uri.parse('$_engine/v1/staff/vehicles/${Uri.encodeComponent(vehicleId)}/check'), headers: {'Authorization': 'Bearer $token'})
          .timeout(const Duration(seconds: 8));
    } on EngineCheckException {
      rethrow;
    } on Object {
      // Offline, TLS failure (captive portals), timeout.
      throw const EngineCheckException(null);
    }
  }

  @override
  Future<void> recordResult(String shiftId, Map<String, Object?> result) async {
    await _client.rpc<dynamic>('record_shift_check', params: {'p_shift_id': shiftId, 'p_result': result});
  }
}

/// The signed-in person's access token for the engine; [refresh] gets a new
/// one (after a `401`). Null when signed out.
Future<String?> engineAccessToken(SupabaseClient client, {required bool refresh}) async {
  final session = client.auth.currentSession;
  if (session == null) return null;
  if (refresh || session.isExpired) {
    try {
      return (await client.auth.refreshSession()).session?.accessToken;
    } on Object {
      return refresh ? null : session.accessToken;
    }
  }
  return session.accessToken;
}

/// Permissions and battery from Android; the test position from the SDK.
class DevicePhoneChecks implements PhoneChecks {
  DevicePhoneChecks({this.permissions = const TrackingPermissions(), DeviceChannel? device, sdk.TraccarClientSdk? traccar})
    : _device = device ?? DeviceChannel(),
      _sdk = traccar ?? sdk.TraccarClientSdk();

  final TrackingPermissions permissions;
  final DeviceChannel _device;
  final sdk.TraccarClientSdk _sdk;

  @override
  Future<PhoneStatus> status() async {
    final p = await permissions.check();
    final battery = await _device.readBattery().catchError((Object _) => null);
    return PhoneStatus(
      locationOk: p.locationServiceOn && p.locationWhileInUse && p.locationAlwaysGranted,
      backgroundOk: p.batteryOptimizationOff,
      batteryLevel: battery?.level,
      charging: battery?.isPlugged ?? false,
    );
  }

  @override
  Future<bool> sendTestPosition() async {
    try {
      return await _sdk.requestPosition().timeout(const Duration(seconds: 15));
    } on Exception {
      return false;
    }
  }
}
