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

/// The day [validFrom] when it is after [today]; null: in use already.
DateTime? firstDayAhead(DateTime? validFrom, DateTime today) =>
    validFrom != null && validFrom.isAfter(DateTime(today.year, today.month, today.day)) ? validFrom : null;

DateTime? _day(Object? v) => v is String ? DateTime.tryParse(v) : null;

/// A way of a route that has no line yet: it can be recorded by driving it
/// once (vehicle-app#228).
class RouteToRecord {
  const RouteToRecord({required this.patternId, required this.route, required this.name, this.firstStop, this.lastStop, this.inReview = false, this.startsOn});

  /// Null for one that cannot be recorded (fewer than two stops).
  static RouteToRecord? fromRow(Map<String, dynamic> r, {required DateTime today, bool? inReview}) {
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
      inReview: inReview ?? _driven(r),
      startsOn: firstDayAhead(_day(r['valid_from']), today),
    );
  }

  static bool _driven(Map<String, dynamic> r) =>
      [...?r['route_recording'] as List?].any((x) => x is Map && x['status'] == RecordingStatus.review.name);

  /// The route and its stops in order: the office's yes to a line gives it to
  /// all ways of the route with the same stops, so one drive is enough for
  /// the old and the new timetable.
  static String _way(Map<String, dynamic> r) {
    final stops = [...?(r['pattern_stop'] as List?)?.cast<Map<String, dynamic>>()]
      ..sort((a, b) => (a['stop_sequence'] as num).compareTo(b['stop_sequence'] as num));
    return [r['route_id'], for (final s in stops) s['stop_id']].join(' ');
  }

  /// The rows of the server for the driver to choose from: by the office's
  /// order of the routes; within a route those in use first, then by their
  /// first day.
  static List<RouteToRecord> fromRows(List<Map<String, dynamic>> rows, {required DateTime today}) {
    final driven = {for (final r in rows) if (_driven(r)) _way(r)};
    // Routes in the order they come in, for the same place in the office's.
    final routes = <Object?>[];
    for (final r in rows) {
      if (!routes.contains(r['route_id'])) routes.add(r['route_id']);
    }
    int order(Map<String, dynamic> r) => ((r['route'] as Map)['sort_order'] as num?)?.toInt() ?? 0;
    final sorted = [
      for (final (i, r) in rows.indexed)
        (order: order(r), route: routes.indexOf(r['route_id']), i: i, way: fromRow(r, today: today, inReview: driven.contains(_way(r)))),
    ]..sort((a, b) {
        if (a.order != b.order) return a.order.compareTo(b.order);
        if (a.route != b.route) return a.route.compareTo(b.route);
        final (from, other) = (a.way?.startsOn, b.way?.startsOn);
        if (from == other) return a.i.compareTo(b.i);
        return from == null ? -1 : (other == null ? 1 : from.compareTo(other));
      });
    return [for (final s in sorted) ?s.way];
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

  /// Its first day, for a way of the next timetable (vehicle-app#237): the
  /// line can be driven before. Null: in use already.
  final DateTime? startsOn;
}

/// A drive that records the line of [patternId].
class RouteRecording {
  const RouteRecording({required this.tripId, required this.status, this.patternId, this.route, this.validFrom});

  factory RouteRecording.fromRow(Map<String, dynamic> r) => RouteRecording(
    tripId: r['trip_instance_id'] as String,
    status: RecordingStatus.parse(r['status']),
    patternId: r['pattern_id'] as String?,
    route: ((r['trip_pattern'] as Map?)?['route'] as Map?)?['name'],
    validFrom: _day((r['trip_pattern'] as Map?)?['valid_from']),
  );

  final String tripId;
  final RecordingStatus status;
  final String? patternId;

  /// The route's name, `{"ja": …, "en": …}`. The trip's own title only says
  /// that it is a recording.
  final Object? route;

  /// First day of the pattern; null: always.
  final DateTime? validFrom;
}

/// The server calls for recording a route's line, with the signed-in
/// person's session. Throws [ShiftApiException].
abstract class RecordingApi {
  /// The operator's patterns without a line, by route: those in use on
  /// [today], then those that start later. Not those that are over.
  Future<List<RouteToRecord>> routesToRecord(String operatorId, {required DateTime today});

  /// Whether there is one at all: a small question, asked now and then.
  Future<bool> anyToRecord(String operatorId, {required DateTime today});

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

  /// Patterns that are not over on [today]. `valid_until` is at least one day
  /// after the last trip's day, for trips past midnight (server#485): no trip
  /// of that day uses the pattern, so it counts as over here.
  static String _notOver(DateTime today) {
    final day = '${today.year}-${'${today.month}'.padLeft(2, '0')}-${'${today.day}'.padLeft(2, '0')}';
    return 'valid_until.is.null,valid_until.gt.$day';
  }

  @override
  Future<List<RouteToRecord>> routesToRecord(String operatorId, {required DateTime today}) => _call(() async {
    final rows = await _client
        .from('trip_pattern')
        .select('id,name,valid_from,route_id,route!inner(name,sort_order,active),pattern_stop(stop_sequence,stop_id,stop(name)),route_recording(status)')
        .eq('operator_id', operatorId)
        .isFilter('shape_id', null)
        .isFilter('archived_at', null)
        .eq('route.active', true)
        .or(_notOver(today))
        .order('name', ascending: true)
        .limit(1000);
    return RouteToRecord.fromRows(rows, today: today);
  });

  @override
  Future<bool> anyToRecord(String operatorId, {required DateTime today}) => _call(() async {
    final rows = await _client
        .from('trip_pattern')
        .select('id,route!inner(active),pattern_stop!inner(stop_sequence)')
        .eq('operator_id', operatorId)
        .isFilter('shape_id', null)
        .isFilter('archived_at', null)
        .eq('route.active', true)
        .or(_notOver(today))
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
        .select('trip_instance_id,status,pattern_id,trip_pattern(valid_from,route(name))')
        .eq('trip_instance_id', tripId)
        .maybeSingle();
    return row == null ? null : RouteRecording.fromRow(row);
  });
}
