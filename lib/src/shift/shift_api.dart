import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:http/http.dart' show ClientException;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../check/system_check_api.dart' show EngineTokens;
import 'checklist_photo_api.dart';
import 'shift_models.dart';

/// Why a server call failed, for the message the person sees.
enum ShiftApiError {
  /// No connection or the server did not answer.
  network,

  /// The server is there but cannot answer now (a gateway or database
  /// error, a busy or restarting database): try again in a moment.
  serverBusy,

  /// The email code is wrong or expired.
  invalidCode,

  /// Too many codes requested; wait a minute.
  rateLimited,

  /// Supabase Auth refused the captcha token (`captcha_failed`), or no
  /// token could be had (vehicle-app#92).
  captchaFailed,

  /// Supabase Auth wants a captcha token, but this build has no site key:
  /// only a new app version helps.
  captchaNotSetUp,

  /// Signed out or the session expired.
  signedOut,

  /// Someone else's drive goes on on this phone (vehicle-app#186): made by
  /// the app, not an answer of the server.
  otherPersonsShift,

  /// Not allowed (not a driver of this vehicle, not staff, …).
  notAllowed,

  /// The vehicle is inactive, or this phone's ID cannot track here
  /// (`P0001` of `start_shift`).
  refused,

  /// The office changed the checklist while it was open (an answer for an
  /// item that no longer exists, or a new item without an answer): load it
  /// again and ask again.
  checklistChanged,

  /// A checklist text answer is longer than the server takes (`22023`, hint
  /// `limit:checklist_answer:1000`, vehicle-app#91). The field stops at
  /// 1000 characters, but it counts what the person sees as one character
  /// and the server counts code points, so emoji can still go over.
  answerTooLong,

  /// The operator reached a limit on rows the apps create (`54000`, hint
  /// `limit:<key>:<n>`, server#135, vehicle-app#99). [ShiftApiException.detail]
  /// has the hint; keys ending in `_per_day` reset the next local day.
  limitReached,

  /// The server has a record with this ID already (`23505`): a checklist run
  /// whose reply was lost, sent again with its shift (vehicle-app#220).
  alreadySaved,

  /// The current drive was started without signal and the server does not
  /// have it yet (vehicle-app#220): made by the app.
  startNotSent,

  /// Anything else; [ShiftApiException.detail] has the server's text.
  other,
}

class ShiftApiException implements Exception {
  const ShiftApiException(this.error, [this.detail]);

  final ShiftApiError error;
  final String? detail;

  /// The server could not be reached or could not answer now: a write
  /// waiting to be sent is kept (vehicle-app#189).
  bool get unreachable => error == ShiftApiError.network || error == ShiftApiError.serverBusy;

  /// Not refused for good: a shift end or its checklist waits on the phone
  /// and goes out later, with a connection or after the next sign-in
  /// (vehicle-app#186).
  bool get mayWait => unreachable || error == ShiftApiError.signedOut;

  @override
  String toString() => 'ShiftApiException($error${detail == null ? '' : ': $detail'})';
}

/// What a crew member sees about their own shift.
class MyShift {
  const MyShift(this.shift, this.role);
  final Shift shift;
  final CrewRole role;
}

/// The server calls the shift flow needs. [SupabaseShiftApi] is the real
/// one; widget tests use a fake.
abstract class ShiftApi {
  /// The signed-in user's ID, or null.
  String? get userId;

  /// Whose session the calls go with. The same as [userId], except on a bus
  /// screen: there it is the bus, whoever drives.
  String? get sessionUserId;

  /// The signed-in user's email, for the account line.
  String? get userEmail;

  /// Sends a one-time code to [email]. Never creates an account (accounts
  /// are made by invitation in Office), and says nothing about whether one
  /// exists. [captchaToken]: a Turnstile token when the build has a site
  /// key (each token works once).
  Future<void> sendCode(String email, {String? captchaToken});

  Future<void> verifyCode(String email, String code);

  /// Signs in with the tokens a staff card opened (vehicle-app#204).
  Future<void> openSession({required String accessToken, required String refreshToken});

  /// That session is not wanted (any more): signs out of it, also when
  /// [openSession] gets its answer only later.
  Future<void> giveUpSession(String refreshToken);

  /// A new access token of the session, whatever the phone's clock says; null
  /// when nobody is signed in, or the server has ended the session.
  Future<String?> renewedToken();

  /// Password sign-in, only for app store reviewers (server#64): the server
  /// refuses it for every other account.
  Future<void> signInWithPassword(String email, String password, {String? captchaToken});

  Future<void> signOut();

  /// The signed-in person at [operatorId] (vehicle-app#108): their role,
  /// the operator's current names and their names (their own, and the name
  /// the office suggested when inviting them, server#202); null when they are
  /// not staff there. Read on every load, never kept on the
  /// phone, so a renamed operator or person shows the new name.
  Future<StaffSelf?> staffSelf(String operatorId);

  /// Notes that the person opened [operatorId] in a session of their own
  /// (`mark_own_sign_in`, server#391): only then can the office make them a
  /// staff card. The server does not count a session opened with a card.
  Future<void> markOwnSignIn(String operatorId);

  /// Sets (or with null, clears) the signed-in person's own name
  /// (`set_staff_display_name`, server#202): the only name anyone sets.
  /// Returns the stored name. [ShiftApiError.refused]: too long or with
  /// characters that cannot be used; [ShiftApiError.notAllowed]: no longer
  /// staff anywhere.
  Future<String?> setOwnName(String? name);

  /// The operators where the signed-in user is staff, for choosing one
  /// after sign-in without a setup code (vehicle-app#82).
  Future<List<StaffOperator>> myOperators();

  /// The vehicles the user may start a shift on: all active vehicles for
  /// owners and editors, the driver's vehicles for drivers.
  Future<List<Vehicle>> vehicles(String operatorId, StaffRole role);

  /// The user's planned shifts at [now] (local time), earliest first: all of
  /// today's, and yesterday's that are not over yet (a shift planned past
  /// midnight belongs to the day before, vehicle-app#195).
  Future<List<PlannedShift>> plannedShifts(String operatorId, DateTime now);

  /// [clientId]: the shift's ID made on the phone; sent again with the same
  /// one, the server answers with the first shift. [startedAt]: a start made
  /// without signal and sent later (vehicle-app#220): the server
  /// always takes it with that time, next to anyone else's shift on the bus.
  Future<StartShiftResult> startShift({
    required String vehicleId,
    String? deviceId,
    String? plannedShiftId,
    bool takeover = false,
    String? clientId,
    DateTime? startedAt,
  });

  /// The user's vehicle bookings as driver that take up part of [day]
  /// (local date), earliest first: not cancelled, no blocks (server#156,
  /// vehicle-app#114).
  Future<List<VehicleBooking>> bookings(String operatorId, DateTime day);

  /// Saves the trip log of a booking (`log_vehicle_booking`); null clears a
  /// value. [ShiftApiError.refused]: not started yet or cancelled;
  /// [ShiftApiError.notAllowed]: not this person's booking (any more).
  Future<void> logBooking({required String bookingId, double? km, double? fuelLitres, String? notes});

  /// Today's trips per vehicle of [operatorId] (`vehicle_trips_today`).
  Future<TripsToday> tripsToday(String operatorId);

  /// Moves the open shift to [vehicleId] without ending it
  /// (`change_shift_vehicle`): the same answers as [startShift]. [deviceId]
  /// is the phone that tracks on the new bus; null keeps the shift's phone.
  Future<StartShiftResult> changeShiftVehicle({required String shiftId, required String vehicleId, String? deviceId, bool takeover = false});

  /// Returns the status: `ended`, `left` or `already_ended`. [endedAt]:
  /// when the driver ended it on the phone (an end sent later, server#348;
  /// the server keeps it between the start and now); null: now.
  Future<String> endShift(String shiftId, {DateTime? endedAt});

  /// Ends a trip early (`end_trip_early`, server#237): `cancelled` (not
  /// started: it won't run), `ended` (ends here), `completed` (at the final
  /// stop) or `already_ended`. [reason]: `breakdown`, `accident`,
  /// `road_closed`, `other`, or null. Crew of the bus's open shift only
  /// ([ShiftApiError.notAllowed] for a trip any bus may run).
  Future<String> endTripEarly(String tripInstanceId, {String? reason});

  /// Saves a note to the office with the shift (`add_shift_note`,
  /// server#427). [id] is made on the phone: sent again, it is saved once.
  /// [writtenAt]: when it was written (a note sent later).
  Future<void> addShiftNote({required String id, required String shiftId, required String body, required DateTime writtenAt});

  /// The operator's running shifts to join as an assistant
  /// (`shifts_to_join`, server#35).
  Future<List<JoinableShift>> shiftsToJoin(String operatorId);

  /// Joins a shift as an assistant. [code]: from the driver's phone
  /// ([JoinCode]); null: picked from [shiftsToJoin]. Refused
  /// ([ShiftApiError.refused]) when the shift has ended or the code is an
  /// old one, [ShiftApiError.notAllowed] when the driver took the person off
  /// the shift: then it takes the code.
  Future<Shift> joinShift(String shiftId, {String? code});

  /// The code for assistants of the driver's own open shift.
  Future<String> joinCode(String shiftId);

  /// Who rides along on the driver's own open shift.
  Future<List<ShiftAssistant>> assistants(String shiftId);

  /// The driver takes an assistant off their open shift.
  Future<void> removeAssistant(String shiftId, String userId);

  /// The shift, or null when the user may no longer see it.
  Future<Shift?> shift(String shiftId);

  /// The user's role on the shift, or null when not on its crew.
  Future<CrewRole?> crewRole(String shiftId);

  /// The shift and the user's role on it, in one request (vehicle-app#132);
  /// null when the user may no longer see the shift, a null role when they
  /// are not on its crew.
  Future<(Shift, CrewRole?)?> shiftAndRole(String shiftId);

  /// An open shift the user is on (for a phone that lost its state).
  Future<MyShift?> openShift(String operatorId);

  Future<List<Checklist>> checklistsById(List<String> ids);

  /// Active checklists of [moment] that apply to [vehicleId].
  Future<List<Checklist>> checklistsFor(String operatorId, String vehicleId, ChecklistMoment moment);

  /// The active shift-start and shift-end checklists of every vehicle
  /// ([Checklist.vehicleIds]), to keep on the phone for a drive without
  /// signal (vehicle-app#220).
  Future<List<Checklist>> shiftChecklists(String operatorId);

  /// The person's last answers to the checklist's prefilled items
  /// (`checklist_prefill`): item ID → value. Items with nothing to fill in
  /// are left out.
  Future<Map<String, Object?>> checklistPrefill(String checklistId);

  /// Whether answering the short alcohol check again clears every held
  /// record in [recordIds] (`start_shift` → `blocked`): each one is a
  /// shift-start short check that failed only on "I have not drunk" (the
  /// rule of `submit_checklist`). False when unsure.
  Future<bool> canAnswerAgain(List<String> recordIds);

  /// Sends one checklist run. [clientId]: the run's ID made on the phone
  /// (server#348): sent again with the same ID, the server returns the first
  /// result and records nothing new. [checkedAt]: when it was answered (a
  /// run sent later; the server keeps it within the last 24 hours). Both
  /// are sent only when given, so servers before server#348 keep working.
  Future<ChecklistResult> submitChecklist({
    required String checklistId,
    required String vehicleId,
    required Map<String, Object?> answers,
    String? shiftId,
    String? deviceId,
    String? clientId,
    DateTime? checkedAt,
  });

  /// Sends the photo [id] of a checklist run that the server has
  /// (server#32). [ShiftApiError.notAllowed]: the server does not expect it
  /// (any more).
  Future<void> sendChecklistPhoto(String id, Uint8List jpeg);
}

class SupabaseShiftApi implements ShiftApi {
  /// [tokens]: shared with the engine calls, so that their refreshes wait
  /// for each other.
  SupabaseShiftApi(this._client, {EngineTokens? tokens}) : _tokens = tokens ?? EngineTokens.of(_client);

  final SupabaseClient _client;
  final EngineTokens _tokens;

  /// A call with the person's session; see [guard].
  Future<T> _call<T>(Future<T> Function() f) => guard(_tokens, f, user: () => userId);

  static const _vehicleCols = 'id,name,sign_in_required,active';

  @override
  String? get userId => _client.auth.currentUser?.id;

  @override
  String? get sessionUserId => userId;

  @override
  Future<void> sendChecklistPhoto(String id, Uint8List jpeg) => uploadChecklistPhoto(_client, _tokens, id, jpeg);

  @override
  String? get userEmail => _client.auth.currentUser?.email;

  String get _uid => userId ?? (throw const ShiftApiException(ShiftApiError.signedOut));

  @override
  Future<void> sendCode(String email, {String? captchaToken}) =>
      _answered(() => _client.auth.signInWithOtp(email: email.trim(), shouldCreateUser: false, captchaToken: captchaToken));

  @override
  Future<void> verifyCode(String email, String code) =>
      _answered(() => _client.auth.verifyOTP(email: email.trim(), token: code, type: OtpType.email));

  /// The library's `setSession` stores the session whenever its answer comes,
  /// even minutes after we stopped waiting: over the session of the next
  /// person. So the token is checked first, and stored only when that
  /// answered in time and nothing else happened meanwhile.
  @override
  Future<void> openSession({required String accessToken, required String refreshToken}) async {
    final attempt = ++_opening;
    final user = (await _answered(() => _client.auth.getUser(accessToken))).user;
    if (attempt != _opening || user == null) throw const ShiftApiException(ShiftApiError.signedOut);
    final session = Session(accessToken: accessToken, refreshToken: refreshToken, user: user, tokenType: 'bearer');
    if (!session.isExpired && _client.auth.currentUser?.id != user.id) {
      // Stores it without another request.
      await _client.auth.recoverSession(jsonEncode(session.toJson()));
    } else {
      // The phone's clock is wrong, or an older session of the same person is
      // still there: only the library's own way renews and stores it then.
      var waiting = true;
      final setting = _client.auth.setSession(refreshToken, accessToken: accessToken);
      unawaited(
        setting.then<void>((r) async {
          final late = r.session?.accessToken;
          if (!waiting && late != null && _client.auth.currentSession?.accessToken == late) await signOut();
        }, onError: (_) {}),
      );
      try {
        await _answered(() => setting);
      } finally {
        waiting = false;
      }
    }
    _opened = (from: refreshToken, accessToken: _client.auth.currentSession?.accessToken);
  }

  /// The latest try to open a session; an older one no longer counts.
  int _opening = 0;
  ({String from, String? accessToken})? _opened;

  @override
  Future<void> giveUpSession(String refreshToken) async {
    _opening++;
    final o = _opened;
    if (o != null && o.from == refreshToken && o.accessToken != null && _client.auth.currentSession?.accessToken == o.accessToken) await signOut();
  }

  @override
  Future<String?> renewedToken() async {
    if (userId == null) return null;
    try {
      await _answered(() => _client.auth.refreshSession(), session: true);
    } on ShiftApiException catch (e) {
      if (userId == null) return null;
      // Refused for now (too many at once), but the session is still there.
      throw e.unreachable ? e : const ShiftApiException(ShiftApiError.serverBusy);
    }
    return _client.auth.currentSession?.accessToken;
  }

  @override
  Future<void> signInWithPassword(String email, String password, {String? captchaToken}) =>
      _answered(() => _client.auth.signInWithPassword(email: email.trim(), password: password, captchaToken: captchaToken));

  @override
  Future<void> signOut() async {
    try {
      // Local: also signs out offline; the refresh token is dropped.
      // The server is told too, but nobody waits long for that.
      await _client.auth.signOut(scope: SignOutScope.local).timeout(const Duration(seconds: 5));
    } on Exception {
      // The local session is gone either way.
    }
  }

  @override
  Future<StaffSelf?> staffSelf(String operatorId) async {
    // Row-level security: one's own staff role, with its operator and the
    // name the office suggested (server#202).
    final row = await _call(
      () => _client.from('staff_role').select('role, display_name, operator:operator_id(id, name)').eq('operator_id', operatorId).eq('user_id', _uid).maybeSingle(),
    );
    final op = row == null ? null : StaffOperator.fromRow(row);
    if (op == null) return null;
    final own = await _ownName();
    return StaffSelf(operator: op, ownName: own.name, ownNameRead: own.read, givenName: cleanName(row!['display_name']));
  }

  /// The person's own name (`staff_profile`, readable only by the person),
  /// or null. Not Auth metadata: the server no longer keeps names there
  /// (server#32). Its own short wait: when it cannot be read (`read` false),
  /// the check-in still loads and the name kept on the phone stands in.
  Future<({String? name, bool read})> _ownName() async {
    try {
      final row = await _client.from('staff_profile').select('display_name').eq('user_id', _uid).maybeSingle().timeout(const Duration(seconds: 5));
      return (name: cleanName(row?['display_name']), read: true);
    } on Exception {
      return (name: null, read: false);
    }
  }

  @override
  Future<void> markOwnSignIn(String operatorId) =>
      _call(() => _client.rpc<dynamic>('mark_own_sign_in', params: {'p_operator_id': operatorId}));

  @override
  Future<String?> setOwnName(String? name) => _call(() async {
    try {
      final saved = await _client.rpc<dynamic>('set_staff_display_name', params: {'p_user_id': _uid, 'p_display_name': name});
      return cleanName(saved);
    } on PostgrestException catch (e) {
      // Too long or with control characters.
      if (e.code == '22023') throw ShiftApiException(ShiftApiError.refused, e.message);
      rethrow;
    }
  });

  @override
  Future<List<StaffOperator>> myOperators() => _call(() async {
    // Row-level security: own staff roles, and the operators one is staff of.
    final rows = await _client.from('staff_role').select('role, operator:operator_id(id, name)').eq('user_id', _uid);
    return [for (final r in rows) ?StaffOperator.fromRow(r)];
  });

  @override
  Future<List<Vehicle>> vehicles(String operatorId, StaffRole role) => _call(() async {
    final List<Map<String, dynamic>> rows;
    if (role == StaffRole.driver) {
      final dv = await _client.from('driver_vehicle').select('vehicle($_vehicleCols)').eq('operator_id', operatorId).eq('user_id', _uid);
      rows = [for (final r in dv) if (r['vehicle'] is Map<String, dynamic>) r['vehicle'] as Map<String, dynamic>];
    } else {
      rows = await _client.from('vehicle').select(_vehicleCols).eq('operator_id', operatorId);
    }
    final list = [for (final r in rows) if (r['active'] == true) Vehicle.fromJson(r)];
    list.sort((a, b) => a.name.compareTo(b.name));
    return list;
  });

  @override
  Future<List<PlannedShift>> plannedShifts(String operatorId, DateTime now) => _call(() async {
    final rows = await _client
        .from('planned_shift')
        .select('id,starts_at,ends_at,note,vehicle($_vehicleCols)')
        .eq('operator_id', operatorId)
        .eq('user_id', _uid)
        .or(plannedNow(now))
        .order('starts_at', ascending: true);
    return [
      for (final r in rows)
        PlannedShift.fromJson({...r, if (r['vehicle'] is Map && (r['vehicle'] as Map)['active'] != true) 'vehicle': null}),
    ];
  });

  /// The `or` filter of [plannedShifts].
  @visibleForTesting
  static String plannedNow(DateTime now) {
    String date(DateTime d) => '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
    final yesterday = DateTime(now.year, now.month, now.day - 1);
    return 'service_date.eq.${date(now)},and(service_date.eq.${date(yesterday)},ends_at.gt."${now.toUtc().toIso8601String()}")';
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
        final r = await _client.rpc(
          'start_shift',
          params: {
            'p_vehicle_id': vehicleId,
            'p_device_id': deviceId,
            'p_planned_shift_id': plannedShiftId,
            'p_takeover': takeover,
            ...startParams(clientId, startedAt),
          },
        );
        return StartShiftResult.fromJson(Map<String, dynamic>.from(r as Map));
      });

  @override
  Future<List<VehicleBooking>> bookings(String operatorId, DateTime day) => _call(() async {
    final dayStart = DateTime(day.year, day.month, day.day);
    final dayEnd = DateTime(day.year, day.month, day.day + 1);
    final rows = await _client
        .from('vehicle_booking')
        .select('id,starts_at,ends_at,purpose,vehicle_id,log_km,log_fuel_litres,log_notes,logged_at,vehicle(id,name)')
        .eq('operator_id', operatorId)
        .eq('driver_id', _uid)
        .eq('kind', 'booking')
        .isFilter('cancelled_at', null)
        .lt('starts_at', dayEnd.toUtc().toIso8601String())
        .gt('ends_at', dayStart.toUtc().toIso8601String())
        .order('starts_at', ascending: true)
        .limit(20);
    return [for (final r in rows) ?VehicleBooking.fromJson(r)];
  });

  @override
  Future<void> logBooking({required String bookingId, double? km, double? fuelLitres, String? notes}) => _call(() async {
    try {
      await _client.rpc('log_vehicle_booking', params: {'p_booking_id': bookingId, 'p_km': km, 'p_fuel_litres': fuelLitres, 'p_notes': notes});
    } on PostgrestException catch (e) {
      // Not started yet, cancelled meanwhile.
      if (e.code == '22023') throw ShiftApiException(ShiftApiError.refused, e.message);
      rethrow;
    }
  });

  @override
  Future<TripsToday> tripsToday(String operatorId) => _call(() async {
    final r = await _client.rpc('vehicle_trips_today', params: {'p_operator_id': operatorId});
    return TripsToday.fromJson(Map<String, dynamic>.from(r as Map));
  });

  @override
  Future<StartShiftResult> changeShiftVehicle({required String shiftId, required String vehicleId, String? deviceId, bool takeover = false}) =>
      _call(() async {
        final r = await _client.rpc(
          'change_shift_vehicle',
          params: {'p_shift_id': shiftId, 'p_vehicle_id': vehicleId, 'p_device_id': deviceId, 'p_takeover': takeover},
        );
        return StartShiftResult.fromJson(Map<String, dynamic>.from(r as Map));
      });

  @override
  Future<String> endShift(String shiftId, {DateTime? endedAt}) => _call(() async {
    final r = await _client.rpc('end_shift', params: {'p_shift_id': shiftId, ...endedAtParam(endedAt)});
    return (r as Map)['status'] as String;
  });

  @override
  Future<String> endTripEarly(String tripInstanceId, {String? reason}) => _call(() async {
    final r = await _client.rpc('end_trip_early', params: {'p_trip_instance_id': tripInstanceId, 'p_reason': reason});
    return (r as Map)['status'] as String;
  });

  @override
  Future<void> addShiftNote({required String id, required String shiftId, required String body, required DateTime writtenAt}) => _call(
    () => _client.rpc<dynamic>(
      'add_shift_note',
      params: {'p_id': id, 'p_shift_id': shiftId, 'p_body': body, 'p_written_at': writtenAt.toUtc().toIso8601String()},
    ),
  );

  @override
  Future<List<JoinableShift>> shiftsToJoin(String operatorId) => _call(() async {
    final rows = await _client.rpc<dynamic>('shifts_to_join', params: {'p_operator_id': operatorId});
    return [for (final r in rows as List) JoinableShift.fromJson(Map<String, dynamic>.from(r as Map))];
  });

  @override
  Future<Shift> joinShift(String shiftId, {String? code}) => _call(() async {
    final r = await _client.rpc('join_shift', params: {'p_shift_id': shiftId, 'p_code': ?code});
    return Shift.fromJson(Map<String, dynamic>.from((r as Map)['shift'] as Map));
  });

  @override
  Future<String> joinCode(String shiftId) => _call(() async => await _client.rpc<dynamic>('shift_join_code', params: {'p_shift_id': shiftId}) as String);

  @override
  Future<List<ShiftAssistant>> assistants(String shiftId) => _call(() async {
    final rows = await _client.rpc<dynamic>('shift_assistants', params: {'p_shift_id': shiftId});
    return [for (final r in rows as List) ShiftAssistant.fromJson(Map<String, dynamic>.from(r as Map))];
  });

  @override
  Future<void> removeAssistant(String shiftId, String userId) =>
      _call(() => _client.rpc<dynamic>('remove_shift_assistant', params: {'p_shift_id': shiftId, 'p_user_id': userId}));

  /// The columns [Shift.fromJson] reads, not all of the table's.
  static const _shiftColumns = 'id,vehicle_id,vehicle_name,tracking_device_id,started_at,ended_at,ended_how,ended_by';

  @override
  Future<Shift?> shift(String shiftId) => _call(() async {
    final r = await _client.from('shift').select(_shiftColumns).eq('id', shiftId).maybeSingle();
    return r == null ? null : Shift.fromJson(r);
  });

  @override
  Future<(Shift, CrewRole?)?> shiftAndRole(String shiftId) => _call(() async {
    // The crew rows filter the embed only: the shift comes without them
    // when the user left its crew.
    final r = await _client
        .from('shift')
        .select('$_shiftColumns,shift_crew(role)')
        .eq('id', shiftId)
        .eq('shift_crew.user_id', _uid)
        .isFilter('shift_crew.left_at', null)
        .maybeSingle();
    if (r == null) return null;
    final crew = (r['shift_crew'] as List?) ?? const [];
    final role = crew.isEmpty ? null : _role((crew.first as Map)['role']);
    return (Shift.fromJson(r), role);
  });

  @override
  Future<CrewRole?> crewRole(String shiftId) => _call(() async {
    final r = await _client
        .from('shift_crew')
        .select('role')
        .eq('shift_id', shiftId)
        .eq('user_id', _uid)
        .isFilter('left_at', null)
        .maybeSingle();
    return _role(r?['role']);
  });

  static CrewRole? _role(Object? code) => switch (code) {
    'driver' => CrewRole.driver,
    'assistant' => CrewRole.assistant,
    _ => null,
  };

  @override
  Future<MyShift?> openShift(String operatorId) => _call(() async {
    final rows = await _client
        .from('shift_crew')
        // Only open shifts, the newest, with the columns the app reads
        // (vehicle-app#135): the crew rows of every past shift stay.
        .select('role,shift!inner($_shiftColumns)')
        .eq('operator_id', operatorId)
        .eq('user_id', _uid)
        .isFilter('left_at', null)
        .isFilter('shift.ended_at', null)
        .order('joined_at', ascending: false)
        .limit(1);
    for (final r in rows) {
      final s = r['shift'];
      if (s is Map<String, dynamic> && s['ended_at'] == null) {
        return MyShift(Shift.fromJson(s), r['role'] == 'driver' ? CrewRole.driver : CrewRole.assistant);
      }
    }
    return null;
  });

  static const _checklistCols = 'id,name,moment,sort_order,template,template_kind,checklist_item(*),checklist_vehicle(vehicle_id)';

  @override
  Future<List<Checklist>> checklistsById(List<String> ids) => _call(() async {
    if (ids.isEmpty) return const <Checklist>[];
    final rows = await _client.from('checklist').select(_checklistCols).inFilter('id', ids).order('sort_order', ascending: true).order('id', ascending: true);
    return [for (final r in rows) Checklist.fromJson(r)];
  });

  @override
  Future<List<Checklist>> checklistsFor(String operatorId, String vehicleId, ChecklistMoment moment) => _call(() async {
    final rows = await _client
        .from('checklist')
        .select(_checklistCols)
        .eq('operator_id', operatorId)
        .eq('moment', momentName(moment))
        .eq('active', true)
        .order('sort_order', ascending: true)
        .order('id', ascending: true);
    return [
      for (final r in rows)
        if (_appliesTo(r, vehicleId)) Checklist.fromJson(r),
    ];
  });

  @override
  Future<List<Checklist>> shiftChecklists(String operatorId) => _call(() async {
    final rows = await _client
        .from('checklist')
        .select(_checklistCols)
        .eq('operator_id', operatorId)
        .inFilter('moment', [momentName(ChecklistMoment.shiftStart), momentName(ChecklistMoment.shiftEnd)])
        .eq('active', true)
        .order('sort_order', ascending: true)
        .order('id', ascending: true);
    return [for (final r in rows) Checklist.fromJson(r)];
  });

  /// A checklist without vehicles applies to all vehicles.
  static bool appliesTo(Map<String, dynamic> r, String vehicleId) => _appliesTo(r, vehicleId);

  static bool _appliesTo(Map<String, dynamic> r, String vehicleId) {
    final cv = (r['checklist_vehicle'] as List?) ?? const [];
    return cv.isEmpty || cv.any((v) => v is Map && v['vehicle_id'] == vehicleId);
  }

  @override
  Future<Map<String, Object?>> checklistPrefill(String checklistId) => _call(() async {
    final r = await _client.rpc('checklist_prefill', params: {'p_checklist_id': checklistId});
    return r is Map ? Map<String, Object?>.from(r) : const <String, Object?>{};
  });

  @override
  Future<bool> canAnswerAgain(List<String> recordIds) async {
    if (recordIds.isEmpty) return false;
    try {
      final rows = await _call(
        () => _client.from('checklist_record').select('id,template,template_kind,moment,answers').inFilter('id', recordIds),
      );
      return rows.length == recordIds.toSet().length && rows.every(_mistakenNo);
    } on ShiftApiException {
      return false;
    }
  }

  static bool _mistakenNo(Map<String, dynamic> r) =>
      r['template'] == 'alcohol_check' &&
      r['template_kind'] == 'short' &&
      r['moment'] == 'shift_start' &&
      ((r['answers'] as List?) ?? const []).every((a) => a is Map && (a['key'] == 'no_alcohol' || a['ok'] != false));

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
    final r = await _client.rpc(
      'submit_checklist',
      params: {
        'p_checklist_id': checklistId,
        'p_vehicle_id': vehicleId,
        'p_answers': answers,
        'p_shift_id': shiftId,
        'p_device_id': deviceId,
        ...runParams(clientId, checkedAt),
      },
    );
    return ChecklistResult.fromJson(Map<String, dynamic>.from(r as Map));
  });

  /// `p_ended_at` of `end_shift`, only when given (servers before
  /// server#348 do not know it).
  static Map<String, Object> endedAtParam(DateTime? endedAt) => {
    if (endedAt != null) 'p_ended_at': endedAt.toUtc().toIso8601String(),
  };

  /// `p_client_id` and `p_started_at` of `start_shift`, only when given.
  static Map<String, Object> startParams(String? clientId, DateTime? startedAt) => {
    'p_client_id': ?clientId,
    if (startedAt != null) 'p_started_at': startedAt.toUtc().toIso8601String(),
  };

  /// `p_client_id` and `p_checked_at` of `submit_checklist`, only when given.
  static Map<String, Object> runParams(String? clientId, DateTime? checkedAt) => {
    'p_client_id': ?clientId,
    if (checkedAt != null) 'p_checked_at': checkedAt.toUtc().toIso8601String(),
  };

  /// `submit_checklist` refused the answers because the items changed since
  /// the checklist was loaded (the office switched the alcohol check kind).
  static bool checklistChanged(String? code, String message) =>
      code == '22023' && (message.startsWith('answer for an unknown item') || message.startsWith('missing answer for item'));

  /// Maps a Supabase Auth error. A 5xx (Supabase could not reach
  /// Cloudflare to check a captcha, for example) arrives as
  /// [AuthRetryableFetchException] and reads as no connection.
  @visibleForTesting
  static ShiftApiException authError(AuthException e) {
    if (e.statusCode == '429' || e.code == 'over_email_send_rate_limit') {
      return const ShiftApiException(ShiftApiError.rateLimited);
    }
    // Also a 400: before the code check below.
    if (e.code == 'captcha_failed') return ShiftApiException(ShiftApiError.captchaFailed, e.message);
    if (e.code == 'otp_expired' || e.statusCode == '403' || e.statusCode == '400') {
      return ShiftApiException(ShiftApiError.invalidCode, e.message);
    }
    return ShiftApiException(ShiftApiError.other, e.message);
  }

  /// Maps a Data API or RPC error.
  ///
  /// Server limits (server#98, server#135): of Crew's writes today only a
  /// checklist text answer can reach one. `start_shift`,
  /// `change_shift_vehicle`, `join_shift`, `end_shift` and
  /// `submit_checklist` insert no rows with a row limit (per operator, per day or per parent) (live
  /// trips come from the engine, which is not limited); `54000` is mapped
  /// so a later server change reads as a limit, not as a failure.
  @visibleForTesting
  static ShiftApiException postgrestError(PostgrestException error) {
    final e = _unwrapped(error);
    final hint = e.hint ?? '';
    return switch (e.code) {
      '42501' => ShiftApiException(ShiftApiError.notAllowed, e.message),
      'P0001' => ShiftApiException(ShiftApiError.refused, e.message),
      '23505' => ShiftApiException(ShiftApiError.alreadySaved, e.message),
      '54000' when hint.startsWith('limit:') => ShiftApiException(ShiftApiError.limitReached, hint),
      // submit_checklist: a text answer over 1000 characters.
      '22023' when hint.startsWith('limit:checklist_answer:') => ShiftApiException(ShiftApiError.answerTooLong, e.message),
      // join_shift: the driver's phone shows a newer code now.
      '22023' when e.message == 'not the code of this shift' => ShiftApiException(ShiftApiError.refused, e.message),
      // submit_checklist: the items changed since the checklist was loaded.
      _ when checklistChanged(e.code, e.message) => ShiftApiException(ShiftApiError.checklistChanged, e.message),
      'PGRST301' || 'PGRST303' || '401' => const ShiftApiException(ShiftApiError.signedOut),
      // The server is there but cannot answer now: so that a write waiting
      // to be sent (vehicle-app#189) is tried again, never dropped.
      final String c when transient(c) => ShiftApiException(ShiftApiError.serverBusy, e.message),
      _ => ShiftApiException(ShiftApiError.other, e.message),
    };
  }

  /// For a call with `maybeSingle` the library gives the HTTP status as the
  /// code and the whole answer as the message: the server's own error.
  static PostgrestException _unwrapped(PostgrestException e) {
    if (!_httpStatus.hasMatch(e.code ?? '')) return e;
    try {
      final j = jsonDecode(e.message);
      if (j is! Map<String, dynamic> || j['code'] is! String) return e;
      return PostgrestException(message: '${j['message'] ?? ''}', code: j['code'] as String, details: j['details'], hint: j['hint']?.toString());
    } on FormatException {
      return e;
    }
  }

  static final _httpStatus = RegExp(r'^[45]\d\d$');
  static final _http5xx = RegExp(r'^5\d\d$');

  /// A Data API error code that says "not now", not "no": HTTP 5xx
  /// (gateway), PostgREST's database connection errors, and the Postgres
  /// classes for a lost connection (08), a serialization failure or
  /// deadlock (40001, 40P01), too few resources (53) and a cancelled or
  /// restarting database (57014, 57P01-57P03).
  @visibleForTesting
  static bool transient(String code) =>
      _http5xx.hasMatch(code) ||
      const {'PGRST000', 'PGRST001', 'PGRST002', 'PGRST003', '40001', '40P01', '57014', '57P01', '57P02', '57P03'}.contains(code) ||
      (code.length == 5 && (code.startsWith('08') || code.startsWith('53')));

  /// Runs [f], a call with the session, and turns its errors into
  /// [ShiftApiException] (the bus screen's calls too). A session the server
  /// refuses is renewed once, quietly, and the call sent again: a phone
  /// whose clock is slow takes an expired token for a good one
  /// (vehicle-app#186). The server refuses a token before it does anything,
  /// so nothing runs twice.
  /// [timeout]: longer for a file.
  static Future<T> guard<T>(
    EngineTokens tokens,
    Future<T> Function() f, {
    required String? Function() user,
    Duration timeout = const Duration(seconds: 20),
  }) async {
    // Never as nobody: the server would answer "not allowed" or "no such
    // shift", which reads like an ended shift.
    // Asked again afterwards: when the session ends during a read, the
    // library repeats the read as nobody.
    const signedOut = ShiftApiException(ShiftApiError.signedOut);
    final me = user();
    if (me == null) throw signedOut;
    Future<T> once() async {
      try {
        final answer = await _answered(f, session: true, timeout: timeout);
        return user() == me ? answer : throw signedOut;
      } on ShiftApiException {
        if (user() != me) throw signedOut;
        rethrow;
      }
    }

    try {
      return await once();
    } on ShiftApiException catch (e) {
      if (e.error != ShiftApiError.signedOut || user() != me) rethrow;
      final renewed = await tokens.token(refresh: true);
      if (user() != me) throw signedOut;
      // Not renewed, but not refused either (no signal, the auth server
      // busy): the session is still there, so not "signed out".
      if (renewed == null) throw const ShiftApiException(ShiftApiError.network);
      return once();
    }
  }

  /// Runs [f] and turns its errors into [ShiftApiException]. [session]: a
  /// call with the session, where an error of the auth server means that the
  /// session could not be renewed (else it is about the sign-in itself).
  static Future<T> _answered<T>(Future<T> Function() f, {bool session = false, Duration timeout = const Duration(seconds: 20)}) async {
    try {
      return await f().timeout(timeout);
    } on ShiftApiException {
      rethrow;
    } on AuthRetryableFetchException {
      throw const ShiftApiException(ShiftApiError.network);
    } on AuthException catch (e) {
      if (session) throw ShiftApiException(ShiftApiError.signedOut, e.message);
      throw authError(e);
    } on PostgrestException catch (e) {
      throw postgrestError(e);
    } on SocketException {
      throw const ShiftApiException(ShiftApiError.network);
    } on TimeoutException {
      throw const ShiftApiException(ShiftApiError.network);
    } on ClientException {
      throw const ShiftApiException(ShiftApiError.network);
    } on FormatException catch (e) {
      throw ShiftApiException(ShiftApiError.other, e.message);
    }
  }
}
