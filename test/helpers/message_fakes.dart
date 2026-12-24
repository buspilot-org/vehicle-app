import 'dart:async';

import 'package:buspilot_vehicle/src/messages/crew_messages.dart';
import 'package:buspilot_vehicle/src/messages/messages_api.dart';
import 'package:buspilot_vehicle/src/messages/messages_models.dart';
import 'package:buspilot_vehicle/src/messages/my_shifts.dart';
import 'package:buspilot_vehicle/src/messages/push_service.dart';
import 'package:buspilot_vehicle/src/shift/shift_api.dart';

import 'shift_fakes.dart';

/// A scripted server for the crew messages; [shiftApi] says who is signed in.
class FakeMessagesApi implements MessagesApi {
  FakeMessagesApi(this.shiftApi);

  final FakeShiftApi shiftApi;
  bool offline = false;
  final List<String> calls = [];

  List<CrewNotice> noticeList = [];
  List<ShiftNote> noteList = [];

  /// Notices the office took back after the last read.
  Set<String> withdrawn = {};

  /// [markRead] is refused for good.
  bool refuseReads = false;
  bool lateOn = true;
  LateMessage? lateNow;

  /// send_late_message: the IDs it got, and what it answers.
  final List<String> lateIds = [];
  LateStatus lateAnswer = LateStatus.sent;
  String withdrawAnswer = 'not_sent';

  /// The next send arrives, its answer does not.
  bool loseReply = false;

  /// Holds the answer of [sendLate] until completed.
  Completer<void>? lateGate;

  /// Holds [notices] until completed.
  Completer<void>? noticesGate;

  List<UpcomingShift> shiftList = [];
  PushKinds kinds = (shiftReminder: true, planChanges: true);

  /// Holds [myShifts] until completed.
  Completer<void>? shiftsGate;

  /// Push targets by person.
  final Map<String, String> targets = {};

  void _need() {
    if (offline || shiftApi.offline) throw const ShiftApiException(ShiftApiError.network);
    if (userId == null) throw const ShiftApiException(ShiftApiError.signedOut);
  }

  @override
  String? get userId => shiftApi.user;

  @override
  Future<void> registerPush({required String operatorId, required String token, required String language}) async {
    _need();
    calls.add('register $userId $token $language');
    targets[userId!] = token;
  }

  @override
  Future<void> removePush() async {
    calls.add('remove $userId');
    _need();
    targets.remove(userId);
  }

  @override
  Future<List<CrewNotice>> notices(String operatorId) async {
    _need();
    final answer = noticeList;
    await noticesGate?.future;
    return answer;
  }

  @override
  Future<void> markRead(String operatorId, List<String> noticeIds) async {
    _need();
    calls.add('read ${noticeIds.join(',')}');
    if (refuseReads) throw const ShiftApiException(ShiftApiError.notAllowed);
    if (noticeIds.any(withdrawn.contains)) {
      noticeList = [for (final n in noticeList) if (!withdrawn.contains(n.id)) n];
      throw const ShiftApiException(ShiftApiError.notAllowed);
    }
    noticeList = [for (final n in noticeList) noticeIds.contains(n.id) ? n.asRead() : n];
  }

  @override
  Future<List<UpcomingShift>> myShifts(String operatorId) async {
    _need();
    final answer = shiftList;
    await shiftsGate?.future;
    return answer;
  }

  @override
  Future<void> markPlanSeen(String operatorId, List<String> changeIds) async {
    _need();
    calls.add('seen ${changeIds.join(',')}');
    shiftList = [
      for (final s in shiftList)
        if (!changeIds.contains(s.change?.id)) s else if (!s.cancelled) s.withChange(null),
    ];
  }

  @override
  Future<PushKinds> pushKinds(String operatorId) async {
    _need();
    return kinds;
  }

  @override
  Future<void> setPushKinds(String operatorId, {bool? shiftReminder, bool? planChanges}) async {
    _need();
    calls.add('kinds $shiftReminder $planChanges');
    kinds = (shiftReminder: shiftReminder ?? kinds.shiftReminder, planChanges: planChanges ?? kinds.planChanges);
  }

  @override
  Future<List<ShiftNote>> notes(String shiftId) async {
    _need();
    return noteList;
  }

  @override
  Future<bool> lateMessagesOn(String operatorId) async {
    _need();
    return lateOn;
  }

  @override
  Future<LateStatus> sendLate({required String id, required String tripId, required int minutes, required LateReason reason}) async {
    _need();
    await lateGate?.future;
    lateIds.add(id);
    calls.add('late $minutes ${reason.wire}');
    if (loseReply) {
      loseReply = false;
      throw const ShiftApiException(ShiftApiError.network);
    }
    return lateAnswer;
  }

  @override
  Future<String> withdrawLate(String id) async {
    _need();
    calls.add('withdraw $id');
    lateNow = null;
    return withdrawAnswer;
  }

  @override
  Future<LateMessage?> lateMessage(String tripId) async {
    _need();
    return lateNow;
  }
}

class FakePush implements PushService {
  String? target = 't1';
  bool mayUnregister = true;
  int unregistered = 0;
  int asked = 0;
  final List<String> channels = [];
  final arrivedNow = StreamController<PushNews>.broadcast();
  final openedNow = StreamController<PushNews>.broadcast();
  final refreshed = StreamController<String>.broadcast();

  @override
  bool get available => true;
  @override
  Future<String?> token() async {
    asked++;
    // As firebase_messaging: every registration is told on the stream too.
    if (target case final t?) Timer.run(() => refreshed.add(t));
    return target;
  }

  @override
  Stream<String> get tokenRefresh => refreshed.stream;
  @override
  Future<bool> unregister() async {
    unregistered++;
    return mayUnregister;
  }

  @override
  Future<void> nameChannel(String name) async => channels.add(name);
  @override
  Stream<PushNews> get arrived => arrivedNow.stream;
  @override
  Stream<PushNews> get opened => openedNow.stream;
}

CrewMessages fakeMessages(FakeMessagesApi api, FakePush push, {DateTime Function()? clock}) =>
    CrewMessages(api: api, operatorId: operatorId, push: CrewPush(Future.value(push)), clock: clock);

CrewNotice testNotice(String id, {String body = 'Road works on route A', bool forMe = false, bool read = false}) =>
    CrewNotice(id: id, body: body, at: DateTime(2026, 11, 30, 7), forMe: forMe, read: read);

/// 1 December, 7:00 to 12:00 on Bus 1; [change] with the hours from before
/// (6:00) on Bus 2, its ID 'c-' and the shift's.
UpcomingShift testUpcoming(String id, {int day = 1, PlanChangeKind? change, String? vehicleName = 'Bus 1'}) => UpcomingShift(
  id: id,
  startsAt: DateTime(2026, 12, day, 7),
  endsAt: DateTime(2026, 12, day, 12),
  vehicleName: vehicleName,
  change: change == null
      ? null
      : PlanChange(id: 'c-$id', kind: change, startsAt: DateTime(2026, 12, day, 6), endsAt: DateTime(2026, 12, day, 12), vehicleName: 'Bus 2'),
);
