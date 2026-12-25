import 'package:buspilot_vehicle/src/shift/shift_controller.dart';
import 'package:buspilot_vehicle/src/shift/shift_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final shiftJson = {
    'id': 's1',
    'vehicle_id': 'v2',
    'vehicle_name': 'Bus 2',
    'tracking_device_id': 'bpv-x',
    'started_at': '2026-11-29T22:40:00+00:00',
    'ended_at': null,
    'ended_how': null,
  };

  test('start_shift answers', () {
    expect(StartShiftResult.fromJson({'status': 'started', 'shift': shiftJson}), isA<ShiftStarted>());
    expect(StartShiftResult.fromJson({'status': 'already_started', 'shift': shiftJson}), isA<ShiftStarted>());
    final c = StartShiftResult.fromJson({
      'status': 'conflict',
      'reason': 'vehicle_in_shift',
      'open_shift': {'id': 's0', 'vehicle_name': 'Bus 2', 'started_at': '2026-11-29T22:40:00Z', 'driver_name': 'Tanaka'},
    }) as ShiftConflict;
    expect(c.deviceInShift, isFalse);
    expect(c.openShift!.driverName, 'Tanaka');
    final race = StartShiftResult.fromJson({'status': 'conflict', 'reason': 'concurrent_start', 'open_shift': null}) as ShiftConflict;
    expect(race.openShift, isNull);
    expect((StartShiftResult.fromJson({'status': 'checklists_required', 'checklists': ['a', 'b']}) as ChecklistsRequired).checklistIds, ['a', 'b']);
    expect((StartShiftResult.fromJson({'status': 'blocked', 'records': ['r']}) as StartBlocked).recordIds, ['r']);
    expect(() => StartShiftResult.fromJson({'status': 'what'}), throwsFormatException);
  });

  test('shift ended automatically', () {
    final s = Shift.fromJson({...shiftJson, 'ended_at': '2026-11-30T08:40:00Z', 'ended_how': 'automatic'});
    expect(s.open, isFalse);
    expect(s.endedHow, EndedHow.automatic);
    expect(s.startedAt.isUtc, isFalse);
  });

  test('items fail only against an expectation', () {
    const yes = ChecklistItem(id: 'a', label: 'x', kind: ItemKind.yesNo, expected: false);
    expect(yes.fails(true), isTrue);
    expect(yes.fails(false), isFalse);
    expect(yes.fails(null), isFalse);
    const num = ChecklistItem(id: 'b', label: 'x', kind: ItemKind.number, expected: {'max': 0.15});
    expect(num.fails(0.2), isTrue);
    expect(num.fails(0.1), isFalse);
    const choice = ChecklistItem(id: 'c', label: 'x', kind: ItemKind.choice, expected: ['ok']);
    expect(choice.fails('bad'), isTrue);
    const free = ChecklistItem(id: 'd', label: 'x', kind: ItemKind.text);
    expect(free.fails('anything'), isFalse);
  });

  test('checklist items are sorted by position', () {
    final c = Checklist.fromJson({
      'id': 'c',
      'name': {'ja': '点検'},
      'moment': 'shift_end',
      'checklist_item': [
        {'id': 'b', 'label': {'en': 'B'}, 'kind': 'text', 'position': 2},
        {
          'id': 'a',
          'label': {'en': 'A'},
          'kind': 'choice',
          'position': 1,
          'options': [
            {'value': 'face', 'label': {'ja': '対面', 'en': 'Face to face'}},
          ],
        },
      ],
    });
    expect(c.moment, ChecklistMoment.shiftEnd);
    expect(c.items.map((i) => i.id), ['a', 'b']);
    expect(c.items.first.options.single.value, 'face');
  });

  test('i18n text falls back to Japanese, then English', () {
    expect(i18nText({'ja': '点検', 'en': 'Check'}, 'en'), 'Check');
    expect(i18nText({'ja': '点検'}, 'en'), '点検');
    expect(i18nText({'en': 'Check'}, 'ja'), 'Check');
    expect(i18nText({'de': 'Prüfung'}, 'ja'), 'Prüfung');
    expect(i18nText(null, 'ja'), '');
  });

  test('join codes', () {
    const joinSecret = '33333333-3333-4333-8333-333333333333';
    const id = '22222222-2222-4222-8222-222222222222';
    expect(JoinCode.tryParse(const JoinCode(id, joinSecret).encode())!.shiftId, id);
    expect(JoinCode.tryParse(const JoinCode(id, joinSecret).encode())!.code, joinSecret);
    // The code before server#35: only the shift's ID, no secret.
    expect(JoinCode.tryParse('{"t":"buspilot-join","v":1,"shift":"$id"}'), isNull);
    expect(JoinCode.tryParse('{"t":"buspilot-join","v":2,"shift":"$id"}'), isNull);
    expect(JoinCode.tryParse('{"t":"buspilot-join","v":1,"shift":"x"}'), isNull);
    expect(JoinCode.tryParse('{"t":"buspilot-setup","v":1}'), isNull);
    expect(JoinCode.tryParse('hello'), isNull);
  });

  test('the vehicle driven last comes first', () {
    const a = Vehicle(id: 'a', name: 'Bus 1');
    const b = Vehicle(id: 'b', name: 'Bus 2');
    const c = Vehicle(id: 'c', name: 'Bus 3');
    expect(sortVehicles([c, a, b], 'c').map((v) => v.id), ['c', 'a', 'b']);
    expect(sortVehicles([c, a, b], null).map((v) => v.id), ['a', 'b', 'c']);
  });

  group('alcohol check kind', () {
    Map<String, dynamic> item(String id, String key, String kind, {String? prefill}) => {
      'id': id,
      'key': key,
      'kind': kind,
      'label': {'en': key},
      'position': 10,
      'prefill': prefill,
    };
    Checklist list(String? template, String? kind, List<Map<String, dynamic>> items) => Checklist.fromJson({
      'id': 'c1',
      'name': {'en': 'Alcohol check'},
      'moment': 'shift_start',
      'template': template,
      'template_kind': kind,
      'checklist_item': items,
    });

    test('short: the self-declaration items', () {
      final c = list('alcohol_check', 'short', [item('a', 'no_alcohol', 'yes_no'), item('b', 'reading', 'number')]);
      expect(c.alcoholKind, AlcoholCheckKind.short);
      expect(c.itemByKey('reading')!.id, 'b');
    });

    test('full: prefilled items are marked', () {
      final c = list('alcohol_check', 'full', [item('m', 'method', 'choice', prefill: 'last_answer'), item('r', 'checked_by', 'text')]);
      expect(c.alcoholKind, AlcoholCheckKind.full);
      expect(c.items.map((i) => i.prefill), [true, false]);
    });

    test('short kind with other items is shown as a full list', () {
      final c = list('alcohol_check', 'short', [item('a', 'no_alcohol', 'yes_no'), item('x', 'note', 'text')]);
      expect(c.alcoholKind, AlcoholCheckKind.full);
    });

    test('an own checklist has no kind', () {
      expect(list(null, null, [item('a', 'no_alcohol', 'yes_no')]).alcoholKind, isNull);
    });
  });
}
