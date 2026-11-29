import 'package:buspilot_vehicle/src/setup/setup_payload.dart';
import 'package:buspilot_vehicle/src/shift/shift_api.dart';
import 'package:buspilot_vehicle/src/shift/shift_models.dart';
import 'package:buspilot_vehicle/src/shift/shift_tracking.dart';
import 'package:buspilot_vehicle/src/tracking/tracking_permissions.dart';
import 'package:flutter/foundation.dart';
import 'package:permission_handler/permission_handler.dart';

const operatorId = '11111111-1111-4111-8111-111111111111';
const shiftId = '22222222-2222-4222-8222-222222222222';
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

  final Map<String, Shift> shifts = {};
  final Map<String, CrewRole> crew = {};
  MyShift? open;
  List<Checklist> checklists = [];
  ChecklistResult Function(String checklistId, Map<String, Object?> answers)? onSubmit;
  final List<(String, Map<String, Object?>, String?)> submitted = [];
  final List<String> ended = [];
  final List<String> calls = [];
  ShiftApiException? failNext;

  void _maybeFail() {
    final f = failNext;
    if (f != null) {
      failNext = null;
      throw f;
    }
  }

  @override
  String? get userId => user;

  @override
  String? get userEmail => user == null ? null : 'driver@example.org';

  String? displayName;

  @override
  String? get userDisplayName => user == null ? null : displayName;

  @override
  Future<void> sendCode(String email) async {
    calls.add('sendCode $email');
    _maybeFail();
  }

  @override
  Future<void> verifyCode(String email, String code) async {
    calls.add('verify $email $code');
    user = 'u1';
  }

  @override
  Future<void> signOut() async {
    calls.add('signOut');
    user = null;
  }

  @override
  Future<StaffRole?> staffRole(String operatorId) async {
    _maybeFail();
    return role;
  }

  @override
  Future<List<Vehicle>> vehicles(String operatorId, StaffRole role) async => vehicleList;

  @override
  Future<List<PlannedShift>> plannedShifts(String operatorId, DateTime day) async => plans;

  @override
  Future<StartShiftResult> startShift({required String vehicleId, String? deviceId, String? plannedShiftId, bool takeover = false}) async {
    _maybeFail();
    final call = StartCall(vehicleId, deviceId, plannedShiftId, takeover);
    startCalls.add(call);
    final i = startCalls.length - 1;
    final answer = startAnswers.isEmpty ? null : startAnswers[i < startAnswers.length ? i : startAnswers.length - 1];
    final name = vehicleList.where((v) => v.id == vehicleId).map((v) => v.name).firstOrNull ?? 'Bus 2';
    final r = answer?.call(call) ?? ShiftStarted(testShift(vehicleId: vehicleId, name: name, device: deviceId));
    if (r is ShiftStarted) {
      shifts[r.shift.id] = r.shift;
      crew[r.shift.id] = CrewRole.driver;
    }
    return r;
  }

  @override
  Future<String> endShift(String id) async {
    _maybeFail();
    ended.add(id);
    final s = shifts[id];
    if (s != null) {
      shifts[id] = Shift(
        id: s.id,
        vehicleId: s.vehicleId,
        vehicleName: s.vehicleName,
        trackingDeviceId: s.trackingDeviceId,
        startedAt: s.startedAt,
        endedAt: DateTime(2026, 11, 30, 17),
        endedHow: EndedHow.byHand,
      );
    }
    return crew[id] == CrewRole.assistant ? 'left' : 'ended';
  }

  @override
  Future<Shift> joinShift(String id) async {
    _maybeFail();
    final s = shifts[id] ?? testShift(id: id, device: 'bpv-otherphone000000000000000000000000');
    shifts[id] = s;
    crew[id] ??= CrewRole.assistant;
    return s;
  }

  /// Runs once inside the next shift() call (to simulate a slow answer).
  Future<void> Function()? duringShiftCall;

  @override
  Future<Shift?> shift(String id) async {
    _maybeFail();
    final hook = duringShiftCall;
    duringShiftCall = null;
    final answer = shifts[id];
    if (hook != null) await hook();
    return answer;
  }

  @override
  Future<CrewRole?> crewRole(String id) async => crew[id];

  @override
  Future<MyShift?> openShift(String operatorId) async => open;

  @override
  Future<List<Checklist>> checklistsById(List<String> ids) async => checklists.where((c) => ids.contains(c.id)).toList();

  @override
  Future<List<Checklist>> checklistsFor(String operatorId, String vehicleId, ChecklistMoment moment) async =>
      checklists.where((c) => c.moment == moment).toList();

  @override
  Future<ChecklistResult> submitChecklist({
    required String checklistId,
    required String vehicleId,
    required Map<String, Object?> answers,
    String? shiftId,
    String? deviceId,
  }) async {
    _maybeFail();
    submitted.add((checklistId, answers, shiftId));
    return onSubmit?.call(checklistId, answers) ?? ChecklistResult(id: 'r${submitted.length}', passed: true, blockingFailed: false);
  }
}

class StartCall {
  const StartCall(this.vehicleId, this.deviceId, this.plannedShiftId, this.takeover);
  final String vehicleId;
  final String? deviceId;
  final String? plannedShiftId;
  final bool takeover;
}

class FakeTracking implements ShiftTracking {
  @override
  final Listenable changes = ChangeNotifier();

  final List<String> log = [];
  bool startOk = true;

  /// False: a resume does nothing (tracking was never switched on).
  bool resumeStarts = true;

  @override
  bool running = false;

  @override
  String? error;

  @override
  Future<void> init() async {}

  @override
  Future<bool> start({required String serverUrl, required String deviceId}) async {
    log.add('start $deviceId');
    running = startOk;
    error = startOk ? null : 'no permission';
    return startOk;
  }

  @override
  Future<void> resume({required String serverUrl, required String deviceId}) async {
    log.add('resume $deviceId');
    if (resumeStarts) running = true;
  }

  @override
  Future<void> stop() async {
    log.add('stop');
    running = false;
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
