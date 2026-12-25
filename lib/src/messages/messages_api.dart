import 'package:supabase_flutter/supabase_flutter.dart';

import '../check/system_check_api.dart' show EngineTokens;
import '../shift/shift_api.dart';
import 'messages_models.dart';
import 'my_shifts.dart';

/// The server calls of the crew messages (vehicle-app#213, #214, #215),
/// with the signed-in person's session. Throws [ShiftApiException]. Writing
/// a note is [ShiftApi.addShiftNote]: it can wait in the outbox.
abstract class MessagesApi {
  String? get userId;

  /// This sign-in gets the operator's crew pushes at [token]
  /// (`register_crew_push`, server#425).
  Future<void> registerPush({required String operatorId, required String token, required String language});

  /// Right before a sign-out: no more pushes for this sign-in.
  Future<void> removePush();

  /// The notices for the signed-in person, newest first.
  Future<List<CrewNotice>> notices(String operatorId);

  Future<void> markRead(String operatorId, List<String> noticeIds);

  /// The person's planned shifts of the next two weeks, earliest first, with
  /// what changed since they last looked (`my_planned_shifts`, server#467).
  Future<List<UpcomingShift>> myShifts(String operatorId);

  /// The person has seen these changes ([PlanChange.id]).
  Future<void> markPlanSeen(String operatorId, List<String> changeIds);

  /// Which pushes the person wants at this operator, on every phone.
  Future<PushKinds> pushKinds(String operatorId);

  /// Null leaves a kind as it is.
  Future<void> setPushKinds(String operatorId, {bool? shiftReminder, bool? planChanges});

  /// The notes of a shift the person is on, newest first.
  Future<List<ShiftNote>> notes(String shiftId);

  /// Whether the office lets the crew write to riders.
  Future<bool> lateMessagesOn(String operatorId);

  /// `send_late_message`: it goes out 20 s later. [id] is made on the phone;
  /// sent again, nothing new is sent.
  Future<LateStatus> sendLate({required String id, required String tripId, required int minutes, required LateReason reason});

  /// `withdraw_late_message`: `not_sent`, `withdrawn` or `already_over`.
  Future<String> withdrawLate(String id);

  /// The newest late message for the riders of [tripId] that is out or about
  /// to go out, else one that could not be sent; or null.
  Future<LateMessage?> lateMessage(String tripId);
}

class SupabaseMessagesApi implements MessagesApi {
  SupabaseMessagesApi(this._client, {EngineTokens? tokens, DateTime Function()? clock})
    : _tokens = tokens ?? EngineTokens.of(_client),
      _clock = clock ?? DateTime.now;

  final SupabaseClient _client;
  final EngineTokens _tokens;
  final DateTime Function() _clock;

  Future<T> _call<T>(Future<T> Function() f) => SupabaseShiftApi.guard(_tokens, f, user: () => userId);

  String get _uid => userId ?? (throw const ShiftApiException(ShiftApiError.signedOut));

  @override
  String? get userId => _client.auth.currentUser?.id;

  @override
  Future<void> registerPush({required String operatorId, required String token, required String language}) => _call(
    () => _client.rpc<dynamic>('register_crew_push', params: {'p_operator_id': operatorId, 'p_token': token, 'p_language': language}),
  );

  @override
  Future<void> removePush() => _call(() => _client.rpc<dynamic>('remove_crew_push'));

  /// Older ones are left out: someone new does not start with a long list.
  static const shownFor = Duration(days: 60);

  @override
  Future<List<CrewNotice>> notices(String operatorId) => _call(() async {
    final uid = _uid;
    // An owner or editor who drives may read everyone's: only their own here.
    final rows = await _client
        .from('crew_notice')
        .select('id,body,created_at,user_id,crew_notice_read(user_id)')
        .eq('operator_id', operatorId)
        .isFilter('withdrawn_at', null)
        .or('user_id.is.null,user_id.eq.$uid')
        .eq('crew_notice_read.user_id', uid)
        .gte('created_at', _clock().subtract(shownFor).toUtc().toIso8601String())
        .order('created_at', ascending: false)
        .limit(50);
    return [for (final r in rows) CrewNotice.fromJson(r)];
  });

  @override
  Future<void> markRead(String operatorId, List<String> noticeIds) => _call(
    () => _client.from('crew_notice_read').upsert(
      [for (final id in noticeIds) {'operator_id': operatorId, 'notice_id': id}],
      onConflict: 'notice_id,user_id',
      ignoreDuplicates: true,
    ),
  );

  @override
  Future<List<UpcomingShift>> myShifts(String operatorId) => _call(() async {
    final rows = await _client.rpc<dynamic>('my_planned_shifts', params: {'p_operator_id': operatorId});
    return [for (final r in rows as List) UpcomingShift.fromJson((r as Map).cast<String, dynamic>())];
  });

  @override
  Future<void> markPlanSeen(String operatorId, List<String> changeIds) => _call(
    () => _client.rpc<dynamic>('mark_plan_seen', params: {'p_operator_id': operatorId, 'p_change_ids': changeIds}),
  );

  @override
  Future<PushKinds> pushKinds(String operatorId) => _call(() async {
    final row = await _client.from('crew_push_setting').select('shift_reminder,plan_changes').eq('operator_id', operatorId).eq('user_id', _uid).maybeSingle();
    return (shiftReminder: row?['shift_reminder'] != false, planChanges: row?['plan_changes'] != false);
  });

  @override
  Future<void> setPushKinds(String operatorId, {bool? shiftReminder, bool? planChanges}) => _call(
    () => _client.rpc<dynamic>(
      'set_crew_push_kinds',
      params: {'p_operator_id': operatorId, 'p_shift_reminder': shiftReminder, 'p_plan_changes': planChanges},
    ),
  );

  @override
  Future<List<ShiftNote>> notes(String shiftId) => _call(() async {
    final rows = await _client.from('shift_note').select('id,body,written_at,user_id').eq('shift_id', shiftId).order('written_at', ascending: false).limit(200);
    return [for (final r in rows) ShiftNote.fromJson(r)];
  });

  @override
  Future<bool> lateMessagesOn(String operatorId) => _call(() async {
    final row = await _client.from('operator').select('crew_rider_messages').eq('id', operatorId).maybeSingle();
    return row?['crew_rider_messages'] != false;
  });

  @override
  Future<LateStatus> sendLate({required String id, required String tripId, required int minutes, required LateReason reason}) => _call(() async {
    final r = await _client.rpc<dynamic>(
      'send_late_message',
      params: {'p_id': id, 'p_trip_instance_id': tripId, 'p_minutes': minutes, 'p_reason': reason.wire},
    );
    return lateStatus((r as Map)['status']);
  });

  @override
  Future<String> withdrawLate(String id) => _call(() async {
    final r = await _client.rpc<dynamic>('withdraw_late_message', params: {'p_id': id});
    return (r as Map)['status'] as String;
  });

  @override
  Future<LateMessage?> lateMessage(String tripId) => _call(() async {
    final rows = await _client
        .from('late_message')
        .select('id,trip_instance_id,minutes,goes_out_at,sent_at,ended_how')
        .eq('trip_instance_id', tripId)
        .or('ended_at.is.null,ended_how.eq.not_sent')
        .order('created_at', ascending: false)
        .limit(5);
    return LateMessage.shown(rows);
  });
}
