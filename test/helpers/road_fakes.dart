import 'package:buspilot_vehicle/src/check/system_check.dart';
import 'package:buspilot_vehicle/src/road/road_api.dart';
import 'package:buspilot_vehicle/src/road/road_trip.dart';

const roadTripId = '33333333-3333-4333-8333-333333333333';

/// A scripted engine for the on-the-road screen.
class FakeRoadApi implements RoadApi {
  FakeRoadApi({this.tripNow, this.tripStatus = 'running', this.riders = 'visible', this.position = 'received'});

  RoadTrip? tripNow;
  String tripStatus;
  String riders;
  String position;

  /// The bus's open shift in the check's answer, once set ([shiftKnown]).
  bool shiftKnown = false;
  String? openShiftId;

  /// Thrown by the next calls while set.
  EngineCheckException? fail;
  final List<String> calls = [];

  @override
  Future<EngineCheck> check(String vehicleId, String language) async {
    calls.add('check $vehicleId');
    if (fail != null) throw fail!;
    final t = tripNow;
    return EngineCheck(
      followed: true,
      tripStatus: t == null ? 'none' : tripStatus,
      tripInstanceId: t?.id,
      ridersStatus: riders,
      positionStatus: position,
      shiftKnown: shiftKnown,
      openShiftId: openShiftId,
    );
  }

  @override
  Future<RoadTrip?> trip(String tripInstanceId) async {
    calls.add('trip $tripInstanceId');
    if (fail != null) throw fail!;
    return tripNow?.id == tripInstanceId ? tripNow : null;
  }
}

/// Five stops, two minutes apart, from 7:40 on 2026-11-30 (local time).
/// [reached] stops are done; the last of them is [StopState.arrived] when
/// [standing], else [StopState.departed].
RoadTrip demoTrip({
  List<String> names = const ['Shin-Kobe', 'Kitano-zaka', 'Sannomiya', 'Motomachi', 'School'],
  int reached = 2,
  bool standing = false,
  String status = 'active',
  bool stale = false,
  bool offRoute = false,
  bool atStartStop = false,
}) {
  final start = DateTime(2026, 11, 30, 7, 40);
  return RoadTrip(
    id: roadTripId,
    status: status,
    name: const {'ja': 'A', 'en': 'A'},
    stale: stale,
    offRoute: offRoute,
    scheduledStart: start,
    startedAt: status == 'active' ? start : null,
    atStartStop: atStartStop,
    atStartStopSince: atStartStop ? start.subtract(const Duration(minutes: 3)) : null,
    stops: [
      for (var i = 0; i < names.length; i++)
        RoadStop(
          sequence: i + 1,
          name: {'ja': names[i], 'en': names[i]},
          state: i < reached
              ? (standing && i == reached - 1 ? StopState.arrived : StopState.departed)
              : StopState.upcoming,
          scheduledArrival: start.add(Duration(minutes: 2 * i)),
          scheduledDeparture: start.add(Duration(minutes: 2 * i, seconds: 30)),
          arrivedAt: i < reached ? start.add(Duration(minutes: 2 * i)) : null,
          departedAt: i < reached && !(standing && i == reached - 1) ? start.add(Duration(minutes: 2 * i, seconds: 30)) : null,
        ),
    ],
  );
}
