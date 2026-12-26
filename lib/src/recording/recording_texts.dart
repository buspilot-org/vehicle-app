import 'package:intl/intl.dart' show DateFormat;

import '../l10n/l10n.dart';
import '../shift/shift_models.dart' show i18nText;
import 'recording_api.dart';

/// "Route recording: Kitano line"; the trip's own title has no route.
String recordingHeading(AppLocalizations l, RouteRecording r, String lang) {
  final route = i18nText(r.route, lang);
  return route.isEmpty ? l.recordHeadingOnly : l.recordHeading(route);
}

/// "From Shin-Kobe to School"; null when a name is missing.
String? stopsText(AppLocalizations l, RouteToRecord r, String lang) {
  final first = i18nText(r.firstStop, lang);
  final last = i18nText(r.lastStop, lang);
  return first.isEmpty || last.isEmpty ? null : l.recordFromTo(first, last);
}

/// "For the new timetable from Mon, Jan 4. …"; null for a way in use already.
String? startsText(AppLocalizations l, RouteToRecord r, String lang) => switch (r.startsOn) {
  final day? => l.recordStartsOn(DateFormat.MMMEd(lang).format(day)),
  null => null,
};
