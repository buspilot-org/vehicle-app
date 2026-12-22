import 'dart:convert';

import '../setup/setup_store.dart';
import 'shift_api.dart';
import 'shift_models.dart';

/// The shift-end checklists of the shift's vehicle, kept on the phone for an
/// end without signal (vehicle-app#189). Read when the shift is entered and
/// again at a read of the shift once [freshFor] has passed (the office may
/// change them); forgotten with the shift ([SetupStore.setCurrentShiftId]).
class KeptEndChecklists {
  KeptEndChecklists(this.store);

  final SetupStore store;

  static const freshFor = Duration(minutes: 30);

  /// `shift/vehicle` read in this run of the app, and when.
  String? _keptFor;
  DateTime? _keptAt;

  /// Reads them again for the next shift.
  void reset() {
    _keptFor = null;
    _keptAt = null;
  }

  /// Reads the shift-end checklists of [s]'s vehicle and keeps them for
  /// [userId], while [current] says the shift is still theirs and on that
  /// vehicle; nothing when they were read for it less than [freshFor] before
  /// [now]. A failed read is tried again at the next call.
  Future<void> keep(ShiftApi api, String operatorId, String userId, Shift s, DateTime now, bool Function() current) async {
    final v = s.vehicleId;
    final key = '${s.id}/$v';
    final at = _keptAt;
    if (v == null || (_keptFor == key && at != null && now.difference(at) < freshFor)) return;
    _keptFor = key;
    _keptAt = now;
    try {
      final lists = await api.checklistsFor(operatorId, v, ChecklistMoment.shiftEnd);
      if (!current()) return;
      await store.setKeptEndChecklists(
        jsonEncode({
          'user': userId,
          'shift': s.id,
          'vehicle': v,
          'lists': [for (final l in lists) l.toKept()],
        }),
      );
    } on ShiftApiException {
      if (_keptFor == key) reset();
    }
  }

  /// The lists kept for [userId]'s shift [s] on its current vehicle; null
  /// when none were kept.
  Future<List<Checklist>?> load(String userId, Shift s) async {
    final json = await store.keptEndChecklists(userId);
    if (json == null) return null;
    try {
      final kept = jsonDecode(json);
      if (kept is! Map || kept['shift'] != s.id || kept['vehicle'] != s.vehicleId || kept['lists'] is! List) return null;
      return [for (final l in kept['lists'] as List) Checklist.fromJson(Map<String, dynamic>.from(l as Map))];
    } on Object {
      // An older or broken copy: as if none.
      return null;
    }
  }
}
