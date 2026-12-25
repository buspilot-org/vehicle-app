import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../check/system_check_api.dart' show EngineTokens;
import 'checklist_photo_api.dart';
import 'shift_api.dart';
import 'shift_models.dart';

/// A bus screen (vehicle-app#154, server#269 and server#271): a tablet or a
/// car's centre screen that stays in one bus, signed in as that bus, not as
/// a person. At the start of a shift someone taps their name in today's crew
/// list; the shift, its checklists and the trip actions then run for that
/// person through the server's `bus_*` functions.
///
/// [BusScreenShiftApi] is the [ShiftApi] of such a screen, so the usual
/// [ShiftController] and its screens run unchanged: [userId] is the person
/// picked ([pick]), not the signed-in bus, and [signOut] only clears the
/// pick (the screen stays signed in as its bus). Set up as a shelf phone, the
/// controller clears the pick at the end of every shift.

/// One person on today's crew list of the bus.
class BusCrewMember {
  const BusCrewMember({required this.userId, this.name, this.plannedShiftId, this.startsAt, this.endsAt});

  factory BusCrewMember.fromJson(Map<String, dynamic> j) => BusCrewMember(
    userId: j['user_id'] as String,
    name: cleanName(j['name']),
    plannedShiftId: j['planned_shift_id'] as String?,
    startsAt: DateTime.tryParse(j['starts_at'] as String? ?? '')?.toLocal(),
    endsAt: DateTime.tryParse(j['ends_at'] as String? ?? '')?.toLocal(),
  );

  final String userId;

  /// The person's name; null when they have not set one (shown as a short ID).
  final String? name;
  final String? plannedShiftId;
  final DateTime? startsAt;
  final DateTime? endsAt;
}

/// The screen's bus, today's crew and the bus's open shift
/// (`bus_screen_status()`).
class BusScreenStatus {
  const BusScreenStatus({
    required this.vehicle,
    required this.vehicleActive,
    required this.operator,
    required this.crew,
    this.openShiftId,
    this.openShiftDriverId,
    this.openShiftDriverName,
  });

  factory BusScreenStatus.fromJson(Map<String, dynamic> j) {
    final v = Map<String, dynamic>.from(j['vehicle'] as Map);
    final op = StaffOperator.fromRow({'role': 'driver', 'operator': j['operator']});
    if (op == null) throw const FormatException('no operator');
    final open = j['open_shift'];
    return BusScreenStatus(
      vehicle: Vehicle.fromJson(v),
      vehicleActive: v['active'] as bool? ?? true,
      operator: op,
      crew: [
        for (final c in (j['crew'] as List? ?? const []))
          if (c is Map) BusCrewMember.fromJson(Map<String, dynamic>.from(c)),
      ],
      openShiftId: open is Map ? open['id'] as String? : null,
      openShiftDriverId: open is Map ? open['driver_user_id'] as String? : null,
      openShiftDriverName: open is Map ? cleanName(open['driver_name']) : null,
    );
  }

  final Vehicle vehicle;
  final bool vehicleActive;

  /// The bus's operator (the role is always "driver": nobody is office staff
  /// on a bus screen).
  final StaffOperator operator;
  final List<BusCrewMember> crew;
  final String? openShiftId;
  final String? openShiftDriverId;
  final String? openShiftDriverName;

  BusCrewMember? member(String userId) {
    for (final c in crew) {
      if (c.userId == userId) return c;
    }
    return null;
  }
}

class BusScreenShiftApi implements ShiftApi {
  BusScreenShiftApi(this._client, {EngineTokens? tokens}) : _tokens = tokens ?? EngineTokens.of(_client);

  final SupabaseClient _client;
  final EngineTokens _tokens;

  /// A call with the bus's session; see [SupabaseShiftApi.guard].
  Future<T> _call<T>(Future<T> Function() f) => SupabaseShiftApi.guard(_tokens, f, user: () => _client.auth.currentUser?.id);

  @override
  String? get sessionUserId => _client.auth.currentUser?.id;

  @override
  Future<void> sendChecklistPhoto(String id, Uint8List jpeg) => uploadChecklistPhoto(_client, _tokens, id, jpeg);

  String? _picked;

  /// The last status read, or null before the first.
  BusScreenStatus? status;

  /// Today's crew list may be shown again after a short while without a
  /// new request (the controller asks for the person and the vehicles one
  /// after the other).
  DateTime? _statusAt;
  static const _statusFresh = Duration(seconds: 20);

  /// Whom the screen works for now: someone picked from today's list, or
  /// the driver of the bus's open shift. Null: nobody (the list shows).
  void pick(String? userId) => _picked = userId;

  /// The bus, today's crew and the open shift, read again.
  Future<BusScreenStatus> loadStatus() => _call(() async {
    final r = await _client.rpc<dynamic>('bus_screen_status');
    final s = BusScreenStatus.fromJson(Map<String, dynamic>.from(r as Map));
    status = s;
    _statusAt = DateTime.now();
    return s;
  });

  Future<BusScreenStatus> _status() async {
    final s = status;
    final at = _statusAt;
    if (s != null && at != null && DateTime.now().difference(at) < _statusFresh) return s;
    return loadStatus();
  }

  /// The driver of the bus's open shift when this screen sends its
  /// positions (started here, the app restarted since), or null.
  Future<String?> ownShiftDriver(String deviceId) async {
    final id = status?.openShiftId;
    if (id == null) return null;
    final r = await _shift(id);
    if (r == null || r.$1.endedAt != null || r.$1.trackingDeviceId != deviceId) return null;
    for (final c in r.$2) {
      if (c.role == CrewRole.driver) return c.userId;
    }
    return null;
  }

  /// Null when the bus itself is signed out (its sign-in was revoked in
  /// Office) or nobody is picked.
  @override
  String? get userId => _client.auth.currentUser == null ? null : _picked;

  @override
  String? get userEmail => null;

  String get _uid => userId ?? (throw const ShiftApiException(ShiftApiError.signedOut));

  /// Whether the bus's own sign-in is still there (Office can disconnect it).
  bool get busSignedIn => _client.auth.currentUser != null;

  static const _notHere = ShiftApiException(ShiftApiError.notAllowed);

  @override
  Future<void> sendCode(String email, {String? captchaToken}) => Future.error(_notHere);

  @override
  Future<void> verifyCode(String email, String code) => Future.error(_notHere);

  @override
  Future<void> openSession({required String accessToken, required String refreshToken}) async =>
      throw const ShiftApiException(ShiftApiError.notAllowed);

  @override
  Future<void> giveUpSession(String refreshToken) async {}

  @override
  Future<String?> renewedToken() async => throw const ShiftApiException(ShiftApiError.notAllowed);

  @override
  Future<void> signInWithPassword(String email, String password, {String? captchaToken}) => Future.error(_notHere);

  /// The person is done: the list shows again. The bus stays signed in.
  @override
  Future<void> signOut() async => _picked = null;

  @override
  Future<StaffSelf?> staffSelf(String operatorId) async {
    final uid = _uid;
    final s = await loadStatus();
    if (s.operator.id != operatorId) return null;
    final m = s.member(uid);
    final name = m?.name ?? (s.openShiftDriverId == uid ? s.openShiftDriverName : null);
    // Off today's list and not driving the open shift: not for this bus.
    if (m == null && s.openShiftDriverId != uid) return null;
    // Names are set on the person's own phone or in Office, never here
    // (ownNameRead false: the screen does not ask for one).
    return StaffSelf(operator: s.operator, ownName: name, ownNameRead: false);
  }

  /// The bus is signed in, not the person.
  @override
  Future<void> markOwnSignIn(String operatorId) async {}

  @override
  Future<String?> setOwnName(String? name) => Future.error(_notHere);

  @override
  Future<List<StaffOperator>> myOperators() async => [(await _status()).operator];

  @override
  Future<List<Vehicle>> vehicles(String operatorId, StaffRole role) async {
    final s = await _status();
    return s.vehicleActive ? [s.vehicle] : const [];
  }

  @override
  Future<List<PlannedShift>> plannedShifts(String operatorId, DateTime now) async {
    final s = await _status();
    final m = s.member(_uid);
    final id = m?.plannedShiftId;
    if (m == null || id == null || m.startsAt == null || m.endsAt == null) return const [];
    return [PlannedShift(id: id, startsAt: m.startsAt!, endsAt: m.endsAt!, vehicle: s.vehicleActive ? s.vehicle : null)];
  }

  @override
  Future<StartShiftResult> startShift({
    required String vehicleId,
    String? deviceId,
    String? plannedShiftId,
    bool takeover = false,
    String? clientId,
    DateTime? startedAt,
  }) => _call(() async {
        final r = await _client.rpc<dynamic>(
          'bus_start_shift',
          params: {
            'p_user_id': _uid,
            'p_planned_shift_id': plannedShiftId,
            'p_takeover': takeover,
            ...SupabaseShiftApi.startParams(clientId, startedAt),
          },
        );
        return StartShiftResult.fromJson(Map<String, dynamic>.from(r as Map));
      });

  /// Bookings are kept on the person's own phone.
  @override
  Future<List<VehicleBooking>> bookings(String operatorId, DateTime day) async => const [];

  @override
  Future<void> logBooking({required String bookingId, double? km, double? fuelLitres, String? notes}) => Future.error(_notHere);

  @override
  Future<TripsToday> tripsToday(String operatorId) => _call(() async {
    final r = await _client.rpc<dynamic>('bus_trips_today', params: {'p_user_id': _uid});
    return TripsToday.fromJson(Map<String, dynamic>.from(r as Map));
  });

  /// The screen stays with its bus.
  @override
  Future<StartShiftResult> changeShiftVehicle({required String shiftId, required String vehicleId, String? deviceId, bool takeover = false}) =>
      Future.error(_notHere);

  @override
  Future<String> endShift(String shiftId, {DateTime? endedAt}) => _call(() async {
    final r = await _client.rpc<dynamic>('bus_end_shift', params: {'p_shift_id': shiftId, ...SupabaseShiftApi.endedAtParam(endedAt)});
    return (r as Map)['status'] as String;
  });

  @override
  Future<String> endTripEarly(String tripInstanceId, {String? reason}) => _call(() async {
    final r = await _client.rpc<dynamic>('bus_end_trip_early', params: {'p_trip_instance_id': tripInstanceId, 'p_reason': reason});
    return (r as Map)['status'] as String;
  });

  @override
  Future<void> addShiftNote({required String id, required String shiftId, required String body, required DateTime writtenAt}) => Future.error(_notHere);

  /// Assistants join on their own phone.
  @override
  Future<Shift> joinShift(String shiftId, {String? code}) => Future.error(_notHere);

  @override
  Future<List<JoinableShift>> shiftsToJoin(String operatorId) => Future.error(_notHere);

  @override
  Future<String> joinCode(String shiftId) => _call(() async => await _client.rpc<dynamic>('bus_shift_join_code', params: {'p_shift_id': shiftId}) as String);

  /// Without names: riders can see this screen.
  @override
  Future<List<ShiftAssistant>> assistants(String shiftId) async {
    // From the read of the shift just before, not a second one.
    final read = _crewRead;
    final crew = read != null && read.shiftId == shiftId ? read.crew : (await _shift(shiftId))?.$2;
    return [
      for (final c in crew ?? const <({String userId, CrewRole role})>[])
        if (c.role == CrewRole.assistant) ShiftAssistant(userId: c.userId),
    ];
  }

  /// The driver does that on their own phone.
  @override
  Future<void> removeAssistant(String shiftId, String userId) => Future.error(_notHere);

  /// The crew of the shift read last ([_shift]).
  ({String shiftId, List<({String userId, CrewRole role})> crew})? _crewRead;

  /// One shift of this bus with its current crew (`bus_shift`), or null.
  Future<(Shift, List<({String userId, CrewRole role})>)?> _shift(String shiftId) => _call(() async {
    final r = await _client.rpc<dynamic>('bus_shift', params: {'p_shift_id': shiftId});
    if (r is! Map) return null;
    final j = Map<String, dynamic>.from(r);
    final crew = [
      for (final c in (j['crew'] as List? ?? const []))
        if (c is Map && c['user_id'] is String) (userId: c['user_id'] as String, role: c['role'] == 'driver' ? CrewRole.driver : CrewRole.assistant),
    ];
    _crewRead = (shiftId: shiftId, crew: crew);
    return (Shift.fromJson(j), crew);
  });

  /// The person picked as the shift's driver, else null. An assistant is
  /// on the shift with their own phone: the bus functions act as the
  /// driver, so on this screen an assistant's "leave" would end the whole
  /// shift.
  CrewRole? _roleIn(List<({String userId, CrewRole role})> crew) {
    final uid = userId;
    for (final c in crew) {
      if (c.userId == uid && c.role == CrewRole.driver) return CrewRole.driver;
    }
    return null;
  }

  /// Whether [userId] is an assistant on the bus's open shift (from the
  /// last status): they use their own phone, not the screen.
  Future<bool> isAssistantOnOpenShift(String userId) async {
    final id = status?.openShiftId;
    if (id == null) return false;
    final r = await _shift(id);
    if (r == null || r.$1.endedAt != null) return false;
    return r.$2.any((c) => c.userId == userId && c.role == CrewRole.assistant);
  }

  @override
  Future<Shift?> shift(String shiftId) async => (await _shift(shiftId))?.$1;

  @override
  Future<(Shift, CrewRole?)?> shiftAndRole(String shiftId) async {
    final r = await _shift(shiftId);
    return r == null ? null : (r.$1, _roleIn(r.$2));
  }

  @override
  Future<CrewRole?> crewRole(String shiftId) async {
    final r = await _shift(shiftId);
    return r == null ? null : _roleIn(r.$2);
  }

  @override
  Future<MyShift?> openShift(String operatorId) async {
    // Read by staffSelf just before, in the same load.
    final s = await _status();
    final id = s.openShiftId;
    if (id == null) return null;
    final r = await _shift(id);
    if (r == null || r.$1.endedAt != null) return null;
    final role = _roleIn(r.$2);
    return role == null ? null : MyShift(r.$1, role);
  }

  /// The bus's checklists (`bus_checklists()`: the screen cannot read the
  /// table), the same rows as on a phone.
  Future<List<Map<String, dynamic>>> _checklists() => _call(() async {
    final r = await _client.rpc<dynamic>('bus_checklists');
    return [
      for (final c in (r as List? ?? const []))
        if (c is Map) Map<String, dynamic>.from(c),
    ];
  });

  @override
  Future<List<Checklist>> checklistsById(List<String> ids) async {
    if (ids.isEmpty) return const <Checklist>[];
    final rows = await _checklists();
    return [
      for (final r in rows)
        if (ids.contains(r['id'])) Checklist.fromJson(r),
    ];
  }

  @override
  Future<List<Checklist>> checklistsFor(String operatorId, String vehicleId, ChecklistMoment moment) async {
    final rows = await _checklists();
    return [
      for (final r in rows)
        if (r['moment'] == momentName(moment) && SupabaseShiftApi.appliesTo(r, vehicleId)) Checklist.fromJson(r),
    ];
  }

  @override
  Future<List<Checklist>> shiftChecklists(String operatorId) async => [
    for (final r in await _checklists())
      if (r['moment'] != momentName(ChecklistMoment.beforeTrip)) Checklist.fromJson(r),
  ];

  /// Earlier answers are the person's own records, which the bus cannot
  /// read: nothing is filled in.
  @override
  Future<Map<String, Object?>> checklistPrefill(String checklistId) async => const <String, Object?>{};

  /// Answering a mistaken "no" again needs the person's own records: on
  /// their phone, or the office confirms.
  @override
  Future<bool> canAnswerAgain(List<String> recordIds) async => false;

  @override
  Future<ChecklistResult> submitChecklist({
    required String checklistId,
    required String vehicleId,
    required Map<String, Object?> answers,
    String? shiftId,
    String? deviceId,
    String? clientId,
    DateTime? checkedAt,
  }) => _call(() async {
    final r = await _client.rpc<dynamic>(
      'bus_submit_checklist',
      params: {
        'p_user_id': _uid,
        'p_checklist_id': checklistId,
        'p_answers': answers,
        'p_shift_id': shiftId,
        ...SupabaseShiftApi.runParams(clientId, checkedAt),
      },
    );
    return ChecklistResult.fromJson(Map<String, dynamic>.from(r as Map));
  });
}

/// What `bus-screen-sign-in` answers for a code from Office.
class BusScreenSignIn {
  const BusScreenSignIn({required this.refreshToken, required this.deviceId, required this.vehicleName, required this.operatorId});

  final String refreshToken;

  /// The screen's own tracking ID (`bps-` + 32 hex), used for every shift.
  final String deviceId;
  final String vehicleName;
  final String operatorId;
}

/// Why a code did not work.
enum BusScreenCodeError { invalidCode, network, failed }

class BusScreenCodeException implements Exception {
  const BusScreenCodeException(this.error);
  final BusScreenCodeError error;

  @override
  String toString() => 'BusScreenCodeException($error)';
}

/// The code as typed, or null when it cannot be one: 12 letters and digits,
/// dashes and spaces ignored, any case (`ABCD-EF23-4567`).
String? normalizeBusScreenCode(String typed) {
  final plain = typed.toUpperCase().replaceAll(RegExp(r'[\s\-‐‑–—ー－]'), '');
  return RegExp(r'^[A-Z0-9]{12}$').hasMatch(plain) ? '${plain.substring(0, 4)}-${plain.substring(4, 8)}-${plain.substring(8)}' : null;
}

/// Redeems [code] with the `bus-screen-sign-in` Edge Function of the service
/// at [supabaseUrl]. The function waits at least a second per answer.
Future<BusScreenSignIn> redeemBusScreenCode({
  required String supabaseUrl,
  required String publishableKey,
  required String code,
  http.Client? client,
}) async {
  final c = client ?? http.Client();
  try {
    final res = await c
        .post(
          Uri.parse('${supabaseUrl.replaceFirst(RegExp(r'/+$'), '')}/functions/v1/bus-screen-sign-in'),
          headers: {'apikey': publishableKey, 'Content-Type': 'application/json'},
          body: jsonEncode({'code': code}),
        )
        .timeout(const Duration(seconds: 20));
    if (res.statusCode == 400) throw const BusScreenCodeException(BusScreenCodeError.invalidCode);
    if (res.statusCode != 200) throw const BusScreenCodeException(BusScreenCodeError.failed);
    final j = jsonDecode(utf8.decode(res.bodyBytes));
    final session = j is Map ? j['session'] : null;
    final vehicle = j is Map ? j['vehicle'] : null;
    final operator = j is Map ? j['operator'] : null;
    final refresh = session is Map ? session['refresh_token'] : null;
    final deviceId = j is Map ? j['device_id'] : null;
    if (refresh is! String || deviceId is! String || vehicle is! Map || operator is! Map || operator['id'] is! String) {
      throw const BusScreenCodeException(BusScreenCodeError.failed);
    }
    return BusScreenSignIn(
      refreshToken: refresh,
      deviceId: deviceId,
      vehicleName: vehicle['name'] as String? ?? '',
      operatorId: operator['id'] as String,
    );
  } on BusScreenCodeException {
    rethrow;
  } on FormatException {
    throw const BusScreenCodeException(BusScreenCodeError.failed);
  } on Object {
    // Offline, TLS failure, timeout.
    throw const BusScreenCodeException(BusScreenCodeError.network);
  } finally {
    if (client == null) c.close();
  }
}
