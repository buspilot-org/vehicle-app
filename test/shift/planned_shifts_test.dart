import 'package:buspilot_vehicle/src/shift/shift_api.dart';
import 'package:buspilot_vehicle/src/shift/shift_models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  test("today's planned shifts, and yesterday's that are not over (vehicle-app#195)", () {
    // 00:15 on the 27th: the 26th's shift from 24:30 to 28:00 is still ahead.
    final now = DateTime(2026, 11, 27, 0, 15);
    expect(
      SupabaseShiftApi.plannedNow(now),
      'service_date.eq.2026-11-27,and(service_date.eq.2026-11-26,ends_at.gt."${now.toUtc().toIso8601String()}")',
    );
  });

  test('the day before the first of a month or year', () {
    expect(SupabaseShiftApi.plannedNow(DateTime(2027, 1, 1, 1)), contains('and(service_date.eq.2026-12-31,'));
    expect(SupabaseShiftApi.plannedNow(DateTime(2027, 3, 1, 1)), contains('and(service_date.eq.2027-02-28,'));
  });

  test('the request carries the filter, for this operator and person only', () async {
    Uri? asked;
    final client = SupabaseClient(
      'https://db.example.org',
      'key',
      httpClient: MockClient((r) async {
        asked = r.url;
        return http.Response('[]', 200, request: r, headers: {'content-type': 'application/json'});
      }),
    );
    addTearDown(client.dispose);
    final now = DateTime(2026, 11, 27, 0, 15);
    expect(await _SignedIn(client).plannedShifts('op1', now), isEmpty);
    final q = asked!.queryParameters;
    expect(q['or'], '(${SupabaseShiftApi.plannedNow(now)})');
    expect(q['operator_id'], 'eq.op1');
    expect(q['user_id'], 'eq.u1');
    expect(q.containsKey('service_date'), isFalse);
  });

  test('the earliest first, checklists in the order of the office (vehicle-app#224)', () async {
    // The client sorts descending unless it is told otherwise.
    final asked = <Uri>[];
    final client = SupabaseClient(
      'https://db.example.org',
      'key',
      httpClient: MockClient((r) async {
        asked.add(r.url);
        return http.Response('[]', 200, request: r, headers: {'content-type': 'application/json'});
      }),
    );
    addTearDown(client.dispose);
    final api = _SignedIn(client);
    final now = DateTime(2026, 11, 27, 8);
    Future<String?> order(Future<Object?> Function() read) async {
      asked.clear();
      await read();
      return asked.single.queryParameters['order'];
    }

    expect(await order(() => api.plannedShifts('op1', now)), 'starts_at.asc.nullslast');
    expect(await order(() => api.bookings('op1', now)), 'starts_at.asc.nullslast');
    const lists = 'sort_order.asc.nullslast,id.asc.nullslast';
    expect(await order(() => api.checklistsById(['c1'])), lists);
    expect(await order(() => api.checklistsFor('op1', 'v1', ChecklistMoment.shiftStart)), lists);
    expect(await order(() => api.shiftChecklists('op1')), lists);
  });
}

class _SignedIn extends SupabaseShiftApi {
  _SignedIn(super.client);

  @override
  String? get userId => 'u1';
}
