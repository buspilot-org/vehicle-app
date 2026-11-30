import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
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

/// [RoadApi] with the signed-in person's access token.
class EngineRoadApi implements RoadApi {
  EngineRoadApi(this._client, {required String positionsUrl, http.Client? httpClient})
    : _engine = engineBaseFromPositionsUrl(positionsUrl),
      _http = httpClient ?? http.Client(),
      _check = SupabaseSystemCheckApi(_client, positionsUrl: positionsUrl, httpClient: httpClient);

  final SupabaseClient _client;
  final String _engine;
  final http.Client _http;
  final SupabaseSystemCheckApi _check;

  @override
  Future<EngineCheck> check(String vehicleId, String language) => _check.engineCheck(vehicleId, language);

  @override
  Future<RoadTrip?> trip(String tripInstanceId) async {
    if (_engine.isEmpty) throw const EngineCheckException(null);
    var res = await _get(tripInstanceId, await engineAccessToken(_client, refresh: false));
    if (res.statusCode == 401) res = await _get(tripInstanceId, await engineAccessToken(_client, refresh: true));
    if (res.statusCode == 404) return null;
    if (res.statusCode != 200) throw EngineCheckException(res.statusCode);
    try {
      final body = jsonDecode(utf8.decode(res.bodyBytes));
      if (body is! Map) throw const FormatException('not an object');
      return RoadTrip.fromLiveJson(body.cast<String, Object?>());
    } on Object {
      // Not the engine's answer (a Wi-Fi login page): no connection.
      throw const EngineCheckException(null);
    }
  }

  Future<http.Response> _get(String id, String? token) async {
    if (token == null) throw const EngineCheckException(401);
    try {
      return await _http
          .get(Uri.parse('$_engine/v1/live/trips/${Uri.encodeComponent(id)}'), headers: {'Authorization': 'Bearer $token'})
          .timeout(const Duration(seconds: 8));
    } on Object {
      throw const EngineCheckException(null);
    }
  }
}
