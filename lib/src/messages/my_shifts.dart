import 'dart:async';

import 'package:flutter/foundation.dart';

import '../shift/shift_api.dart';
import 'messages_api.dart';

/// What happened to a planned shift since the person last looked
/// (`my_planned_shifts`, server#467). [cancelled]: also given to somebody
/// else; to whom, the server does not say.
enum PlanChangeKind { added, changed, cancelled }

/// A change of a planned shift, with the shift as it was before.
@immutable
class PlanChange {
  const PlanChange({required this.id, required this.kind, this.startsAt, this.endsAt, this.vehicleName});

  final String id;
  final PlanChangeKind kind;
  final DateTime? startsAt;
  final DateTime? endsAt;
  final String? vehicleName;
}

/// A planned shift of the signed-in person in the next two weeks; a
/// cancelled one as it was.
@immutable
class UpcomingShift {
  const UpcomingShift({required this.id, required this.startsAt, required this.endsAt, this.vehicleName, this.note, this.change});

  factory UpcomingShift.fromJson(Map<String, dynamic> j) {
    DateTime? time(Object? v) => v == null ? null : DateTime.parse(v as String).toLocal();
    final c = j['change'] as Map<String, dynamic>?;
    final kind = switch (c?['kind']) {
      'new' => PlanChangeKind.added,
      'changed' => PlanChangeKind.changed,
      'cancelled' => PlanChangeKind.cancelled,
      _ => null,
    };
    return UpcomingShift(
      id: j['id'] as String,
      startsAt: time(j['starts_at'])!,
      endsAt: time(j['ends_at'])!,
      vehicleName: j['vehicle_name'] as String?,
      note: j['note'] as String?,
      change: c == null || kind == null
          ? null
          : PlanChange(
              id: c['id'] as String,
              kind: kind,
              startsAt: time(c['starts_at']),
              endsAt: time(c['ends_at']),
              vehicleName: c['vehicle_name'] as String?,
            ),
    );
  }

  final String id;
  final DateTime startsAt;
  final DateTime endsAt;
  final String? vehicleName;
  final String? note;
  final PlanChange? change;

  bool get cancelled => change?.kind == PlanChangeKind.cancelled;

  UpcomingShift withChange(PlanChange? c) => UpcomingShift(id: id, startsAt: startsAt, endsAt: endsAt, vehicleName: vehicleName, note: note, change: c);
}

/// Which pushes the person wants; notices from the office always come.
typedef PushKinds = ({bool shiftReminder, bool planChanges});

/// The signed-in person's planned shifts of the next two weeks, what changed
/// in them, and which pushes they want (vehicle-app#219). Part of
/// [CrewMessages], which says who is signed in: kept in memory only and
/// dropped at sign-out.
class MyShifts extends ChangeNotifier {
  MyShifts({required this.api, required this.operatorId});

  final MessagesApi api;
  final String operatorId;

  /// Earliest first.
  List<UpcomingShift> shifts = const [];

  /// Whether they were read from the server since the sign-in.
  bool loaded = false;

  /// The last try to read them failed; [offline]: for want of signal.
  bool notLoaded = false;
  bool offline = false;

  /// Changes the person has not seen.
  int get changes => shifts.where((s) => s.change != null).length;

  /// The plan is another one than at the last read: the start page shows
  /// today's too (vehicle-app#224).
  void Function()? onOtherPlan;

  /// Null until read.
  PushKinds? kinds;

  int _turn = 0;
  bool _signedIn = false;
  bool _disposed = false;

  /// Counts reads: an answer from before a newer one is dropped.
  int _reads = 0;

  /// Changes the person has seen: an answer from before that may still have
  /// them.
  final Set<String> _seen = {};

  void signedIn() => _signedIn = true;

  void drop() {
    _turn++;
    _signedIn = false;
    shifts = const [];
    loaded = false;
    notLoaded = false;
    offline = false;
    kinds = null;
    _confirmed = null;
    _seen.clear();
    _saving = 0;
  }

  /// [startPageToo]: the start page is read anyway, so [onOtherPlan] is not
  /// called.
  Future<void> refresh({bool startPageToo = false}) async {
    if (!_signedIn) return;
    final turn = _turn;
    final read = ++_reads;
    try {
      final v = await api.myShifts(operatorId);
      if (_turn != turn || _reads != read || _disposed) return;
      // The first read after the sign-in comes with the start page's own.
      final other = !startPageToo && (loaded || notLoaded) && !setEquals(_plan(shifts), _plan(v));
      shifts = _unseen(v);
      loaded = true;
      notLoaded = false;
      if (other) onOtherPlan?.call();
    } on ShiftApiException catch (e) {
      if (_turn != turn || _reads != read || _disposed) return;
      notLoaded = true;
      offline = e.error == ShiftApiError.network;
    }
    notifyListeners();
  }

  /// What is planned, without what was cancelled and the marks.
  static Set<Object> _plan(List<UpcomingShift> all) => {
    for (final s in all)
      if (!s.cancelled) (s.id, s.startsAt, s.endsAt, s.vehicleName, s.note),
  };

  /// The changes [ids] were on the screen. Without signal they stay marked,
  /// until the next look.
  Future<void> seen(List<String> ids) async {
    if (ids.isEmpty || !_signedIn) return;
    final turn = _turn;
    try {
      await api.markPlanSeen(operatorId, ids);
    } on ShiftApiException {
      return;
    }
    if (_turn != turn || _disposed) return;
    _seen.addAll(ids);
    shifts = _unseen(shifts);
    notifyListeners();
  }

  List<UpcomingShift> _unseen(List<UpcomingShift> all) => [
    for (final s in all)
      if (!_seen.contains(s.change?.id)) s else if (!s.cancelled) s.withChange(null),
  ];

  /// Choices on their way to the server, one after the other.
  int _saving = 0;
  int _saves = 0;
  Future<void> _lastSave = Future.value();

  /// What the server has, as far as known: a choice that did not work goes
  /// back to it.
  PushKinds? _confirmed;

  /// Reads which pushes the person wants; not over a choice being saved.
  Future<void> readKinds() async {
    if (!_signedIn || _saving > 0) return;
    final turn = _turn;
    final saves = _saves;
    try {
      final v = await api.pushKinds(operatorId);
      if (_turn != turn || _saves != saves || _disposed) return;
      kinds = _confirmed = v;
      notifyListeners();
    } on ShiftApiException {
      // The switches stay hidden, or as they were.
    }
  }

  /// Switches one kind. Shown at once, and taken back when it did not work:
  /// then it throws.
  Future<void> setKind({bool? shiftReminder, bool? planChanges}) async {
    PushKinds merged(PushKinds k) => (shiftReminder: shiftReminder ?? k.shiftReminder, planChanges: planChanges ?? k.planChanges);
    final now = kinds;
    if (now == null) return;
    final turn = _turn;
    _saving++;
    _saves++;
    kinds = merged(now);
    notifyListeners();
    final before = _lastSave;
    final done = Completer<void>();
    _lastSave = done.future;
    await before;
    try {
      if (_turn != turn || _disposed) return;
      await api.setPushKinds(operatorId, shiftReminder: shiftReminder, planChanges: planChanges);
      if (_turn == turn) _confirmed = merged(_confirmed ?? now);
    } finally {
      done.complete();
      if (_turn == turn && !_disposed && --_saving == 0) {
        kinds = _confirmed ?? kinds;
        notifyListeners();
      }
    }
  }

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _turn++;
    super.dispose();
  }
}
