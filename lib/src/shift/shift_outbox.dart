import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'shift_api.dart';
import 'shift_models.dart';

/// What waits in the [ShiftOutbox].
enum OutboxKind {
  /// A shift started without signal (`start_shift`, vehicle-app#220). What
  /// else belongs to that shift goes out after it.
  start,

  /// A checklist run at the start or the end of the shift
  /// (`submit_checklist`).
  checklist,

  /// The end of the shift, or an assistant leaving it (`end_shift`).
  end,

  /// A note to the office (`add_shift_note`, vehicle-app#215).
  note,
}

/// One write made without signal (vehicle-app#189), sent later with the
/// time it was made on the phone.
class OutboxItem {
  const OutboxItem({
    required this.kind,
    required this.userId,
    required this.shiftId,
    required this.clientId,
    required this.at,
    this.checklistId,
    this.vehicleId,
    this.answers,
    this.deviceId,
    this.leave = false,
    this.text,
    this.vehicleName,
    this.plannedShiftId,
    this.operatorId,
    this.refused = false,
  });

  final OutboxKind kind;

  /// Whose write it is: sent only with this person's session.
  final String userId;

  /// Null only for a failed check after which no shift started.
  final String? shiftId;

  /// The ID made on the phone: the checklist run's `p_client_id` (sent again
  /// with the same ID, the server records nothing new), and the item's key
  /// here. For a start, the shift's ID.
  final String clientId;

  /// When the shift started, the driver answered the checklist or tapped End.
  final DateTime at;

  final String? checklistId;
  final String? vehicleId;
  final Map<String, Object?>? answers;
  final String? deviceId;

  /// The end of an assistant: they left the shift, which goes on.
  final bool leave;

  /// The note.
  final String? text;

  /// Of a start: the bus's name and the plan it follows.
  final String? vehicleName;
  final String? plannedShiftId;

  /// Of a start: the operator it was made at.
  final String? operatorId;

  /// A start the server refused at the last try (the driver's access to the
  /// bus was removed, say): kept, never dropped for that; the office sorts
  /// it out.
  final bool refused;

  OutboxItem _with({String? shiftId, bool? refused}) => OutboxItem(
    kind: kind,
    userId: userId,
    shiftId: shiftId ?? this.shiftId,
    clientId: clientId,
    at: at,
    checklistId: checklistId,
    vehicleId: vehicleId,
    answers: answers,
    deviceId: deviceId,
    leave: leave,
    text: text,
    vehicleName: vehicleName,
    plannedShiftId: plannedShiftId,
    operatorId: operatorId,
    refused: refused ?? this.refused,
  );

  /// Whether this checklist run has the photo [id] among its answers.
  bool hasPhoto(String id) => photoIds.contains(id);

  /// The IDs of the photos in its answers; no other answer is a list.
  Iterable<String> get photoIds => (answers?.values ?? const []).whereType<List<Object?>>().expand((v) => v).whereType<String>();

  Map<String, Object?> toJson() => {
    'kind': kind.name,
    'user': userId,
    'shift': ?shiftId,
    'client': clientId,
    'at': at.toUtc().toIso8601String(),
    if (checklistId != null) 'checklist': checklistId,
    if (vehicleId != null) 'vehicle': vehicleId,
    if (answers != null) 'answers': answers,
    if (deviceId != null) 'device': deviceId,
    if (leave) 'leave': true,
    'text': ?text,
    'name': ?vehicleName,
    'plan': ?plannedShiftId,
    'operator': ?operatorId,
    if (refused) 'refused': true,
  };

  /// Null for an entry that cannot be read (broken, or from a newer app).
  static OutboxItem? fromJson(Object? j) {
    if (j is! Map) return null;
    final kind = OutboxKind.values.where((k) => k.name == j['kind']).firstOrNull;
    final at = DateTime.tryParse(j['at'] as String? ?? '');
    final user = j['user'];
    final shift = j['shift'];
    final client = j['client'];
    if (kind == null || at == null || user is! String || shift is! String? || client is! String) return null;
    if (shift == null && kind != OutboxKind.checklist) return null;
    final answers = j['answers'];
    final item = OutboxItem(
      kind: kind,
      userId: user,
      shiftId: shift,
      clientId: client,
      at: at.toLocal(),
      checklistId: j['checklist'] as String?,
      vehicleId: j['vehicle'] as String?,
      answers: answers is Map ? Map<String, Object?>.from(answers) : null,
      deviceId: j['device'] as String?,
      leave: j['leave'] == true,
      text: j['text'] as String?,
      vehicleName: j['name'] as String?,
      plannedShiftId: j['plan'] as String?,
      operatorId: j['operator'] as String?,
      refused: j['refused'] == true,
    );
    if (kind == OutboxKind.start && item.vehicleId == null) return null;
    if (kind == OutboxKind.note && item.text == null) return null;
    if (kind == OutboxKind.checklist && (item.checklistId == null || item.vehicleId == null || item.answers == null)) return null;
    return item;
  }
}

/// The writes of a shift start (vehicle-app#220) and end (vehicle-app#189)
/// and the notes to the office (vehicle-app#215) made without signal, in order, in app-private storage
/// (key `shift.outbox`). Kept over app restarts and sign-outs: each one is sent with its own person's session.
class ShiftOutbox {
  ShiftOutbox([SharedPreferencesAsync? prefs, DateTime Function()? clock]) : _prefs = prefs ?? SharedPreferencesAsync(), _clock = clock ?? DateTime.now;

  final SharedPreferencesAsync _prefs;
  final DateTime Function() _clock;
  static const key = 'shift.outbox';

  /// Items older than this (by their own time: the check or the end) are
  /// dropped right before a send (vehicle-app#192): the server keeps a run's
  /// real time for up to 7 days (server#350), and items must not wait on the
  /// phone forever, for example after a sign-out until the person signs in
  /// again. Items dated this far in the future are dropped too (the clock
  /// was wrong when they were made).
  static const maxAge = Duration(days: 7);

  /// The people whose checklist run was refused for good and dropped: a
  /// note on their check-in until they close it.
  static const undeliveredKey = 'shift.outboxUndelivered';

  /// The same for a note to the office; its text is not kept.
  static const undeliveredNoteKey = 'shift.outboxUndeliveredNote';

  /// Every change of the stored lists runs after the one before. The app
  /// has one outbox (its controller's).
  Future<void> _tail = Future<void>.value();

  Future<T> _locked<T>(Future<T> Function() f) {
    final r = _tail.then((_) => f());
    _tail = r.then<void>((_) {}, onError: (Object _) {});
    return r;
  }

  /// Everything waiting, oldest first.
  Future<List<OutboxItem>> items() async {
    final json = await _prefs.getString(key);
    if (json == null) return const [];
    try {
      final list = jsonDecode(json);
      if (list is! List) return const [];
      return [for (final j in list) ?OutboxItem.fromJson(j)];
    } on FormatException {
      return const [];
    }
  }

  Future<void> _write(List<OutboxItem> items) async {
    if (items.isEmpty) {
      await _prefs.remove(key);
    } else {
      await _prefs.setString(key, jsonEncode([for (final i in items) i.toJson()]));
    }
  }

  /// Puts [item] at the end.
  Future<void> add(OutboxItem item) => _locked(() async => _write([...await items(), item]));

  /// How long before a start its checks count (as on the server).
  static const checksCountFor = Duration(hours: 1);

  /// Puts [start] at the end, and after it its [checks]: in one write, so
  /// that a kill leaves all or nothing. A failed check that waits without a
  /// shift, answered on that bus in the hour before, becomes this shift's:
  /// the server then keeps its time, and a passed one after it clears it.
  Future<void> addStart(OutboxItem start, List<OutboxItem> checks) => _locked(() async {
    final all = await items();
    bool mine(OutboxItem i) {
      final before = start.at.difference(i.at);
      return i.kind == OutboxKind.checklist &&
          i.shiftId == null &&
          i.userId == start.userId &&
          i.vehicleId == start.vehicleId &&
          i.clientId != _sending &&
          !before.isNegative &&
          before < checksCountFor;
    }

    await _write([
      ...all.where((i) => !mine(i)),
      start,
      for (final i in [...all.where(mine), ...checks]) i._with(shiftId: start.shiftId),
    ]);
  });

  /// The start of [shiftId] that waits here, whoever's; null when none does.
  Future<OutboxItem?> waitingStart(String shiftId) async =>
      (await items()).where((i) => i.kind == OutboxKind.start && i.shiftId == shiftId).firstOrNull;

  /// Whether a start or an end of [userId] waits here (null: anyone's). Until
  /// it is sent, the server's shift is not the one that was driven, and it
  /// would leave out phone health from it for good (server#35).
  ///
  /// A shift whose start the server refused can wait here for days: it holds
  /// up nothing, unless it is the one that runs now ([currentShiftId]).
  Future<bool> startOrEndWaits(String? userId, {String? currentShiftId}) async {
    final all = await items();
    final refused = {
      for (final i in all)
        if (i.kind == OutboxKind.start && i.refused && i.shiftId != currentShiftId) i.shiftId,
    };
    return all.any((i) =>
        (i.kind == OutboxKind.start || i.kind == OutboxKind.end) && (userId == null || i.userId == userId) && !refused.contains(i.shiftId));
  }

  Future<void> _setRefused(String clientId) => _locked(() async {
    final all = await items();
    if (!all.any((i) => i.clientId == clientId && !i.refused)) return;
    await _write([for (final i in all) i.clientId == clientId ? i._with(refused: true) : i]);
  });

  Future<void> _remove(String clientId) => _locked(() async => _write([...(await items()).where((i) => i.clientId != clientId)]));

  /// Whether a checklist run of [userId] was refused for good.
  Future<bool> undelivered(String userId) async => (await _prefs.getStringList(undeliveredKey) ?? const []).contains(userId);

  /// Whether a note of [userId] was refused for good or got too old.
  Future<bool> undeliveredNote(String userId) async => (await _prefs.getStringList(undeliveredNoteKey) ?? const []).contains(userId);

  /// The same for a shift start that got too old.
  static const undeliveredStartKey = 'shift.outboxUndeliveredStart';

  /// Whether a shift start of [userId] waited too long and was dropped.
  Future<bool> undeliveredStart(String userId) async => (await _prefs.getStringList(undeliveredStartKey) ?? const []).contains(userId);

  /// The list of people a dropped [kind] is told to; null for an end (the
  /// shift has ended by then anyway).
  static String? _undeliveredList(OutboxKind kind) => switch (kind) {
    OutboxKind.start => undeliveredStartKey,
    OutboxKind.checklist => undeliveredKey,
    OutboxKind.note => undeliveredNoteKey,
    OutboxKind.end => null,
  };

  /// Tells [userId] that a note did not arrive.
  Future<void> tellNoteUndelivered(String userId) => _locked(() async {
    final ids = await _prefs.getStringList(undeliveredNoteKey) ?? const [];
    if (!ids.contains(userId)) await _prefs.setStringList(undeliveredNoteKey, [...ids, userId]);
  });

  /// Not locked: inside [_locked] only.
  Future<void> _addUndelivered(Iterable<OutboxItem> items) async {
    for (final i in items) {
      final list = _undeliveredList(i.kind);
      if (list == null) continue;
      final ids = await _prefs.getStringList(list) ?? const [];
      if (!ids.contains(i.userId)) await _prefs.setStringList(list, [...ids, i.userId]);
    }
  }

  /// Whether [i] is more than [maxAge] from [now], past or future. This
  /// trusts the phone's clock.
  static bool _tooOld(OutboxItem i, DateTime now) => now.difference(i.at).abs() > maxAge;

  /// Whether anyone's note to the office waits that is not too old to be
  /// sent.
  Future<bool> anyNoteWaits() async {
    final now = _clock();
    return (await items()).any((i) => i.kind == OutboxKind.note && !_tooOld(i, now));
  }

  /// Whether anyone's shift end waits that is not too old to be sent.
  Future<bool> anyEndWaits() async {
    final now = _clock();
    return (await items()).any((i) => i.kind == OutboxKind.end && !_tooOld(i, now));
  }

  /// Drops the items of everyone that are more than [maxAge] from now, past
  /// or future, except the one being sent ([_sending]). Only in [_flush],
  /// once the server has answered in it: this trusts the phone's clock, and
  /// a clock set far ahead must not empty the outbox while there is no
  /// signal.
  ///
  /// A dropped checklist run or note to the office leaves the not-delivered
  /// note for its person.
  /// A dropped end does not: after 7 days the engine (automatic end) or the
  /// office has ended that shift, so nothing restores it on this phone.
  Future<void> _dropOld() => dropOld();

  /// The same after another answer of the server, whoever is signed in: a
  /// note may name children, and must not stay because its writer never
  /// signs in here again.
  Future<void> dropOld() => _locked(() async {
    final all = await items();
    final now = _clock();
    final old = all.where((i) => i.clientId != _sending && _tooOld(i, now)).toList();
    if (old.isEmpty) return;
    for (final i in old) {
      debugPrint('Shift outbox: the ${i.kind.name} ${i.clientId} of shift ${i.shiftId} waited over ${maxAge.inDays} days, dropped');
    }
    await _write([...all.where((i) => !old.contains(i))]);
    await _addUndelivered(old);
  });

  /// The person closed the note of [list].
  Future<void> dismissUndelivered(String userId, {String list = undeliveredKey}) => _locked(() async {
    final ids = [...(await _prefs.getStringList(list) ?? const <String>[])]..remove(userId);
    if (ids.isEmpty) {
      await _prefs.remove(list);
    } else {
      await _prefs.setStringList(list, ids);
    }
  });

  /// Whether the end (or leave) of [shiftId] by [userId] waits here: that
  /// shift is ended on this phone.
  Future<bool> endWaits(String userId, String shiftId) async =>
      (await itemsOf(userId)).any((i) => i.kind == OutboxKind.end && i.shiftId == shiftId);

  /// What waits for [userId], oldest first.
  Future<List<OutboxItem>> itemsOf(String userId) async => [...(await items()).where((i) => i.userId == userId)];

  Future<bool>? _flushing;
  String? _flushingFor;

  /// The client ID of the item a [_flush] is sending now: never dropped as
  /// old meanwhile (the server may have taken it).
  String? _sending;

  /// Sends [userId]'s items in order with [api] (signed in as them), also
  /// ones added meanwhile. Stops at the first one that cannot be sent now
  /// (no connection, server busy, signed out) and keeps it and the ones
  /// after it; a note the server is too busy for does not hold up a shift
  /// end after it. One the server refuses for good is dropped, with a note in
  /// the log (and for a checklist run, on the person's check-in); but a
  /// refused start stays, marked [OutboxItem.refused], with what belongs to
  /// its shift, and does not hold up the other items. True when
  /// nothing of theirs waits any more. A send for the same person already
  /// under way answers for this one.
  Future<bool> flush(ShiftApi api, String userId) async {
    while (_flushing != null) {
      if (_flushingFor == userId) return _flushing!;
      await _flushing;
    }
    _flushingFor = userId;
    final f = _flush(api, userId);
    _flushing = f;
    try {
      return await f;
    } finally {
      _flushing = null;
      _flushingFor = null;
    }
  }

  Future<bool> _flush(ShiftApi api, String userId) async {
    // Old items go only once the server has answered here (vehicle-app#192).
    var reached = false;
    // Notes the server cannot take now: tried again at the next send.
    final later = <String>{};
    // Shifts whose start the server refused in this send.
    final refused = <String>{};
    while (true) {
      if (api.userId != userId) return false;
      if (reached) await _dropOld();
      final all = await itemsOf(userId);
      if (all.isEmpty) return true;
      final mine = [...all.where((i) => !later.contains(i.clientId) && !refused.contains(i.shiftId))];
      if (mine.isEmpty) return false;
      final now = _clock();
      // The first one young enough to send; older ones before it are
      // dropped after this send anyway, so the order still holds.
      final item = mine.where((i) => !_tooOld(i, now)).firstOrNull;
      if (item == null) {
        // Only old ones: is the server there? A read says so without
        // writing anything.
        try {
          await api.shift(mine.first.shiftId ?? mine.first.clientId);
        } on ShiftApiException catch (e) {
          if (e.mayWait) return false;
        }
        reached = true;
        continue;
      }
      _sending = item.clientId;
      try {
        await _send(api, item);
      } on ShiftApiException catch (e) {
        if (item.kind == OutboxKind.note && e.error == ShiftApiError.serverBusy) {
          later.add(item.clientId);
          continue;
        }
        if (e.mayWait) return false;
        if (item.kind == OutboxKind.start) {
          debugPrint('Shift outbox: the server refused the start of shift ${item.shiftId}, kept: $e');
          reached = true;
          refused.add(item.shiftId!);
          await _setRefused(item.clientId);
          continue;
        }
        debugPrint('Shift outbox: the server refused the ${item.kind.name} ${item.clientId} of shift ${item.shiftId} for good, dropped: $e');
        await _locked(() => _addUndelivered([item]));
      } finally {
        _sending = null;
      }
      reached = true;
      await _remove(item.clientId);
    }
  }

  static Future<void> _send(ShiftApi api, OutboxItem item) async {
    switch (item.kind) {
      case OutboxKind.start:
        final r = await api.startShift(
          vehicleId: item.vehicleId!,
          deviceId: item.deviceId,
          plannedShiftId: item.plannedShiftId,
          clientId: item.shiftId,
          startedAt: item.at,
        );
        // With the time of the start the server has no other answer; one
        // that is not a shift must not lose the start.
        if (r is! ShiftStarted) throw ShiftApiException(ShiftApiError.refused, 'start_shift answered $r');
      case OutboxKind.checklist:
        try {
          await _sendChecklist(api, item);
        } on ShiftApiException catch (e) {
          // It arrived before the start, only its reply was lost.
          if (e.error != ShiftApiError.alreadySaved) rethrow;
        }
      case OutboxKind.end:
        // `ended`, `left` or `already_ended` (ended in Office meanwhile):
        // all done.
        await api.endShift(item.shiftId!, endedAt: item.at);
      case OutboxKind.note:
        await _sendNote(api, item);
    }
  }
}

/// `add_shift_note` for the note [item], with its ID and time.
Future<void> _sendNote(ShiftApi api, OutboxItem item) =>
    api.addShiftNote(id: item.clientId, shiftId: item.shiftId!, body: item.text!, writtenAt: item.at);

/// `submit_checklist` for the checklist run [item], with its run ID and time.
Future<ChecklistResult> _sendChecklist(ShiftApi api, OutboxItem item) => api.submitChecklist(
  checklistId: item.checklistId!,
  vehicleId: item.vehicleId!,
  answers: item.answers!,
  shiftId: item.shiftId,
  deviceId: item.deviceId,
  clientId: item.clientId,
  checkedAt: item.at,
);

/// Sends the [ShiftOutbox] for the signed-in person: at once when asked,
/// and while something waits, again after a growing pause ([firstRetry] up
/// to [maxRetry]).
class OutboxSender {
  OutboxSender({required this.outbox, required this.api, required this.onChanged, this.onRetry});

  final ShiftOutbox outbox;
  final ShiftApi api;

  /// Called when [waiting] changed or a send finished.
  final void Function() onChanged;

  /// What the retry timer runs; [flush] by default.
  final Future<void> Function()? onRetry;

  static const firstRetry = Duration(seconds: 30);
  static const maxRetry = Duration(minutes: 5);

  /// Something of the signed-in person waits to be sent (as of the last
  /// look).
  bool waiting = false;

  /// Their shift end (or leave) waits to be sent (for the note).
  bool endWaiting = false;

  /// The end that waits is an assistant leaving (for the note).
  bool waitingLeave = false;

  /// A checklist run of theirs was refused for good (a note until closed).
  bool undelivered = false;

  /// A note to the office of theirs waits to be sent.
  bool noteWaiting = false;

  /// Only notes to the office wait, or what belongs to a shift whose start
  /// the server refused: nothing that keeps a session or holds up a start.
  bool onlyNotes = false;

  /// The shifts whose start waits to be sent.
  Set<String> startsWaiting = const {};

  /// The server refused a shift start of theirs; it is kept for the office.
  bool startRefused = false;

  /// A shift start of theirs waited too long and was dropped (a note until
  /// closed).
  bool startUndelivered = false;

  /// A note of theirs was refused for good or got too old.
  bool noteUndelivered = false;

  Timer? _retry;
  Duration _pause = firstRetry;
  bool _disposed = false;

  /// Whether a retry is planned.
  bool get retrying => _retry != null;

  /// Looks again at what waits for the signed-in person.
  Future<void> refresh() async {
    final uid = api.userId;
    if (uid == null) {
      _set(const [], false, false, false);
      return;
    }
    final items = await outbox.itemsOf(uid);
    final undelivered = await outbox.undelivered(uid);
    final note = await outbox.undeliveredNote(uid);
    final start = await outbox.undeliveredStart(uid);
    // Signed out or someone else meanwhile: the next look answers.
    if (api.userId == uid) _set(items, undelivered, note, start);
  }

  void _set(List<OutboxItem> items, bool undelivered, bool noteUndelivered, bool startUndelivered) {
    final starts = {for (final i in items) if (i.kind == OutboxKind.start) i.shiftId!};
    final refused = {for (final i in items) if (i.refused) i.shiftId!};
    final ends = items.where((i) => i.kind == OutboxKind.end && !refused.contains(i.shiftId));
    final w = items.isNotEmpty;
    final end = ends.isNotEmpty;
    final leave = end && ends.every((i) => i.leave);
    final note = items.any((i) => i.kind == OutboxKind.note);
    final only = w && items.every((i) => i.kind == OutboxKind.note || refused.contains(i.shiftId));
    if (w == waiting &&
        end == endWaiting &&
        leave == waitingLeave &&
        undelivered == this.undelivered &&
        note == noteWaiting &&
        only == onlyNotes &&
        setEquals(starts, startsWaiting) &&
        refused.isNotEmpty == startRefused &&
        startUndelivered == this.startUndelivered &&
        noteUndelivered == this.noteUndelivered) {
      return;
    }
    noteWaiting = note;
    onlyNotes = only;
    startsWaiting = starts;
    startRefused = refused.isNotEmpty;
    this.startUndelivered = startUndelivered;
    this.noteUndelivered = noteUndelivered;
    waiting = w;
    endWaiting = end;
    waitingLeave = leave;
    this.undelivered = undelivered;
    if (!_disposed) onChanged();
  }

  /// Closes the note about a checklist run that was refused for good.
  Future<void> dismissUndelivered() async {
    final uid = api.userId;
    if (uid == null) return;
    await outbox.dismissUndelivered(uid);
    await refresh();
  }

  /// Closes the one about a note to the office.
  Future<void> dismissUndeliveredNote() async {
    final uid = api.userId;
    if (uid == null) return;
    await outbox.dismissUndelivered(uid, list: ShiftOutbox.undeliveredNoteKey);
    await refresh();
  }

  /// Closes the one about a shift start that got too old.
  Future<void> dismissUndeliveredStart() async {
    final uid = api.userId;
    if (uid == null) return;
    await outbox.dismissUndelivered(uid, list: ShiftOutbox.undeliveredStartKey);
    await refresh();
  }

  /// Puts a shift start with its checks in the outbox ([ShiftOutbox.addStart])
  /// and plans a retry.
  Future<void> addStart(OutboxItem start, List<OutboxItem> checks) async {
    await outbox.addStart(start, checks);
    await refresh();
    retryLater();
  }

  /// Sends the note [item] at once; without signal or a session it waits
  /// here. True when it is with the office. One the server refuses throws:
  /// the text is still on the screen then.
  Future<bool> sendNote(OutboxItem item) async {
    try {
      await _sendNote(api, item);
      return true;
    } on ShiftApiException catch (e) {
      if (!e.mayWait) rethrow;
      await add(item);
      return false;
    }
  }

  /// Puts [item] in the outbox and plans a retry.
  Future<void> add(OutboxItem item) async {
    await outbox.add(item);
    await refresh();
    retryLater();
  }

  /// Sends the checklist run [item] now; it is not kept.
  Future<ChecklistResult> sendChecklist(OutboxItem item) => _sendChecklist(api, item);

  /// Sends the checklist run [item] of [list] at once with its run ID and
  /// time, so a lost reply can be sent again safely. Without signal, or
  /// without a session (vehicle-app#186), it waits
  /// (sent before the end that follows) and the result is worked out here
  /// ([localChecklistResult]).
  Future<ChecklistResult> submitChecklist(Checklist list, OutboxItem item) async {
    try {
      return await _sendChecklist(api, item);
    } on ShiftApiException catch (e) {
      if (!e.mayWait) rethrow;
      await add(item);
      return localChecklistResult(list, item.answers!, item.clientId);
    }
  }

  /// Sends what waits for the signed-in person. True when nothing of
  /// theirs waits any more (also when signed out: nothing to send now).
  Future<bool> flush() async {
    final uid = api.userId;
    if (uid == null) return true;
    if ((await outbox.itemsOf(uid)).isEmpty) {
      await refresh();
      return true;
    }
    final done = await outbox.flush(api, uid);
    if (_disposed) return done;
    await refresh();
    if (done) {
      _retry?.cancel();
      _retry = null;
      _pause = firstRetry;
    } else if (await _worthRetrying(uid)) {
      retryLater();
    }
    onChanged();
    return done;
  }

  /// A refused start changes only when the office does something: tried
  /// again at the next load or send (during its drive with the shift check
  /// every minute), not by the timer here.
  Future<bool> _worthRetrying(String uid) async {
    final items = await outbox.itemsOf(uid);
    final refused = {for (final i in items) if (i.refused) i.shiftId};
    return items.any((i) => !refused.contains(i.shiftId));
  }

  /// Plans the next try, unless one is planned.
  void retryLater() {
    if (_disposed || _retry != null) return;
    final pause = _pause;
    _pause = pause * 2 > maxRetry ? maxRetry : pause * 2;
    _retry = Timer(pause, () {
      _retry = null;
      unawaited(onRetry?.call() ?? flush());
    });
  }

  void dispose() {
    _disposed = true;
    _retry?.cancel();
    _retry = null;
  }
}

/// A random version 4 UUID, for a write made on the phone.
String newClientId([Random? random]) {
  final r = random ?? Random.secure();
  final b = List<int>.generate(16, (_) => r.nextInt(256));
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  final h = [for (final x in b) x.toRadixString(16).padLeft(2, '0')].join();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
}

/// The result of a checklist run kept in the outbox, worked out on the
/// phone from [checklist]'s items as the server would (`submit_checklist`):
/// an item with an expectation that the answer misses fails, and so does an
/// unanswered item that blocks the start, except the alcohol check's
/// detector reading. An unanswered required item counts as failed too (the
/// server would refuse it; the screen does not send one). A photo is never
/// missed. Its ID is the
/// run's [clientId]; it is marked [ChecklistResult.queued].
ChecklistResult localChecklistResult(Checklist checklist, Map<String, Object?> answers, String clientId) {
  bool unanswered(ChecklistItem i) {
    final a = answers[i.id];
    return a == null || (a is String && a.trim().isEmpty);
  }

  bool readingExempt(ChecklistItem i) => checklist.template == 'alcohol_check' && i.key == 'reading' && i.kind == ItemKind.number;
  final failed = [
    for (final i in checklist.items)
      if (i.fails(answers[i.id]) ||
          (i.kind != ItemKind.photo && unanswered(i) && (i.required || (i.blocksStart && !readingExempt(i)))))
        i,
  ];
  return ChecklistResult(
    queued: true,
    id: clientId,
    passed: failed.isEmpty,
    blockingFailed: failed.any((i) => i.blocksStart),
    failedItems: [for (final i in failed) i.id],
  );
}
