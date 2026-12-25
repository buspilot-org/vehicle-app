import 'package:buspilot_vehicle/src/l10n/app_localizations.dart';
import 'package:buspilot_vehicle/src/shift/shift_api.dart';
import 'package:buspilot_vehicle/src/shift/shift_texts.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Server limits (server#98, server#135): vehicle-app#91 and #99.
void main() {
  ShiftApiException map(String code, String message, [String? hint]) =>
      SupabaseShiftApi.postgrestError(PostgrestException(message: message, code: code, hint: hint));

  group('Data API errors', () {
    test('a row limit is limitReached with the hint as detail', () {
      final e = map('54000', 'limit exceeded: live trips per day (at most 5000)', 'limit:live_trips_per_day:5000');
      expect(e.error, ShiftApiError.limitReached);
      expect(e.detail, 'limit:live_trips_per_day:5000');
      expect(map('54000', 'limit exceeded: stops per operator', 'limit:stops_per_operator:10000').error, ShiftApiError.limitReached);
      expect(
        map('54000', 'limit exceeded: trips per planned shift', 'limit:trips_per_planned_shift:200').error,
        ShiftApiError.limitReached,
      );
    });

    test('54000 without a limit hint stays other', () {
      expect(map('54000', 'statement too complex').error, ShiftApiError.other);
      expect(map('54000', 'x', 'something else').error, ShiftApiError.other);
    });

    test('a too long checklist answer is answerTooLong', () {
      expect(map('22023', 'answer too long (at most 1000 characters)', 'limit:checklist_answer:1000').error, ShiftApiError.answerTooLong);
    });

    test('a server that cannot answer now is serverBusy (a waiting write is kept)', () {
      for (final code in ['503', '502', '500', 'PGRST001', 'PGRST003', '08006', '40001', '40P01', '53300', '57014', '57P01']) {
        final e = map(code, 'x');
        expect(e.error, ShiftApiError.serverBusy, reason: code);
        expect(e.unreachable, isTrue, reason: code);
      }
      expect(map('400', 'x').error, ShiftApiError.other);
      expect(map('23505', 'checklist run ID already used').error, ShiftApiError.alreadySaved);
      expect(map('22023', 'checklist is not active').unreachable, isFalse);
    });

    test('serverBusy reads calmly', () {
      final l = lookupAppLocalizations(const Locale('en'));
      expect(apiErrorText(l, const ShiftApiException(ShiftApiError.serverBusy)), "Buspilot can't be reached right now. Please try again in a moment.");
    });

    test('other 22023 errors keep their meaning', () {
      expect(map('22023', 'answer for an unknown item 0b3f').error, ShiftApiError.checklistChanged);
      expect(map('22023', 'missing answer for item 0b3f').error, ShiftApiError.checklistChanged);
      expect(map('22023', 'invalid answer for item 0b3f').error, ShiftApiError.other);
      expect(map('22023', 'x', 'limit:other_thing:5').error, ShiftApiError.other);
    });

    test('the earlier codes are unchanged', () {
      expect(map('42501', 'not allowed').error, ShiftApiError.notAllowed);
      expect(map('P0001', 'vehicle is not active').error, ShiftApiError.refused);
      expect(map('PGRST301', 'JWT expired').error, ShiftApiError.signedOut);
      expect(map('PGRST303', 'JWT expired').error, ShiftApiError.signedOut);
      expect(map('23505', 'duplicate key').error, ShiftApiError.alreadySaved);
    });
  });

  group('texts', () {
    for (final locale in const [Locale('en'), Locale('ja')]) {
      final l = lookupAppLocalizations(locale);

      test('${locale.languageCode}: a per-day limit says today, others do not', () {
        expect(apiErrorText(l, const ShiftApiException(ShiftApiError.limitReached, 'limit:live_trips_per_day:5000')), l.errLimitToday);
        expect(apiErrorText(l, const ShiftApiException(ShiftApiError.limitReached, 'limit:route_recordings_per_day:500')), l.errLimitToday);
        expect(apiErrorText(l, const ShiftApiException(ShiftApiError.limitReached, 'limit:stops_per_operator:10000')), l.errLimitReached);
        expect(apiErrorText(l, const ShiftApiException(ShiftApiError.limitReached)), l.errLimitReached);
        expect(l.errLimitToday, isNot(l.errLimitReached));
      });

      test('${locale.languageCode}: a too long answer has its own text', () {
        expect(apiErrorText(l, const ShiftApiException(ShiftApiError.answerTooLong)), l.errAnswerTooLong);
        expect(l.errAnswerTooLong, isNot(l.errServer));
      });
    }
  });
}
