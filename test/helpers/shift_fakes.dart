import 'dart:async';

import 'package:buspilot_vehicle/src/setup/setup_payload.dart';
import 'package:buspilot_vehicle/src/shift/checklist_photos.dart';
import 'package:buspilot_vehicle/src/shift/shift_api.dart';
import 'package:buspilot_vehicle/src/shift/shift_models.dart';
import 'package:buspilot_vehicle/src/shift/shift_tracking.dart';
import 'package:buspilot_vehicle/src/shift/staff_card.dart';
import 'package:buspilot_vehicle/src/tracking/tracking_permissions.dart';
import 'package:flutter/foundation.dart';
import 'package:permission_handler/permission_handler.dart';

const operatorId = '11111111-1111-4111-8111-111111111111';
const shiftId = '22222222-2222-4222-8222-222222222222';
const joinCodeText = '33333333-3333-4333-8333-333333333333';
const bus1 = Vehicle(id: 'v1', name: 'Bus 1');
const bus2 = Vehicle(id: 'v2', name: 'Bus 2');
const trackerBus = Vehicle(id: 'v3', name: 'Bus 3', signInRequired: false);

const testSetup = SetupPayload(
  supabaseUrl: 'https://example.supabase.co',
  supabaseKey: 'sb_publishable_test',
  traccarUrl: 'https://engine.example.org/v1/positions',
  operatorId: operatorId,
  operatorName: 'Sakura',
);

Shift testShift({String id = shiftId, String vehicleId = 'v2', String name = 'Bus 2', String? device, DateTime? endedAt, EndedHow? how}) =>
    Shift(
      id: id,
      vehicleId: vehicleId,
      vehicleName: name,
      trackingDeviceId: device,
      startedAt: DateTime(2026, 11, 30, 7, 40),
      endedAt: endedAt,
      endedHow: how,
    );

/// A scripted server: answers from fields, records the calls.
class FakeShiftApi implements ShiftApi {
  String? user = 'u1';
  StaffRole? role = StaffRole.driver;
  List<Vehicle> vehicleList = [bus1, bus2];
  List<PlannedShift> plans = [];

  /// Answers of start_shift in order; the last one repeats.
  List<StartShiftResult Function(StartCall call)> startAnswers = [];
  final List<StartCall> startCalls = [];

  /// Holds the answers of [openShift] until completed.
  Completer<void> holdOpenShift() => _openShiftGate = Completer<void>();
  Completer<void>? _openShiftGate;

  /// Thrown by [submitChecklist], when set.
  ShiftApiException? submitError;

  /// From now on [startShift] never answers.
  void holdStarts() => startGate = Completer<void>();

  /// Holds the answers of [startShift] until completed.
  Completer<void>? startGate;
  final List<String> givenUpSessions = [];

  @override
  Future<void> giveUpSession(String refreshToken) async => givenUpSessions.add(refreshToken);

  /// How often the session was renewed for [renewedToken].
  int renewed = 0;

  /// Holds [renewedToken] until completed.
  Completer<void>? renewGate;

  @override
  Future<String?> renewedToken() async {
    await renewGate?.future;
    if (offline) throw const ShiftApiException(ShiftApiError.network);
    return user == null ? null : 'token ${++renewed}';
  }

  final Map<String, Shift> shifts = {};
  final Map<String, CrewRole> crew = {};
  MyShift? open;
  List<Checklist> checklists = [];
  ChecklistResult Function(String checklistId, Map<String, Object?> answers)? onSubmit;
  final List<(String, Map<String, Object?>, String?)> submitted = [];

  /// The run ID and time of each submit_checklist call, as [submitted].
  final List<({String? clientId, DateTime? checkedAt})> submittedRuns = [];
  final List<String> ended = [];

  /// The end time sent with each end_shift call, as [ended].
  final List<DateTime?> endedAts = [];

  /// end_shift calls, also the ones that failed.
  int endShiftTries = 0;

  /// Holds end_shift until completed.
  Completer<void>? endGate;

  /// The next end_shift calls that find no connection (the rest works).
  int endShiftFailures = 0;

  /// Shifts already ended (in Office): end_shift answers `already_ended`.
  final Set<String> alreadyEnded = {};

  /// Fails the next end_shift or submit_checklist after the server did the
  /// work (a reply lost on the way back).
  bool loseNextReply = false;

  /// The shift each run ID was sent with.
  final Map<String, String?> runShifts = {};

  /// Results of submit_checklist by run ID (sent again: the first one).
  final Map<String, ChecklistResult> _runs = {};

  /// end_trip_early calls (trip instance, reason) and the status it answers.
  final List<(String, String?)> tripsEnded = [];
  String endTripStatus = 'ended';
  final List<String> calls = [];
  ShiftApiException? failNext;

  /// No connection: every call fails until cleared.
  bool offline = false;

  /// The server refuses the session (expired, revoked) although the phone
  /// still has one.
  bool sessionRefused = false;

  /// As the real calls: nothing without a session the server takes.
  void _needSession() {
    if (offline && user != null) throw const ShiftApiException(ShiftApiError.network);
    if (user == null || sessionRefused) throw const ShiftApiException(ShiftApiError.signedOut);
  }

  /// As the real server: a shift it does not know is refused, and the ID made
  /// on the phone becomes the shift's.
  bool strict = false;
  void _needShift(String? id) {
    if (strict && id != null && !shifts.containsKey(id)) throw ShiftApiException(ShiftApiError.refused, 'shift $id not found');
  }

  /// Refuses starts with a time ([StartCall.startedAt]).
  ShiftApiException? lateStartError;

  /// Every write that arrived, in order: `start`, `check`, `end`, `note`.
  final List<String> arrived = [];

  void _maybeFail() {
    if (offline) throw const ShiftApiException(ShiftApiError.network);
    final f = failNext;
    if (f != null) {
      failNext = null;
      throw f;
    }
  }

  @override
  String? get sessionUserId => user == null ? null : session ?? user;

  /// The bus's own session, on a bus screen.
  String? session;

  /// The photos that arrived, in order, and every try.
  final List<String> photos = [];
  int photoTries = 0;

  /// Holds every [submitChecklist] until completed, when set.
  Completer<void>? submitGate;

  /// Holds every [sendChecklistPhoto] until completed, when set.
  Completer<void>? photoGate;

  /// Thrown by [sendChecklistPhoto], when set.
  ShiftApiException? photoError;

  /// As the real server: only photos of a checklist it has.
  @override
  Future<void> sendChecklistPhoto(String id, Uint8List jpeg) async {
    photoTries++;
    _needSession();
    if (photoGate != null) await photoGate!.future;
    if (photoError != null) throw photoError!;
    final known = submitted.any((s) => s.$2.values.any((v) => v is List && v.contains(id)));
    if (!known) throw const ShiftApiException(ShiftApiError.notAllowed);
    photos.add(id);
  }

  @override
  String? get userId => user;

  @override
  String? get userEmail => user == null ? null : 'driver@example.org';

  /// The person's own name (`staff_profile`). Set by default, so that
  /// check-ins do not ask for it (server#202); null for those tests.
  String? displayName = 'Aoki';

  /// The name the office suggested (`staff_role.display_name`, server#202).
  String? givenName;

  /// The own name cannot be read (its short wait ran out); the rest loads.
  bool ownNameUnreadable = false;

  /// The operator's current names (`operator.name`).
  Map<String, String> operatorNames = const {'ja': 'みなと交通', 'en': 'Minato Transit'};

  @override
  Future<void> sendCode(String email, {String? captchaToken}) async {
    calls.add('sendCode $email');
    _maybeFail();
  }

  /// Who [verifyCode] signs in.
  String signInUser = 'u1';

  @override
  Future<void> verifyCode(String email, String code) async {
    calls.add('verify $email $code');
    user = signInUser;
    sessionRefused = false;
  }

  /// Holds [signInWithPassword] until completed (tests of a slow sign-in).
  Completer<void>? passwordGate;

  /// The only password [signInWithPassword] accepts.
  String reviewPassword = 'review-secret';

  /// Who signs in with [openSession]'s next tokens, and the calls.
  String cardUser = 'u1';
  final List<String> openedSessions = [];

  @override
  Future<void> openSession({required String accessToken, required String refreshToken}) async {
    openedSessions.add('$accessToken $refreshToken');
    _maybeFail();
    user = cardUser;
  }

  @override
  Future<void> signInWithPassword(String email, String password, {String? captchaToken}) async {
    calls.add('password $email');
    _maybeFail();
    await passwordGate?.future;
    if (password != reviewPassword) throw const ShiftApiException(ShiftApiError.invalidCode, 'Invalid login credentials');
    user = 'u1';
  }

  @override
  Future<void> signOut() async {
    calls.add('signOut');
    user = null;
  }

  /// The answer of [myOperators].
  List<StaffOperator> operators = const [];

  /// Holds [myOperators] until completed.
  Completer<void>? operatorsGate;

  @override
  Future<List<StaffOperator>> myOperators() async {
    calls.add('myOperators');
    _maybeFail();
    await operatorsGate?.future;
    return operators;
  }

  /// Holds [staffSelf], the first call of loading, until completed (tests
  /// of a slow first load).
  Completer<void>? staffSelfGate;

  @override
  Future<StaffSelf?> staffSelf(String operatorId) async {
    // Answers for the person signed in when the request was sent.
    final u = user;
    await staffSelfGate?.future;
    if (sessionRefused) _needSession();
    _maybeFail();
    final r = role;
    if (u == null || r == null) return null;
    return StaffSelf(
      operator: StaffOperator(id: operatorId, names: operatorNames, role: r),
      ownName: ownNameUnreadable ? null : displayName,
      ownNameRead: !ownNameUnreadable,
      givenName: givenName,
    );
  }

  /// The operators of [markOwnSignIn], in order; [markOwnSignInError] fails
  /// the next one.
  final ownSignIns = <String>[];
  ShiftApiException? markOwnSignInError;

  @override
  Future<void> markOwnSignIn(String operatorId) async {
    ownSignIns.add('$user $operatorId');
    final e = markOwnSignInError;
    markOwnSignInError = null;
    if (e != null) throw e;
  }

  /// Names saved with [setOwnName], in order.
  final savedNames = <String?>[];

  @override
  Future<String?> setOwnName(String? name) async {
    _maybeFail();
    final clean = cleanName(name);
    savedNames.add(clean);
    displayName = clean;
    return clean;
  }

  @override
  Future<List<Vehicle>> vehicles(String operatorId, StaffRole role) async {
    if (sessionRefused) _needSession();
    _needConnection();
    return vehicleList;
  }

  void _needConnection() {
    if (offline) throw const ShiftApiException(ShiftApiError.network);
  }

  @override
  Future<List<Checklist>> shiftChecklists(String operatorId) async {
    _needConnection();
    return checklists.where((c) => c.moment != ChecklistMoment.beforeTrip).toList();
  }

  @override
  Future<List<PlannedShift>> plannedShifts(String operatorId, DateTime now) async {
    _needConnection();
    return plans;
  }

  /// The person's bookings (`vehicle_booking`); [bookingsError] fails the
  /// read.
  List<VehicleBooking> bookingList = [];
  ShiftApiException? bookingsError;

  /// Holds [bookings] until completed (a sign-out during a load).
  Completer<void>? bookingsGate;
  int bookingsCalls = 0;

  @override
  Future<List<VehicleBooking>> bookings(String operatorId, DateTime day) async {
    bookingsCalls++;
    await bookingsGate?.future;
    final e = bookingsError;
    if (e != null) throw e;
    return bookingList;
  }

  /// Saved trip logs: booking ID, km, litres, notes. [logError] fails the
  /// save.
  final List<(String, double?, double?, String?)> logs = [];
  ShiftApiException? logError;

  @override
  Future<void> logBooking({required String bookingId, double? km, double? fuelLitres, String? notes}) async {
    final e = logError;
    if (e != null) throw e;
    logs.add((bookingId, km, fuelLitres, notes));
  }

  @override
  Future<StartShiftResult> startShift({
    required String vehicleId,
    String? deviceId,
    String? plannedShiftId,
    bool takeover = false,
    String? clientId,
    DateTime? startedAt,
  }) async {
    _maybeFail();
    final call = StartCall(vehicleId, deviceId, plannedShiftId, takeover, clientId: clientId, startedAt: startedAt);
    startCalls.add(call);
    await startGate?.future;
    final known = strict ? shifts[clientId] : null;
    if (known != null) return ShiftStarted(known);
    if (startedAt != null) {
      if (lateStartError case final e?) throw e;
      final name = vehicleList.where((v) => v.id == vehicleId).map((v) => v.name).firstOrNull ?? '';
      final s = Shift(id: clientId!, vehicleId: vehicleId, vehicleName: name, trackingDeviceId: deviceId, startedAt: startedAt);
      shifts[clientId] = s;
      crew[clientId] = CrewRole.driver;
      arrived.add('start');
      _maybeLoseReply();
      return ShiftStarted(s);
    }
    final i = startCalls.length - 1;
    final answer = startAnswers.isEmpty ? null : startAnswers[i < startAnswers.length ? i : startAnswers.length - 1];
    final name = vehicleList.where((v) => v.id == vehicleId).map((v) => v.name).firstOrNull ?? 'Bus 2';
    final r = answer?.call(call) ?? ShiftStarted(testShift(id: strict ? clientId! : shiftId, vehicleId: vehicleId, name: name, device: deviceId));
    if (r is ShiftStarted) {
      arrived.add('start');
      shifts[r.shift.id] = r.shift;
      crew[r.shift.id] = CrewRole.driver;
      alreadyEnded.remove(r.shift.id);
      _maybeLoseReply();
    }
    return r;
  }

  /// Answer of vehicle_trips_today; null throws a network error.
  TripsToday? today = const TripsToday();
  int tripsTodayCalls = 0;

  @override
  Future<TripsToday> tripsToday(String operatorId) async {
    tripsTodayCalls++;
    final t = today;
    if (t == null) throw const ShiftApiException(ShiftApiError.network);
    return t;
  }

  /// Answers of change_shift_vehicle in order; the last one repeats. Empty:
  /// the shift moves to the vehicle.
  List<StartShiftResult Function(ChangeCall call)> changeAnswers = [];
  final List<ChangeCall> changeCalls = [];

  @override
  Future<StartShiftResult> changeShiftVehicle({required String shiftId, required String vehicleId, String? deviceId, bool takeover = false}) async {
    _maybeFail();
    final call = ChangeCall(shiftId, vehicleId, deviceId, takeover);
    changeCalls.add(call);
    final i = changeCalls.length - 1;
    final answer = changeAnswers.isEmpty ? null : changeAnswers[i < changeAnswers.length ? i : changeAnswers.length - 1];
    if (answer != null) {
      final r = answer(call);
      if (r is ShiftStarted) shifts[r.shift.id] = r.shift;
      return r;
    }
    final old = shifts[shiftId] ?? testShift(id: shiftId);
    final v = vehicleList.where((v) => v.id == vehicleId).firstOrNull;
    final moved = Shift(
      id: old.id,
      vehicleId: vehicleId,
      vehicleName: v?.name ?? vehicleId,
      trackingDeviceId: v != null && !v.signInRequired ? null : (deviceId ?? old.trackingDeviceId),
      startedAt: old.startedAt,
    );
    shifts[shiftId] = moved;
    return ShiftStarted(moved);
  }

  @override
  Future<String> endTripEarly(String tripInstanceId, {String? reason}) async {
    _maybeFail();
    tripsEnded.add((tripInstanceId, reason));
    return endTripStatus;
  }

  @override
  Future<String> endShift(String id, {DateTime? endedAt}) async {
    endShiftTries++;
    _needSession();
    _maybeFail();
    await endGate?.future;
    if (endShiftFailures > 0) {
      endShiftFailures--;
      throw const ShiftApiException(ShiftApiError.network);
    }
    _needShift(id);
    calls.add('endShift $id');
    arrived.add('end');
    if (alreadyEnded.contains(id)) return 'already_ended';
    ended.add(id);
    endedAts.add(endedAt);
    final s = shifts[id];
    if (s != null) {
      shifts[id] = Shift(
        id: s.id,
        vehicleId: s.vehicleId,
        vehicleName: s.vehicleName,
        trackingDeviceId: s.trackingDeviceId,
        startedAt: s.startedAt,
        endedAt: endedAt ?? DateTime(2026, 11, 30, 17),
        endedHow: EndedHow.byHand,
      );
    }
    final status = crew[id] == CrewRole.assistant ? 'left' : 'ended';
    if (crew[id] != CrewRole.assistant) alreadyEnded.add(id);
    _maybeLoseReply();
    return status;
  }

  /// Notes saved with [addShiftNote], by their ID; [noteError] refuses them.
  final Map<String, ({String shiftId, String body, DateTime writtenAt})> notes = {};
  ShiftApiException? noteError;

  @override
  Future<void> addShiftNote({required String id, required String shiftId, required String body, required DateTime writtenAt}) async {
    _needSession();
    _maybeFail();
    final e = noteError;
    if (e != null) throw e;
    _needShift(shiftId);
    calls.add('note $body');
    arrived.add('note');
    notes[id] = (shiftId: shiftId, body: body, writtenAt: writtenAt);
    _maybeLoseReply();
  }

  @override
  Future<List<JoinableShift>> shiftsToJoin(String operatorId) async {
    calls.add('shiftsToJoin');
    _needSession();
    _maybeFail();
    await joinableGate?.future;
    return joinable;
  }

  /// Holds [shiftsToJoin] until completed.
  Completer<void>? joinableGate;

  /// The answer of [shiftsToJoin].
  List<JoinableShift> joinable = const [];

  /// The code the server knows for each shift ([joinCode]).
  String currentJoinCode = joinCodeText;

  /// The code each join came with (null: picked from the list).
  final List<(String, String?)> joins = [];

  @override
  Future<String> joinCode(String shiftId) async {
    _needSession();
    _maybeFail();
    return currentJoinCode;
  }

  /// Who rides along ([assistants]), and who was taken off.
  List<ShiftAssistant> riding = const [];
  final List<String> removed = [];
  int assistantsCalls = 0;

  /// Holds [assistants] until completed.
  Completer<void>? assistantsGate;

  @override
  Future<List<ShiftAssistant>> assistants(String shiftId) async {
    assistantsCalls++;
    _needConnection();
    final answer = riding;
    await assistantsGate?.future;
    return answer;
  }

  @override
  Future<void> removeAssistant(String shiftId, String userId) async {
    _needSession();
    _maybeFail();
    removed.add(userId);
    riding = [
      for (final a in riding)
        if (a.userId != userId) a,
    ];
  }

  @override
  Future<Shift> joinShift(String id, {String? code}) async {
    _maybeFail();
    joins.add((id, code));
    final s = shifts[id] ?? testShift(id: id, device: 'bpv-otherphone000000000000000000000000');
    shifts[id] = s;
    crew[id] ??= CrewRole.assistant;
    return s;
  }

  /// Runs once inside the next shift() call (to simulate a slow answer).
  Future<void> Function()? duringShiftCall;

  @override
  Future<Shift?> shift(String id) async {
    _needSession();
    _maybeFail();
    final hook = duringShiftCall;
    duringShiftCall = null;
    final answer = shifts[id];
    if (hook != null) await hook();
    return answer;
  }

  @override
  Future<CrewRole?> crewRole(String id) async => crew[id];

  /// How often the shift poll asked (shiftAndRole).
  int shiftChecks = 0;

  @override
  Future<(Shift, CrewRole?)?> shiftAndRole(String id) async {
    shiftChecks++;
    final s = await shift(id);
    return s == null ? null : (s, crew[id]);
  }

  @override
  Future<MyShift?> openShift(String operatorId) async {
    final answer = open;
    await _openShiftGate?.future;
    return answer;
  }

  @override
  Future<List<Checklist>> checklistsById(List<String> ids) async => checklists.where((c) => ids.contains(c.id)).toList();

  int checklistsForCalls = 0;

  @override
  Future<List<Checklist>> checklistsFor(String operatorId, String vehicleId, ChecklistMoment moment) async {
    checklistsForCalls++;
    _needSession();
    if (offline) throw const ShiftApiException(ShiftApiError.network);
    return checklists.where((c) => c.moment == moment).toList();
  }

  /// When set, checklist_prefill answers only once it completes (slow net).
  Completer<void>? prefillGate;

  /// Answers of checklist_prefill, by checklist ID.
  final Map<String, Map<String, Object?>> prefill = {};

  @override
  Future<Map<String, Object?>> checklistPrefill(String checklistId) async {
    calls.add('prefill $checklistId');
    await prefillGate?.future;
    return prefill[checklistId] ?? const {};
  }

  /// Answer of canAnswerAgain (held records are a mistaken short "No").
  bool answerAgain = false;

  @override
  Future<bool> canAnswerAgain(List<String> recordIds) async => answerAgain;

  @override
  Future<ChecklistResult> submitChecklist({
    required String checklistId,
    required String vehicleId,
    required Map<String, Object?> answers,
    String? shiftId,
    String? deviceId,
    String? clientId,
    DateTime? checkedAt,
  }) async {
    if (submitGate case final g?) await g.future;
    if (submitError case final e?) throw e;
    _needSession();
    _maybeFail();
    calls.add('submitChecklist $checklistId');
    final first = clientId == null ? null : _runs[clientId];
    if (first != null) {
      if (strict && shiftId != runShifts[clientId]) throw const ShiftApiException(ShiftApiError.alreadySaved, 'checklist run ID already used');
      return first;
    }
    _needShift(shiftId);
    arrived.add('check');
    submitted.add((checklistId, answers, shiftId));
    submittedRuns.add((clientId: clientId, checkedAt: checkedAt));
    final r = onSubmit?.call(checklistId, answers) ?? ChecklistResult(id: 'r${submitted.length}', passed: true, blockingFailed: false);
    if (clientId != null) {
      _runs[clientId] = r;
      runShifts[clientId] = shiftId;
    }
    _maybeLoseReply();
    return r;
  }

  void _maybeLoseReply() {
    if (!loseNextReply) return;
    loseNextReply = false;
    throw const ShiftApiException(ShiftApiError.network);
  }
}

class ChangeCall {
  const ChangeCall(this.shiftId, this.vehicleId, this.deviceId, this.takeover);
  final String shiftId;
  final String vehicleId;
  final String? deviceId;
  final bool takeover;
}

class StartCall {
  const StartCall(this.vehicleId, this.deviceId, this.plannedShiftId, this.takeover, {this.clientId, this.startedAt});
  final String vehicleId;
  final String? deviceId;
  final String? plannedShiftId;
  final bool takeover;
  final String? clientId;
  final DateTime? startedAt;
}

class FakeTracking implements ShiftTracking {
  @override
  final Listenable changes = ChangeNotifier();

  /// How often the app told the service that it checks the shift.
  int appWatches = 0;

  @override
  void appWatchesShift() => appWatches++;

  final List<String> log = [];
  bool startOk = true;

  /// False: a resume does nothing (tracking was never switched on).
  bool resumeStarts = true;

  @override
  bool running = false;

  @override
  bool get active => running;

  @override
  bool rough = false;

  @override
  String? error;

  @override
  Future<void> init() async {}

  @override
  String? recording;

  /// Every change of [recording], as `trip` or `null`.
  final List<String> recordings = [];

  @override
  Future<void> setRecording(String? tripId) async {
    if (tripId != recording) recordings.add('$tripId');
    recording = tripId;
  }

  /// Where positions go: the last address given.
  String? address;

  @override
  Future<void> sendTo({required String serverUrl, required String deviceId}) async {
    address = serverUrl;
    log.add('sendTo');
  }

  @override
  Future<bool> start({required String serverUrl, required String deviceId}) async {
    address = serverUrl;
    log.add('start $deviceId');
    running = startOk;
    error = startOk ? null : 'no permission';
    return startOk;
  }

  @override
  Future<void> resume({required String serverUrl, required String deviceId}) async {
    address = serverUrl;
    log.add('resume $deviceId');
    if (resumeStarts) running = true;
  }

  @override
  Future<void> stop() async {
    log.add('stop');
    running = false;
    await setRecording(null);
  }
}

class GrantedPermissions extends TrackingPermissions {
  const GrantedPermissions();

  @override
  Future<PermissionState> check() async => const PermissionState(
    notifications: PermissionStatus.granted,
    location: PermissionStatus.granted,
    locationAlways: PermissionStatus.granted,
    activityRecognition: PermissionStatus.granted,
    locationServiceOn: true,
    batteryOptimizationOff: true,
    bluetooth: PermissionStatus.granted,
  );
}

/// The alcohol check, shortened: one blocking yes/no item.
Checklist alcoholCheck({ChecklistMoment moment = ChecklistMoment.shiftStart, String id = 'c1'}) => Checklist(
  id: id,
  name: const {'ja': 'アルコールチェック', 'en': 'Alcohol check'},
  moment: moment,
  items: const [
    ChecklistItem(
      id: 'i1',
      label: {'ja': '酒気帯びの有無', 'en': 'Alcohol detected'},
      kind: ItemKind.yesNo,
      expected: false,
      blocksStart: true,
    ),
    ChecklistItem(id: 'i2', label: {'en': 'Reading (mg/L)'}, kind: ItemKind.number),
  ],
);

/// The short alcohol check (server `private.build_alcohol_check_items`).
Checklist shortAlcoholCheck({ChecklistMoment moment = ChecklistMoment.shiftStart, String id = 'c1', int hours = 12}) => Checklist(
  id: id,
  // The server's names, long enough to be cut off in an app bar.
  name: moment == ChecklistMoment.shiftEnd
      ? const {'ja': '乗務後の飲酒確認', 'en': 'Alcohol self-check after driving'}
      : const {'ja': '乗務前の飲酒確認', 'en': 'Alcohol self-check before driving'},
  moment: moment,
  template: 'alcohol_check',
  templateKind: 'short',
  items: [
    ChecklistItem(
      id: 's1',
      key: 'no_alcohol',
      label: moment == ChecklistMoment.shiftEnd
          ? const {'ja': 'この運行中、お酒を飲んでいません', 'en': 'I did not drink alcohol during this drive'}
          : {'ja': '$hours時間以内にお酒を飲んでいません', 'en': 'I have not drunk alcohol in the last $hours hours'},
      kind: ItemKind.yesNo,
      expected: true,
      blocksStart: true,
    ),
    ChecklistItem(
      id: 's2',
      key: 'reading',
      label: const {'ja': '測定値（mg/L）', 'en': 'Reading (mg/L)'},
      help: moment == ChecklistMoment.shiftEnd
          ? const {'ja': 'アルコール検知器がある場合だけ。0.00より大きいときは、事務所に連絡してください', 'en': 'Only if you have an alcohol detector. Above 0.00, please contact the office'}
          : const {'ja': 'アルコール検知器がある場合だけ。0.00より大きいと乗務を開始できません', 'en': 'Only if you have an alcohol detector. Above 0.00, the drive cannot start'},
      kind: ItemKind.number,
      required: false,
      expected: {'max': 0},
      blocksStart: true,
    ),
  ],
);

/// The full alcohol check, the legal record.
Checklist fullAlcoholCheck({ChecklistMoment moment = ChecklistMoment.shiftStart, String id = 'c1'}) => Checklist(
  id: id,
  name: const {'ja': 'アルコールチェック', 'en': 'Alcohol check'},
  moment: moment,
  template: 'alcohol_check',
  templateKind: 'full',
  items: const [
    ChecklistItem(id: 'f1', key: 'checked_by', label: {'ja': '確認者', 'en': 'Checked by'}, kind: ItemKind.text),
    ChecklistItem(
      id: 'f2',
      key: 'method',
      label: {'ja': '確認方法', 'en': 'Method'},
      kind: ItemKind.choice,
      prefill: true,
      options: [
        ChoiceOption('face_to_face', {'ja': '対面', 'en': 'Face to face'}),
        ChoiceOption('video', {'ja': 'ビデオ通話', 'en': 'Video call'}),
        ChoiceOption('phone', {'ja': '電話', 'en': 'Phone'}),
      ],
    ),
    ChecklistItem(id: 'f3', key: 'detector', label: {'ja': '使用したアルコール検知器', 'en': 'Alcohol detector used'}, kind: ItemKind.text, prefill: true),
    ChecklistItem(
      id: 'f4',
      key: 'reading',
      label: {'ja': '測定値（mg/L）', 'en': 'Reading (mg/L)'},
      kind: ItemKind.number,
      required: false,
      expected: {'max': 0},
      blocksStart: true,
    ),
    ChecklistItem(
      id: 'f5',
      key: 'alcohol_detected',
      label: {'ja': '酒気帯びの有無', 'en': 'Alcohol detected'},
      kind: ItemKind.yesNo,
      expected: false,
      blocksStart: true,
    ),
    ChecklistItem(id: 'f6', key: 'instructions', label: {'ja': '指示事項', 'en': 'Instructions given'}, kind: ItemKind.text, required: false),
  ],
);

/// A scripted `card-sign-in` (vehicle-app#204): the answers in order.
class FakeCardApi implements StaffCardApi {
  CardNext nextStep = CardNext.pin;

  /// Errors of the next [next] calls.
  final List<CardError> nextErrors = [];
  int asked = 0;

  /// Errors of the next [signIn] calls that got through; then a session.
  final List<CardException> errors = [];

  /// Every try that was sent: the PIN, or start code and new PIN.
  final List<String> sent = [];
  bool offline = false;

  /// Holds an answer until completed.
  Completer<void>? gate;

  /// Hold the answer to [next], and the connecting of [signIn].
  Completer<void>? nextGate;
  Completer<void>? connectGate;

  @override
  Future<CardNext> next({required String phoneSecret, required String cardSecret}) async {
    asked++;
    await nextGate?.future;
    if (offline) throw const CardException(CardError.notSent);
    if (nextErrors.isNotEmpty) throw CardException(nextErrors.removeAt(0));
    return nextStep;
  }

  @override
  Future<CardSession> signIn({
    required String phoneSecret,
    required String cardSecret,
    String? pin,
    String? startCode,
    String? newPin,
    required bool Function() mayGo,
  }) async {
    await connectGate?.future;
    if (offline || !mayGo()) throw const CardException(CardError.notSent);
    sent.add(pin ?? '$startCode $newPin');
    await gate?.future;
    if (errors.isNotEmpty) throw errors.removeAt(0);
    return const CardSession(accessToken: 'a', refreshToken: 'r');
  }

  @override
  Future<void> changePin({
    required String phoneSecret,
    required String cardSecret,
    required String pin,
    required String newPin,
    required String sessionToken,
    required bool Function() mayGo,
  }) async {
    await connectGate?.future;
    if (offline || !mayGo()) throw const CardException(CardError.notSent);
    sent.add('$pin > $newPin ($sessionToken)');
    await gate?.future;
    if (errors.isNotEmpty) throw errors.removeAt(0);
  }
}

/// Photo files in memory.
class FakePhotoFiles implements PhotoFiles {
  final Map<String, Uint8List> files = {};
  bool broken = false;

  @override
  Future<List<String>> names() async => [...files.keys];

  @override
  Future<void> write(String name, Uint8List bytes) async => files[name] = bytes;

  @override
  Future<Uint8List?> read(String name) async => broken ? throw Exception('cannot read') : files[name];

  @override
  Future<void> delete(String name) async => files.remove(name);
}
