import 'dart:async';

import 'package:buspilot_vehicle/src/recording/recording_api.dart';
import 'package:buspilot_vehicle/src/road/road_trip.dart';
import 'package:buspilot_vehicle/src/shift/shift_api.dart';

import 'road_fakes.dart';

const hillRoute = RouteToRecord(
  patternId: 'p1',
  route: {'ja': '坂の上線', 'en': 'Hill line'},
  name: '朝便',
  firstStop: {'ja': '新神戸駅', 'en': 'Shin-Kobe'},
  lastStop: {'ja': '小学校', 'en': 'School'},
);

/// A scripted server for recording a route's line.
class FakeRecordingApi implements RecordingApi {
  List<RouteToRecord> routes = [hillRoute];

  /// Trip ID → its recording.
  final Map<String, RouteRecording> recordings = {};
  final List<String> calls = [];

  /// The day of the last question for routes.
  DateTime? today;

  /// Thrown by the next calls while set.
  ShiftApiException? fail;

  void set(String tripId, RecordingStatus status) =>
      recordings[tripId] = RouteRecording(tripId: tripId, status: status, patternId: hillRoute.patternId, route: hillRoute.route);

  /// While set, a start waits for it.
  Completer<void>? hold;

  @override
  Future<List<RouteToRecord>> routesToRecord(String operatorId, {required DateTime today}) async {
    calls.add('routes');
    this.today = today;
    if (fail != null) throw fail!;
    return routes;
  }

  @override
  Future<bool> anyToRecord(String operatorId, {required DateTime today}) async {
    calls.add('any');
    this.today = today;
    if (fail != null) throw fail!;
    return routes.isNotEmpty;
  }

  @override
  Future<String> start({required String patternId, required String vehicleId}) async {
    calls.add('start $patternId $vehicleId');
    await hold?.future;
    if (fail != null) throw fail!;
    set(roadTripId, RecordingStatus.recording);
    return roadTripId;
  }

  @override
  Future<RouteRecording?> ofTrip(String tripId) async {
    calls.add('of $tripId');
    if (fail != null) throw fail!;
    return recordings[tripId];
  }
}

/// The trip of a recording as the engine shows it: the stops of the route,
/// no planned times. [reached] stops are done; the bus stands at the last of
/// them when [standing].
RoadTrip recordingTrip({String id = roadTripId, String status = 'active', int reached = 1, bool standing = false, bool atStartStop = false}) {
  final t = demoTrip(status: status, reached: reached, standing: standing);
  return RoadTrip(
    id: id,
    status: status,
    name: const {'ja': '経路の記録', 'en': 'Route recording'},
    startedAt: t.startedAt,
    atStartStop: atStartStop,
    stops: [
      for (final s in t.stops) RoadStop(sequence: s.sequence, name: s.name, state: s.state, arrivedAt: s.arrivedAt, departedAt: s.departedAt),
    ],
  );
}
