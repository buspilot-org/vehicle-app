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
