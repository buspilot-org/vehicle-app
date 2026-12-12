import 'dart:async';
import 'dart:convert';
import 'dart:io' show HttpClient;

import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../check/system_check.dart';
import '../check/system_check_api.dart';
import 'road_trip.dart';

/// The engine calls of the on-the-road screen. The phone computes nothing on
/// its own: the trip, the stop states and the times come from the engine.
abstract class RoadApi {
  /// The engine's check for the vehicle: which trip runs (or is due) and
  /// whether riders can see it. Throws [EngineCheckException].
  Future<EngineCheck> check(String vehicleId, String language);

  /// The trip from the live API; null when it is gone or not visible.
  /// Throws [EngineCheckException] when the engine cannot be reached.
  Future<RoadTrip?> trip(String tripInstanceId);
}

/// One connection to the engine for the check and the trip, kept open
/// longer than the poll interval, so that a poll does not start a new TLS
/// handshake (vehicle-app#131).
http.Client engineHttpClient() => IOClient(HttpClient()..idleTimeout = const Duration(seconds: 75));

/// [RoadApi] with the signed-in person's access token.
class EngineRoadApi implements RoadApi {
  EngineRoadApi(
    SupabaseClient client, {
    required String positionsUrl,
    http.Client? httpClient,
    Future<String?> Function({required bool refresh})? accessToken,
  }) : this._(client, positionsUrl, httpClient ?? engineHttpClient(), accessToken, EngineTokens.of(client));

  // The check and the trip share one token source, so that their refreshes
  // wait for each other (vehicle-app#135).
  EngineRoadApi._(SupabaseClient client, String positionsUrl, this._http, Future<String?> Function({required bool refresh})? accessToken, EngineTokens tokens)
    : _engine = engineBaseFromPositionsUrl(positionsUrl),
      _token = accessToken ?? tokens.token,
      checkApi = SupabaseSystemCheckApi(client, positionsUrl: positionsUrl, httpClient: _http, tokens: tokens);

  /// The signed-in person's access token; [refresh] after a `401`.
  final Future<String?> Function({required bool refresh}) _token;
  final String _engine;
  final http.Client _http;

  /// The check on the same connection; the phone check uses it too.
  final SupabaseSystemCheckApi checkApi;

  /// The last trip answer and its ETag: the engine answers 304 while the
  /// trip is unchanged, and the phone reuses what it has.
  ({String id, String etag, RoadTrip trip})? _last;

  @override
  Future<EngineCheck> check(String vehicleId, String language) => checkApi.engineCheck(vehicleId, language);

  @override
  Future<RoadTrip?> trip(String tripInstanceId) async {
    if (_engine.isEmpty) throw const EngineCheckException(null);
    var res = await _get(tripInstanceId, await _token(refresh: false));
    if (res.statusCode == 401) res = await _get(tripInstanceId, await _token(refresh: true));
    final last = _last;
    if (res.statusCode == 304 && last != null && last.id == tripInstanceId) return last.trip;
    if (res.statusCode == 404) {
      _last = null;
      return null;
    }
    if (res.statusCode != 200) throw EngineCheckException(res.statusCode);
    try {
      final body = jsonDecode(utf8.decode(res.bodyBytes));
      if (body is! Map) throw const FormatException('not an object');
      final trip = RoadTrip.fromLiveJson(body.cast<String, Object?>());
      final etag = res.headers['etag'];
      _last = etag == null ? null : (id: tripInstanceId, etag: etag, trip: trip);
      return trip;
    } on Object {
      // Not the engine's answer (a Wi-Fi login page): no connection.
      throw const EngineCheckException(null);
    }
  }

  Future<http.Response> _get(String id, String? token) async {
    if (token == null) throw const EngineCheckException(401);
    try {
      return await _http
          .get(
            Uri.parse('$_engine/v1/live/trips/${Uri.encodeComponent(id)}'),
            headers: {
              'Authorization': 'Bearer $token',
              if (_last?.id == id) 'If-None-Match': _last!.etag,
            },
          )
          .timeout(const Duration(seconds: 8));
    } on Object {
      throw const EngineCheckException(null);
    }
  }
}
