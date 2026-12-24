import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'shift_api.dart';
import 'shift_models.dart';

/// What waits in the [ShiftOutbox].
enum OutboxKind {
  /// An end-of-shift checklist run (`submit_checklist`).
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
  });

  final OutboxKind kind;

  /// Whose write it is: sent only with this person's session.
  final String userId;
  final String shiftId;

  /// The ID made on the phone: the checklist run's `p_client_id` (sent again
  /// with the same ID, the server records nothing new), and the item's key
  /// here.
  final String clientId;

  /// When the driver answered the checklist or tapped End.
  final DateTime at;

  final String? checklistId;
  final String? vehicleId;
  final Map<String, Object?>? answers;
  final String? deviceId;

  /// The end of an assistant: they left the shift, which goes on.
  final bool leave;

  /// The note.
  final String? text;

  Map<String, Object?> toJson() => {
    'kind': kind.name,
    'user': userId,
    'shift': shiftId,
    'client': clientId,
    'at': at.toUtc().toIso8601String(),
    if (checklistId != null) 'checklist': checklistId,
    if (vehicleId != null) 'vehicle': vehicleId,
    if (answers != null) 'answers': answers,
    if (deviceId != null) 'device': deviceId,
    if (leave) 'leave': true,
    'text': ?text,
  };

  /// Null for an entry that cannot be read (broken, or from a newer app).
  static OutboxItem? fromJson(Object? j) {
    if (j is! Map) return null;
    final kind = OutboxKind.values.where((k) => k.name == j['kind']).firstOrNull;
    final at = DateTime.tryParse(j['at'] as String? ?? '');
    final user = j['user'];
    final shift = j['shift'];
    final client = j['client'];
    if (kind == null || at == null || user is! String || shift is! String || client is! String) return null;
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
    );
    if (kind == OutboxKind.note && item.text == null) return null;
    if (kind == OutboxKind.checklist && (item.checklistId == null || item.vehicleId == null || item.answers == null)) return null;
    return item;
  }
}

/// The writes of a shift end (vehicle-app#189) and the notes to the office
/// (vehicle-app#215) made without signal, in order, in app-private storage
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

  Future<void> _remove(String clientId) => _locked(() async => _write([...(await items()).where((i) => i.clientId != clientId)]));

  /// Whether a checklist run of [userId] was refused for good.
  Future<bool> undelivered(String userId) async => (await _prefs.getStringList(undeliveredKey) ?? const []).contains(userId);

  /// Whether a note of [userId] was refused for good or got too old.
  Future<bool> undeliveredNote(String userId) async => (await _prefs.getStringList(undeliveredNoteKey) ?? const []).contains(userId);

  /// The list of people a dropped [kind] is told to; null for an end (the
  /// shift has ended by then anyway).
  static String? _undeliveredList(OutboxKind kind) => switch (kind) {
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
  /// the log (and for a checklist run, on the person's check-in). True when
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
    while (true) {
      if (api.userId != userId) return false;
      if (reached) await _dropOld();
      final all = await itemsOf(userId);
      if (all.isEmpty) return true;
      final mine = [...all.where((i) => !later.contains(i.clientId))];
      if (mine.isEmpty) return false;
      final now = _clock();
      // The first one young enough to send; older ones before it are
      // dropped after this send anyway, so the order still holds.
      final item = mine.where((i) => !_tooOld(i, now)).firstOrNull;
      if (item == null) {
        // Only old ones: is the server there? A read says so without
        // writing anything.
        try {
          await api.shift(mine.first.shiftId);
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
      case OutboxKind.checklist:
        await _sendChecklist(api, item);
      case OutboxKind.end:
        // `ended`, `left` or `already_ended` (ended in Office meanwhile):
        // all done.
        await api.endShift(item.shiftId, endedAt: item.at);
      case OutboxKind.note:
        await _sendNote(api, item);
    }
  }
}

/// `add_shift_note` for the note [item], with its ID and time.
Future<void> _sendNote(ShiftApi api, OutboxItem item) =>
    api.addShiftNote(id: item.clientId, shiftId: item.shiftId, body: item.text!, writtenAt: item.at);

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

  /// Only notes to the office wait, no shift end and no checklist.
  bool onlyNotes = false;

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
      _set(const [], false, false);
      return;
    }
    final items = await outbox.itemsOf(uid);
    final undelivered = await outbox.undelivered(uid);
    final note = await outbox.undeliveredNote(uid);
    // Signed out or someone else meanwhile: the next look answers.
    if (api.userId == uid) _set(items, undelivered, note);
  }

  void _set(List<OutboxItem> items, bool undelivered, bool noteUndelivered) {
    final ends = items.where((i) => i.kind == OutboxKind.end);
    final w = items.isNotEmpty;
    final end = ends.isNotEmpty;
    final leave = end && ends.every((i) => i.leave);
    final note = items.any((i) => i.kind == OutboxKind.note);
    final only = note && items.every((i) => i.kind == OutboxKind.note);
    if (w == waiting &&
        end == endWaiting &&
        leave == waitingLeave &&
        undelivered == this.undelivered &&
        note == noteWaiting &&
        only == onlyNotes &&
        noteUndelivered == this.noteUndelivered) {
      return;
    }
    noteWaiting = note;
    onlyNotes = only;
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
    } else {
      retryLater();
    }
    onChanged();
    return done;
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
/// server would refuse it; the screen does not send one). Its ID is the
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
          (unanswered(i) && ((i.required && i.kind != ItemKind.photo) || (i.blocksStart && !readingExempt(i)))))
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
