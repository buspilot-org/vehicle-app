import 'package:supabase_flutter/supabase_flutter.dart';

import '../check/system_check_api.dart' show EngineTokens;
import '../shift/shift_api.dart';

/// `route_recording.status` (server#488).
enum RecordingStatus {
  /// The drive is planned or runs.
  recording,

  /// It is over; the office looks at the line.
  review,

  /// Its line is in use.
  converted,

  /// Never driven, or not used.
  discarded;

  static RecordingStatus parse(Object? v) => values.firstWhere((s) => s.name == v, orElse: () => discarded);
}

/// A way of a route that has no line yet: it can be recorded by driving it
/// once (vehicle-app#228).
class RouteToRecord {
  const RouteToRecord({required this.patternId, required this.route, required this.name, this.firstStop, this.lastStop, this.inReview = false});

  /// Null for one that cannot be recorded (fewer than two stops).
  static RouteToRecord? fromRow(Map<String, dynamic> r) {
    final stops = [...?(r['pattern_stop'] as List?)?.cast<Map<String, dynamic>>()]
      ..sort((a, b) => (a['stop_sequence'] as num).compareTo(b['stop_sequence'] as num));
    if (stops.length < 2) return null;
    Object? name(Map<String, dynamic> s) => (s['stop'] as Map?)?['name'];
    return RouteToRecord(
      patternId: r['id'] as String,
      route: (r['route'] as Map?)?['name'],
      name: r['name'] as String? ?? '',
      firstStop: name(stops.first),
      lastStop: name(stops.last),
      inReview: [...?r['route_recording'] as List?].any((x) => x is Map && x['status'] == RecordingStatus.review.name),
    );
  }

  final String patternId;

  /// The route's name, `{"ja": …, "en": …}`.
  final Object? route;

  /// The pattern's own name, as the office wrote it.
  final String name;
  final Object? firstStop;
  final Object? lastStop;

  /// It was driven already, and the office has not looked at the line yet.
  final bool inReview;
}

/// A drive that records the line of [patternId].
class RouteRecording {
  const RouteRecording({required this.tripId, required this.status, this.patternId, this.route});

  factory RouteRecording.fromRow(Map<String, dynamic> r) => RouteRecording(
    tripId: r['trip_instance_id'] as String,
    status: RecordingStatus.parse(r['status']),
    patternId: r['pattern_id'] as String?,
    route: ((r['trip_pattern'] as Map?)?['route'] as Map?)?['name'],
  );

  final String tripId;
  final RecordingStatus status;
  final String? patternId;

  /// The route's name, `{"ja": …, "en": …}`. The trip's own title only says
  /// that it is a recording.
  final Object? route;
}

/// The server calls for recording a route's line, with the signed-in
/// person's session. Throws [ShiftApiException].
abstract class RecordingApi {
  /// The operator's patterns without a line, by route.
  Future<List<RouteToRecord>> routesToRecord(String operatorId);

  /// Whether there is one at all: a small question, asked now and then.
  Future<bool> anyToRecord(String operatorId);

  /// Starts the drive (`start_route_recording`); the trip's ID. Asked again
  /// while it is planned or runs, the server answers with the same one.
  /// [ShiftApiError.refused]: this pattern cannot be recorded (any more).
  Future<String> start({required String patternId, required String vehicleId});

  /// The recording that the trip [tripId] is; null for any other trip.
  Future<RouteRecording?> ofTrip(String tripId);
}

class SupabaseRecordingApi implements RecordingApi {
  SupabaseRecordingApi(this._client, {EngineTokens? tokens}) : _tokens = tokens ?? EngineTokens.of(_client);

  final SupabaseClient _client;
  final EngineTokens _tokens;

  Future<T> _call<T>(Future<T> Function() f) => SupabaseShiftApi.guard(_tokens, f, user: () => _client.auth.currentUser?.id);

  @override
  Future<List<RouteToRecord>> routesToRecord(String operatorId) => _call(() async {
    final rows = await _client
        .from('trip_pattern')
        .select('id,name,route!inner(name,sort_order,active),pattern_stop(stop_sequence,stop(name)),route_recording(status)')
        .eq('operator_id', operatorId)
        .isFilter('shape_id', null)
        .isFilter('archived_at', null)
        .eq('route.active', true)
        .order('name', ascending: true)
        .limit(1000);
    int order(Map<String, dynamic> r) => ((r['route'] as Map)['sort_order'] as num?)?.toInt() ?? 0;
    // Stable for the same place in the office's order.
    final sorted = [for (final (i, r) in rows.indexed) (i, r)]
      ..sort((a, b) {
        final byRoute = order(a.$2).compareTo(order(b.$2));
        return byRoute != 0 ? byRoute : a.$1.compareTo(b.$1);
      });
    return [for (final (_, r) in sorted) ?RouteToRecord.fromRow(r)];
  });

  @override
  Future<bool> anyToRecord(String operatorId) => _call(() async {
    final rows = await _client
        .from('trip_pattern')
        .select('id,route!inner(active),pattern_stop!inner(stop_sequence)')
        .eq('operator_id', operatorId)
        .isFilter('shape_id', null)
        .isFilter('archived_at', null)
        .eq('route.active', true)
        .limit(1, referencedTable: 'pattern_stop')
        .limit(1);
    return rows.isNotEmpty;
  });

  @override
  Future<String> start({required String patternId, required String vehicleId}) => _call(() async {
    try {
      final r = await _client.rpc<dynamic>('start_route_recording', params: {'p_pattern_id': patternId, 'p_vehicle_id': vehicleId});
      return (r as Map)['trip_instance_id'] as String;
    } on PostgrestException catch (e) {
      // Deleted, archived or changed by the office meanwhile.
      if (const {'P0002', '22023', '55000'}.contains(e.code)) throw ShiftApiException(ShiftApiError.refused, e.message);
      rethrow;
    }
  });

  @override
  Future<RouteRecording?> ofTrip(String tripId) => _call(() async {
    final row = await _client
        .from('route_recording')
        .select('trip_instance_id,status,pattern_id,trip_pattern(route(name))')
        .eq('trip_instance_id', tripId)
        .maybeSingle();
    return row == null ? null : RouteRecording.fromRow(row);
  });
}
