import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../messages/while_standing.dart';
import '../road/road_controller.dart';
import '../shift/shift_api.dart';
import '../shift/shift_controller.dart';
import '../shift/shift_models.dart' show i18nText;
import '../shift/shift_texts.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';
import 'recording_api.dart';
import 'recording_texts.dart';

/// "Record a route" (vehicle-app#228): the routes without a line, then how
/// it works. The app does not follow the bus without a running trip, so the
/// driver is asked first whether it stands ([standsStill]); the pages close
/// when a trip drives.
Future<void> openRecordRoute(BuildContext context, ShiftController controller, RoadController? road) async {
  if (!await standsStill(context, controller, road, askWithoutTrip: true) || !context.mounted) return;
  final started = await Navigator.of(context).push<bool>(
    MaterialPageRoute(
      builder: (_) => WhileStanding(
        controller: controller,
        road: road,
        child: RecordRouteScreen(controller: controller, road: road),
      ),
    ),
  );
  if (started == true) await road?.expectTrip();
}

/// How it works, for the drive [route] (one the office planned, or picked
/// from the list: [asked] there already), with the button that starts it.
/// True when it started.
Future<bool> openRecordRouteStart(BuildContext context, ShiftController controller, RoadController? road, RouteToRecord route, {bool asked = false}) async {
  if (!await standsStill(context, controller, road, askWithoutTrip: !asked) || !context.mounted) return false;
  final started = await Navigator.of(context).push<bool>(
    MaterialPageRoute(
      builder: (_) => WhileStanding(
        controller: controller,
        road: road,
        child: RecordRouteStartScreen(controller: controller, route: route),
      ),
    ),
  );
  return started == true;
}

class RecordRouteScreen extends StatefulWidget {
  const RecordRouteScreen({super.key, required this.controller, this.road});

  final ShiftController controller;
  final RoadController? road;

  @override
  State<RecordRouteScreen> createState() => _RecordRouteScreenState();
}

class _RecordRouteScreenState extends State<RecordRouteScreen> {
  List<RouteToRecord>? _routes;
  ShiftApiException? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final routes = await widget.controller.recording!.readToRecord();
      if (mounted) setState(() => _routes = routes);
    } on ShiftApiException catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _open(RouteToRecord r) async {
    final started = await openRecordRouteStart(context, widget.controller, widget.road, r, asked: true);
    if (started && mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final lang = Localizations.localeOf(context).languageCode;
    final routes = _routes;
    return Scaffold(
      appBar: AppBar(title: Text(l.recordTitle)),
      body: ListView(
        padding: pagePadding,
        children: [
          if (_error != null)
            Notice(text: apiErrorText(l, _error!), tone: NoticeTone.attention, icon: Icons.cloud_off, action: l.retryButton, onAction: _load)
          else if (routes == null)
            const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
          else if (routes.isEmpty)
            Notice(text: l.recordListEmpty)
          else ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
              child: Text(l.recordListBody, style: Theme.of(context).textTheme.bodyLarge),
            ),
            Card(
              child: Column(
                children: [
                  for (final r in routes)
                    ListTile(
                      key: Key('record-${r.patternId}'),
                      leading: const TintIcon(Icons.route),
                      title: Text(i18nText(r.route, lang)),
                      subtitle: Text([r.name, ?stopsText(l, r, lang), if (r.inReview) l.recordInReview else ?startsText(l, r, lang)].where((t) => t.isNotEmpty).join('\n')),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => _open(r),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class RecordRouteStartScreen extends StatefulWidget {
  const RecordRouteStartScreen({super.key, required this.controller, required this.route});

  final ShiftController controller;
  final RouteToRecord route;

  @override
  State<RecordRouteStartScreen> createState() => _RecordRouteStartScreenState();
}

class _RecordRouteStartScreenState extends State<RecordRouteStartScreen> {
  bool _starting = false;
  String? _error;

  Future<void> _start() async {
    if (_starting) return;
    final l = context.l10n;
    setState(() {
      _starting = true;
      _error = null;
    });
    try {
      await widget.controller.recording!.start(widget.route);
      if (mounted) Navigator.of(context).pop(true);
    } on ShiftApiException catch (e) {
      if (!mounted) return;
      setState(
        () => _error = switch (e.error) {
          ShiftApiError.refused => l.recordNoLonger,
          ShiftApiError.network => l.recordNeedsSignal,
          _ => apiErrorText(l, e),
        },
      );
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final lang = Localizations.localeOf(context).languageCode;
    final theme = Theme.of(context);
    final r = widget.route;
    final under = [r.name, ?stopsText(l, r, lang), ?startsText(l, r, lang)].where((t) => t.isNotEmpty).join('\n');
    Widget line(IconData icon, String text) => Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: context.brand.primaryStrong),
          const SizedBox(width: 12),
          Expanded(child: Text(text, style: theme.textTheme.bodyLarge)),
        ],
      ),
    );
    return Scaffold(
      appBar: AppBar(title: Text(l.recordTitle)),
      body: ListView(
        padding: pagePadding,
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(i18nText(r.route, lang), style: theme.textTheme.headlineSmall),
                  if (under.isNotEmpty) Text(under, style: theme.textTheme.titleMedium?.copyWith(color: context.brand.textMuted)),
                  const SizedBox(height: 16),
                  Text(l.recordHow, style: theme.textTheme.titleLarge),
                  line(Icons.sentiment_satisfied_outlined, l.recordHowPace),
                  line(Icons.visibility_off_outlined, l.recordHowRiders),
                  line(Icons.save_outlined, l.recordHowSignal),
                ],
              ),
            ),
          ),
          if (_error != null) Notice(key: const Key('record-error'), text: _error!, tone: NoticeTone.attention),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: FilledButton(
              key: const Key('record-start'),
              onPressed: _starting ? null : _start,
              child: _starting
                  ? const SizedBox.square(dimension: 24, child: CircularProgressIndicator(strokeWidth: 3))
                  : Text(l.recordStart),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Text(l.recordStartHint, textAlign: TextAlign.center, style: theme.textTheme.bodyMedium?.copyWith(color: context.brand.textMuted)),
          ),
        ],
      ),
    );
  }
}
