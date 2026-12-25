import 'dart:convert';

import '../setup/setup_store.dart';
import 'shift_models.dart';

/// What the phone needs to start a drive without signal (vehicle-app#220):
/// the person's vehicles, plans and shift checklists, as of the last check-in
/// that loaded.
class KeptCheckIn {
  const KeptCheckIn({required this.at, required this.role, required this.vehicles, required this.plans, required this.checklists});

  final DateTime at;
  final StaffRole role;
  final List<Vehicle> vehicles;
  final List<PlannedShift> plans;

  /// The shift-start and shift-end checklists of all vehicles.
  final List<Checklist> checklists;

  /// An older copy is not used: vehicles and checks may have changed too
  /// much since.
  static const maxAge = Duration(days: 14);

  List<Checklist> listsFor(String vehicleId, ChecklistMoment moment) => [
    for (final c in checklists)
      if (c.moment == moment && c.appliesTo(vehicleId)) c,
  ];

  Future<void> save(SetupStore store, {required String userId, required String operatorId}) => store.setKeptCheckIn(
    jsonEncode({
      'user': userId,
      'operator': operatorId,
      'at': at.toUtc().toIso8601String(),
      'role': role.name,
      'vehicles': [for (final v in vehicles) v.toKept()],
      'plans': [for (final p in plans) p.toKept()],
      'checklists': [for (final c in checklists) c.toKept()],
    }),
  );

  /// The copy of [userId] at [operatorId]; null when there is none, it is
  /// older than [maxAge], or it cannot be read.
  static Future<KeptCheckIn?> load(SetupStore store, {required String userId, required String operatorId, required DateTime now}) async {
    final json = await store.keptCheckIn(userId);
    if (json == null) return null;
    try {
      final j = jsonDecode(json) as Map;
      if (j['operator'] != operatorId) return null;
      final at = DateTime.parse(j['at'] as String).toLocal();
      if (now.difference(at).abs() > maxAge) return null;
      List<Map<String, dynamic>> rows(String key) => [for (final r in j[key] as List) Map<String, dynamic>.from(r as Map)];
      return KeptCheckIn(
        at: at,
        role: StaffRole.values.byName(j['role'] as String),
        vehicles: [for (final r in rows('vehicles')) Vehicle.fromJson(r)],
        plans: [for (final r in rows('plans')) PlannedShift.fromJson(r)],
        checklists: [for (final r in rows('checklists')) Checklist.fromJson(r)],
      );
    } on Object {
      // An older or broken copy: as if none.
      return null;
    }
  }
}

/// The failed shift-start checks this phone knows of, by person: they hold
/// a start without signal as the server holds one with signal
/// (`start_shift` → `blocked`): for a day, on every vehicle.
class HeldStarts {
  const HeldStarts(this.store);

  final SetupStore store;

  static const holdFor = Duration(hours: 24);

  Future<Map<String, Object?>> _all(DateTime now) async {
    try {
      final j = jsonDecode(await store.heldStarts() ?? '{}');
      if (j is! Map) return {};
      return {
        for (final e in j.entries)
          if (e.key is String && _valid(e.value, now)) e.key as String: e.value,
      };
    } on FormatException {
      return {};
    }
  }

  static bool _valid(Object? v, DateTime now) {
    final at = v is Map ? DateTime.tryParse('${v['at']}') : null;
    return at != null && now.difference(at).abs() < holdFor;
  }

  Future<void> _write(Map<String, Object?> all) => store.setHeldStarts(all.isEmpty ? null : jsonEncode(all));

  /// A failed check holds [userId]'s start from [now]. [again]: it was the
  /// short alcohol check answered "No", which may be a slip.
  Future<void> hold(String userId, DateTime now, {required bool again}) async =>
      _write({...await _all(now), userId: {'at': now.toUtc().toIso8601String(), 'again': again}});

  Future<void> clear(String userId, DateTime now) async {
    final all = await _all(now);
    if (all.remove(userId) != null) await _write(all);
  }

  /// Whether [userId]'s start is held; null when not, else whether the
  /// short alcohol check may be answered again.
  Future<bool?> held(String userId, DateTime now) async {
    final v = (await _all(now))[userId];
    return v is Map ? v['again'] == true : null;
  }
}
