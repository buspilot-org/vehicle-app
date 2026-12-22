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
    );
    if (kind == OutboxKind.checklist && (item.checklistId == null || item.vehicleId == null || item.answers == null)) return null;
    return item;
  }
}

/// The writes of a shift end made without signal (vehicle-app#189), in
/// order, in app-private storage (key `shift.outbox`). Kept over app
/// restarts and sign-outs: each one is sent with its own person's session.
class ShiftOutbox {
  ShiftOutbox([SharedPreferencesAsync? prefs]) : _prefs = prefs ?? SharedPreferencesAsync();

  final SharedPreferencesAsync _prefs;
  static const key = 'shift.outbox';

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
  Future<void> add(OutboxItem item) async => _write([...await items(), item]);

  Future<void> _remove(String clientId) async => _write([...(await items()).where((i) => i.clientId != clientId)]);

  /// What waits for [userId], oldest first.
  Future<List<OutboxItem>> itemsOf(String userId) async => [...(await items()).where((i) => i.userId == userId)];

  Future<bool>? _flushing;
  String? _flushingFor;

  /// Sends [userId]'s items in order with [api] (signed in as them). Stops
  /// at the first one that cannot be sent now (no connection, signed out)
  /// and keeps it and the ones after it. One the server refuses for good is
  /// dropped, with a note in the log. True when nothing of theirs waits any
  /// more. A send for the same person already under way answers for this
  /// one.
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
    for (final item in await itemsOf(userId)) {
      if (api.userId != userId) return false;
      try {
        await _send(api, item);
      } on ShiftApiException catch (e) {
        if (e.error == ShiftApiError.network || e.error == ShiftApiError.signedOut) return false;
        debugPrint('Shift outbox: the server refused the ${item.kind.name} ${item.clientId} of shift ${item.shiftId} for good, dropped: $e');
      }
      await _remove(item.clientId);
    }
    return true;
  }

  static Future<void> _send(ShiftApi api, OutboxItem item) async {
    switch (item.kind) {
      case OutboxKind.checklist:
        await _sendChecklist(api, item);
      case OutboxKind.end:
        // `ended`, `left` or `already_ended` (ended in Office meanwhile):
        // all done.
        await api.endShift(item.shiftId, endedAt: item.at);
    }
  }
}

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

  /// The end that waits is an assistant leaving (for the note).
  bool waitingLeave = false;

  Timer? _retry;
  Duration _pause = firstRetry;
  bool _disposed = false;

  /// Whether a retry is planned.
  bool get retrying => _retry != null;

  /// Looks again at what waits for the signed-in person.
  Future<void> refresh() async {
    final uid = api.userId;
    final items = uid == null ? const <OutboxItem>[] : await outbox.itemsOf(uid);
    _set(items);
  }

  void _set(List<OutboxItem> items) {
    final w = items.isNotEmpty;
    final leave = items.any((i) => i.kind == OutboxKind.end && i.leave) && !items.any((i) => i.kind == OutboxKind.end && !i.leave);
    if (w == waiting && leave == waitingLeave) return;
    waiting = w;
    waitingLeave = leave;
    if (!_disposed) onChanged();
  }

  /// Puts [item] in the outbox and plans a retry.
  Future<void> add(OutboxItem item) async {
    await outbox.add(item);
    await refresh();
    retryLater();
  }

  /// Sends the checklist run [item] of [list] at once with its run ID and
  /// time, so a lost reply can be sent again safely. Without signal it waits
  /// (sent before the end that follows) and the result is worked out here
  /// ([localChecklistResult]).
  Future<ChecklistResult> submitChecklist(Checklist list, OutboxItem item) async {
    try {
      return await _sendChecklist(api, item);
    } on ShiftApiException catch (e) {
      if (e.error != ShiftApiError.network) rethrow;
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
      _set(const []);
      return true;
    }
    final done = await outbox.flush(api, uid);
    if (_disposed) return done;
    if (api.userId == uid) _set(await outbox.itemsOf(uid));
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
/// phone from [checklist]'s items as the server would: an item with an
/// expectation that the answer misses fails. An unanswered required item
/// counts as failed too (the server would refuse it; the screen does not
/// send one). Its ID is the run's [clientId].
ChecklistResult localChecklistResult(Checklist checklist, Map<String, Object?> answers, String clientId) {
  final failed = [
    for (final i in checklist.items)
      if (i.fails(answers[i.id]) || (i.required && i.kind != ItemKind.photo && answers[i.id] == null)) i,
  ];
  return ChecklistResult(
    id: clientId,
    passed: failed.isEmpty,
    blockingFailed: failed.any((i) => i.blocksStart),
    failedItems: [for (final i in failed) i.id],
  );
}
