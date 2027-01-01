import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:traccar_client_sdk/traccar_client_sdk.dart' as sdk;

import '../device/device_channel.dart';
import '../setup/service_config.dart';
import '../tracking/tracking_permissions.dart';
import 'system_check.dart';

/// The engine's check (with the signed-in person's access token) and
/// `record_shift_check` in Supabase (`bus_record_shift_check` on a bus
/// screen, vehicle-app#154: as the shift's driver).
class SupabaseSystemCheckApi implements SystemCheckApi {
  /// [service]: the build's service; the access token goes only to its
  /// engine ([trustedEngineBase]).
  SupabaseSystemCheckApi(
    this._client, {
    required String positionsUrl,
    required ServiceConfig? service,
    http.Client? httpClient,
    EngineTokens? tokens,
    this.busScreen = false,
  }) : _engine = trustedEngineBase(positionsUrl, service),
      _http = httpClient ?? http.Client(),
      _tokens = tokens ?? EngineTokens.of(_client);

  final SupabaseClient _client;
  final bool busScreen;
  final String _engine;
  final http.Client _http;
  final EngineTokens _tokens;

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

  Future<String?> _token({required bool refresh}) => _tokens.token(refresh: refresh);

  Future<http.Response> _get(String vehicleId, String? token, {String? shiftId}) async {
    if (token == null) throw const EngineCheckException(401);
    try {
      return await _http
          .get(Uri.parse('$_engine/v1/staff/vehicles/${Uri.encodeComponent(vehicleId)}/check${shiftId == null ? '' : '?shift=${Uri.encodeComponent(shiftId)}'}'), headers: {'Authorization': 'Bearer $token'})
          .timeout(const Duration(seconds: 8));
    } on EngineCheckException {
      rethrow;
    } on Object {
      // Offline, TLS failure (captive portals), timeout.
      throw const EngineCheckException(null);
    }
  }

  /// Whether the engine takes the positions of [shiftId]'s phone (server
  /// `GET /v1/staff/vehicles/:id/check?shift=`): the shift is open, or ended
  /// within a day. Null without a clear answer. An engine that does not say
  /// (an older one) counts as yes.
  Future<bool?> shiftFollowed(String vehicleId, String shiftId) async {
    if (_engine.isEmpty) return true;
    try {
      var res = await _get(vehicleId, await _token(refresh: false), shiftId: shiftId);
      if (res.statusCode == 401) res = await _get(vehicleId, await _token(refresh: true), shiftId: shiftId);
      if (res.statusCode != 200) return null;
      final body = jsonDecode(utf8.decode(res.bodyBytes));
      return body is Map ? body['shiftFollowed'] != false : null;
    } on Object {
      return null;
    }
  }

  @override
  Future<void> recordResult(String shiftId, Map<String, Object?> result) async {
    await _client.rpc<dynamic>(busScreen ? 'bus_record_shift_check' : 'record_shift_check', params: {'p_shift_id': shiftId, 'p_result': result});
  }
}

/// The signed-in person's access token for the engine; `refresh: true` gets
/// a new one (after a `401`). Null when signed out.
///
/// Refreshes wait for each other (vehicle-app#135): at most one a
/// [minGap], and after a failed one twice as long each time, up to
/// [maxGap]. A session that cannot be refreshed then costs a token call
/// every few minutes at most, up to every 15, instead of two every poll. A
/// refresh that works resets it; its token goes to the callers that ask
/// within the gap.
class EngineTokens {
  EngineTokens({
    required this.current,
    required this.expired,
    required this.refresh,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  factory EngineTokens.of(SupabaseClient client) => EngineTokens(
    current: () => client.auth.currentSession?.accessToken,
    expired: () => client.auth.currentSession?.isExpired ?? true,
    refresh: () async => (await client.auth.refreshSession()).session?.accessToken,
  );

  static const minGap = Duration(minutes: 1);
  static const maxGap = Duration(minutes: 15);

  /// A refresh without an answer for this long counts as failed: nothing
  /// that waits for it hangs when the signal goes.
  static const refreshTimeout = Duration(seconds: 20);

  /// The session's access token; null when signed out.
  final String? Function() current;

  /// Whether that token has expired.
  final bool Function() expired;

  /// A new token from the auth server; null or a throw when it failed.
  final Future<String?> Function() refresh;
  final DateTime Function() _clock;

  DateTime? _refreshedAt;
  int _failures = 0;

  /// The token the last refresh got; null when it failed.
  String? _refreshed;
  Future<String?>? _running;

  /// How long after the last refresh the next one may run.
  Duration get gap {
    final g = minGap * (1 << _failures.clamp(0, 4));
    return g > maxGap ? maxGap : g;
  }

  bool get _mayRefresh => _refreshedAt == null || _clock().difference(_refreshedAt!) >= gap;

  Future<String?> token({required bool refresh}) async {
    final token = current();
    if (token == null) return null;
    if (!refresh && !expired()) return token;
    // A refresh already running (the check and the trip at once): wait
    // for it. Otherwise, while waiting: the token as it is (null after a
    // 401, so that no request is sent with a token just refused).
    if (_running == null && !_mayRefresh) {
      // Another call has just refreshed: its token.
      if (refresh && _refreshed != null && _refreshed == token) return token;
      return refresh ? null : token;
    }
    final running = _running ??= _refreshNow();
    try {
      return await running ?? (refresh ? null : token);
    } finally {
      if (identical(_running, running)) _running = null;
    }
  }

  Future<String?> _refreshNow() async {
    _refreshedAt = _clock();
    try {
      final t = await refresh().timeout(refreshTimeout);
      _failures = t == null ? _failures + 1 : 0;
      _refreshed = t;
      return t;
    } on Object {
      _failures++;
      _refreshed = null;
      return null;
    }
  }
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
      locationOk: p.locationServiceOn && p.locationWhileInUse && (p.locationAlwaysGranted || !p.alwaysNeeded),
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
