import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../messages/while_standing.dart';
import '../road/road_controller.dart';
import '../shift/shift_controller.dart';
import '../shift/shift_models.dart' show CrewRole;
import '../ui/widgets.dart';
import 'record_route_screen.dart';
import 'recording_api.dart';
import 'recording_texts.dart';

/// What the shift screen says about recording a route's line: thanks after
/// one, what to do in the one that is on, or the one the office planned.
List<Widget> recordingNotices(BuildContext context, ShiftController c, RoadController? road) {
  final recording = c.recording;
  if (recording == null || c.crewRole != CrewRole.driver) return const [];
  final l = context.l10n;
  final lang = Localizations.localeOf(context).languageCode;
  final done = recording.done;
  final now = recording.current;
  final trip = road?.trip;
  final started = now != null && (trip?.id == now.tripId ? recording.started(trip!) : true);
  return [
    if (done != null)
      Notice(
        key: const Key('recording-done'),
        text: '${recordingHeading(l, done, lang)}\n${l.recordThanks}',
        tone: NoticeTone.ok,
        onDismiss: recording.dismissDone,
        dismissTooltip: l.closeButton,
      ),
    if (now != null && started)
      Notice(
        key: const Key('recording-on'),
        text: [recordingHeading(l, now, lang), l.recordHow, if (trip?.active != true) l.recordBeginsByItself, l.recordHowRiders].join('\n'),
        icon: Icons.route,
      )
    else if (now != null)
      Notice(
        key: const Key('recording-planned'),
        text: '${recordingHeading(l, now, lang)}\n${l.recordPlanned}',
        icon: Icons.route,
        action: heldWhileDriving(c, road) || now.patternId == null ? null : l.recordPlannedOpen,
        onAction: () async {
          final route = RouteToRecord(patternId: now.patternId!, route: now.route, name: '', startsOn: firstDayAhead(now.validFrom, c.now));
          if (await openRecordRouteStart(context, c, road, route)) await road?.expectTrip();
        },
      ),
  ];
}

/// The way in; null when there is nothing to record, or it is on already.
Widget? recordRouteRow(BuildContext context, ShiftController c, RoadController? road) {
  final recording = c.recording;
  if (recording == null || c.crewRole != CrewRole.driver || c.shift?.vehicleId == null) return null;
  if (recording.current != null || !recording.anyToRecord) return null;
  final l = context.l10n;
  // A trip that runs keeps the bus: the recording would wait for its end.
  final onTrip = road?.trip?.active == true;
  final held = heldWhileDriving(c, road);
  return ListTile(
    key: const Key('record-route'),
    leading: const TintIcon(Icons.add_road),
    title: Text(l.recordRow),
    subtitle: Text(held ? l.roadMenuWhenStopped : onTrip ? l.recordRowAfterTrip : l.recordRowHint),
    trailing: const Icon(Icons.chevron_right),
    enabled: !c.busy && !held && !onTrip,
    onTap: () => openRecordRoute(context, c, road),
  );
}
