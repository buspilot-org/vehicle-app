import 'package:buspilot_vehicle/src/recording/recording_api.dart';
import 'package:buspilot_vehicle/src/recording/recording_drive.dart';
import 'package:buspilot_vehicle/src/shift/shift_api.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/recording_fakes.dart';
import '../helpers/road_fakes.dart';
import '../helpers/shift_fakes.dart';

/// When this phone sends its positions more often (vehicle-app#228).
void main() {
  late FakeRecordingApi api;
  late FakeTracking tracking;
  late RecordingDrive drive;
  RecordingShift? shift;
  var now = DateTime(2026, 12, 25, 9);

  setUp(() {
    api = FakeRecordingApi();
    tracking = FakeTracking();
    shift = (shiftId: 's1', operatorId: operatorId, vehicleId: 'v1', tracks: true, drives: true);
    now = DateTime(2026, 12, 25, 9);
    drive = RecordingDrive(api: api, tracking: tracking, shift: () => shift, clock: () => now);
  });

  test('started here: more often at once, also while the engine does not know it yet', () async {
    await drive.start(hillRoute);
    expect(api.calls, ['start p1 v1']);
    expect(tracking.recording, roadTripId);
    await drive.tripSeen(null, known: true);
    expect(tracking.recording, roadTripId);
    await drive.tripSeen(recordingTrip(status: 'planned', reached: 0), known: true);
    await drive.tripSeen(recordingTrip(), known: true);
    expect(tracking.recordings, [roadTripId]);
    expect(drive.current?.route, hillRoute.route);
  });

  test('started here, but the engine never shows it: the usual pace again', () async {
    await drive.start(hillRoute);
    now = now.add(RecordingDrive.unseenFor);
    await drive.tripSeen(null, known: true);
    expect(tracking.recording, isNull);
    expect(drive.done, isNull);
  });

  test('planned in Office: only once it runs', () async {
    api.set(roadTripId, RecordingStatus.recording);
    final planned = recordingTrip(status: 'planned', reached: 0);
    await drive.tripSeen(planned, known: true);
    expect(tracking.recording, isNull);
    expect(drive.current, isNotNull);
    expect(drive.started(planned), isFalse);
    await drive.tripSeen(recordingTrip(), known: true);
    expect(tracking.recording, roadTripId);
    // Asked once for the trip, not with every answer of the engine.
    expect(api.calls.where((c) => c.startsWith('of')), hasLength(1));
  });

  test('over: the usual pace, and thanks', () async {
    await drive.start(hillRoute);
    await drive.tripSeen(recordingTrip(), known: true);
    api.set(roadTripId, RecordingStatus.review);
    await drive.tripSeen(null, known: true);
    expect(tracking.recordings, [roadTripId, 'null']);
    expect(drive.done?.route, hillRoute.route);
    expect(drive.current, isNull);
    drive.dismissDone();
    expect(drive.done, isNull);
  });

  test('cancelled before it began: the usual pace, no thanks', () async {
    await drive.start(hillRoute);
    api.set(roadTripId, RecordingStatus.discarded);
    await drive.tripSeen(null, known: true);
    expect(tracking.recording, isNull);
    expect(drive.done, isNull);
  });

  test('a timetabled trip goes first: the usual pace meanwhile, then more often again', () async {
    await drive.start(hillRoute);
    final other = demoTrip();
    api.recordings['other'] = api.recordings.remove(roadTripId)!;
    // The recording under another ID, as demoTrip has the first one.
    tracking.recording = 'other';
    drive = RecordingDrive(api: api, tracking: tracking, shift: () => shift, clock: () => now);
    await drive.tripSeen(other, known: true);
    expect(tracking.recording, isNull);
    expect(drive.done, isNull);
    api.set('other', RecordingStatus.recording);
    await drive.tripSeen(recordingTrip(id: 'other'), known: true);
    expect(tracking.recording, 'other');
  });

  test('it gives way to another trip: followed until it goes on, or is cancelled', () async {
    api.set('rec', RecordingStatus.recording);
    await drive.tripSeen(recordingTrip(id: 'rec'), known: true);
    expect(tracking.recording, 'rec');
    await drive.tripSeen(demoTrip(), known: true);
    expect(tracking.recording, isNull);
    expect(drive.follows, isTrue);
    final asked = api.calls.length;
    await drive.tripSeen(demoTrip(), known: true);
    expect(api.calls, hasLength(asked), reason: 'nothing to ask while the other trip runs');
    now = now.add(const Duration(hours: 1));
    await drive.tripSeen(null, known: true);
    expect(drive.follows, isTrue, reason: 'the engine needs a moment');
    await drive.tripSeen(recordingTrip(id: 'rec'), known: true);
    expect(tracking.recording, 'rec');
    await drive.tripSeen(demoTrip(), known: true);
    // Two other trips with a moment between them.
    await drive.tripSeen(null, known: true);
    await drive.tripSeen(demoTrip(), known: true);
    now = now.add(const Duration(hours: 1));
    await drive.tripSeen(null, known: true);
    expect(drive.follows, isTrue);
    api.set('rec', RecordingStatus.discarded);
    await drive.tripSeen(null, known: true);
    expect(drive.follows, isFalse);
  });

  test('an assistant is offered nothing', () async {
    shift = (shiftId: 's1', operatorId: operatorId, vehicleId: 'v1', tracks: false, drives: false);
    await drive.tripSeen(null, known: true);
    expect(api.calls, isEmpty);
  });

  test('no answer (no signal): everything stays', () async {
    await drive.start(hillRoute);
    await drive.tripSeen(recordingTrip(), known: true);
    await drive.tripSeen(null, known: false);
    expect(tracking.recording, roadTripId);
    // The engine answers, the server does not: asked again next time.
    api.fail = const ShiftApiException(ShiftApiError.network);
    await drive.tripSeen(null, known: true);
    expect(tracking.recording, roadTripId);
    api
      ..fail = null
      ..set(roadTripId, RecordingStatus.review);
    await drive.tripSeen(null, known: true);
    expect(tracking.recording, isNull);
  });

  test('the app starts again on the way: still more often, and it ends when the drive does', () async {
    tracking.recording = roadTripId;
    api.set(roadTripId, RecordingStatus.recording);
    await drive.tripSeen(recordingTrip(), known: true);
    expect(tracking.recordings, isEmpty);
    api.set(roadTripId, RecordingStatus.review);
    await drive.tripSeen(null, known: true);
    expect(tracking.recording, isNull);
    expect(drive.done, isNotNull);
  });

  test('the app starts again after the drive was over: the usual pace', () async {
    tracking.recording = roadTripId;
    api.set(roadTripId, RecordingStatus.review);
    await drive.tripSeen(null, known: true);
    expect(tracking.recording, isNull);
    expect(drive.done, isNotNull);
  });

  test('another bus in the same shift: the usual pace', () async {
    await drive.start(hillRoute);
    shift = (shiftId: 's1', operatorId: operatorId, vehicleId: 'v2', tracks: true, drives: true);
    expect(drive.current, isNull);
    await drive.tripSeen(null, known: true);
    expect(tracking.recording, isNull);
  });

  test('the thanks and the offer stay in their shift: the next one never sees them (#234)', () async {
    await drive.tripSeen(null, known: true);
    await drive.start(hillRoute);
    api.set(roadTripId, RecordingStatus.review);
    await drive.tripSeen(null, known: true);
    expect(drive.done, isNotNull);
    expect(drive.anyToRecord, isTrue);
    // Between two shifts.
    shift = null;
    expect(drive.done, isNull);
    expect(drive.anyToRecord, isFalse);
    // The next driver on a shared phone, without signal.
    shift = (shiftId: 's2', operatorId: operatorId, vehicleId: 'v1', tracks: true, drives: true);
    await drive.tripSeen(null, known: false);
    expect(drive.done, isNull);
    expect(drive.anyToRecord, isFalse);
    // With signal again: only what the server says for this shift.
    await drive.tripSeen(null, known: true);
    expect(drive.done, isNull);
    expect(drive.anyToRecord, isTrue);
  });

  test('another phone sends the positions: this one changes nothing', () async {
    shift = (shiftId: 's1', operatorId: operatorId, vehicleId: 'v1', tracks: false, drives: true);
    await drive.start(hillRoute);
    await drive.tripSeen(recordingTrip(), known: true);
    expect(tracking.recordings, isEmpty);
    expect(drive.current, isNotNull);
  });

  test('no question to the server for trips with a timetable', () async {
    await drive.tripSeen(demoTrip(), known: true);
    expect(api.calls, isEmpty);
  });

  test('the routes without a line are read at most every few minutes', () async {
    await drive.tripSeen(null, known: true);
    await drive.tripSeen(null, known: true);
    expect(api.calls, ['any']);
    expect(drive.anyToRecord, isTrue);
    now = now.add(RecordingDrive.readEvery);
    await drive.tripSeen(null, known: true);
    expect(api.calls, ['any', 'any']);
  });

  test('the shift ends at the last stop: the recording is ended too; before it, not', () async {
    final ended = <String>[];
    Future<String> end(String id) async {
      ended.add(id);
      return 'completed';
    }

    await drive.start(hillRoute);
    await drive.tripSeen(recordingTrip(reached: 3), known: true);
    await drive.finishBeforeShiftEnd(end);
    expect(ended, isEmpty);
    await drive.tripSeen(recordingTrip(reached: 5, standing: true), known: true, atLastStop: true);
    await drive.finishBeforeShiftEnd(end);
    expect(ended, [roadTripId]);
    // The shift ends all the same.
    await drive.finishBeforeShiftEnd((_) async => throw const ShiftApiException(ShiftApiError.network));
  });

  test('a route to record needs two stops; its ends come from their order', () {
    Map<String, dynamic> stop(int n, String name) => {'stop_sequence': n, 'stop': {'name': {'ja': name}}};
    Map<String, dynamic> row(List<Map<String, dynamic>> stops) => {
      'id': 'p', 'name': 'n', 'route': {'name': {'ja': 'r'}}, 'pattern_stop': stops, 'route_recording': [{'status': 'review'}],
    };
    final today = DateTime(2026, 12, 26, 9);
    expect(RouteToRecord.fromRow(row([stop(1, 'a')]), today: today), isNull);
    final r = RouteToRecord.fromRow(row([stop(3, 'c'), stop(1, 'a'), stop(2, 'b')]), today: today)!;
    expect((r.firstStop, r.lastStop).toString(), ({'ja': 'a'}, {'ja': 'c'}).toString());
    expect(r.inReview, isTrue);
  });
}
