import 'dart:async';

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../road/road_controller.dart';
import '../shift/shift_api.dart';
import '../shift/shift_controller.dart';
import '../shift/shift_flows.dart' show showError;
import '../shift/shift_texts.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';
import 'my_shifts.dart';
import 'while_standing.dart';

Future<void> openMyShifts(BuildContext context, ShiftController controller, {RoadController? road}) async {
  final shifts = controller.messages?.shifts;
  if (shifts == null || !await standsStill(context, controller, road) || !context.mounted) return;
  await Navigator.of(context).push(
    MaterialPageRoute<void>(
      settings: const RouteSettings(name: myShiftsRoute),
      builder: (_) => WhileStanding(
        controller: controller,
        road: road,
        child: MyShiftsPage(shifts: shifts),
      ),
    ),
  );
}

const myShiftsRoute = 'my-shifts';

/// The person's planned shifts of the next two weeks, with what is new,
/// changed or cancelled (vehicle-app#219), and which pushes they want.
/// A change counts as seen once its card was on the screen.
class MyShiftsPage extends StatefulWidget {
  const MyShiftsPage({super.key, required this.shifts});

  final MyShifts shifts;

  @override
  State<MyShiftsPage> createState() => _MyShiftsPageState();
}

class _MyShiftsPageState extends State<MyShiftsPage> {
  MyShifts get _s => widget.shifts;

  /// Stay marked as long as the page is open, although they count as seen;
  /// by shift.
  final Map<String, UpcomingShift> _marked = {};

  /// The cards of [_marked], to know which were on the screen.
  final Map<String, GlobalKey> _cards = {};

  @override
  void initState() {
    super.initState();
    _mark();
    _s.addListener(_changed);
    unawaited(_s.refresh());
    unawaited(_s.readKinds());
    _markLater();
  }

  /// Once the cards are laid out.
  void _markLater() => WidgetsBinding.instance
    ..addPostFrameCallback((_) => _markVisible())
    ..ensureVisualUpdate();

  Future<void> _refresh() => Future.wait([_s.refresh(), _s.readKinds()]);

  @override
  void dispose() {
    _s.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (!mounted) return;
    setState(() => _mark());
    _markLater();
  }

  void _mark() {
    for (final s in _s.shifts) {
      if (s.change != null) _marked[s.id] = s;
    }
  }

  /// Only what is on the screen counts as seen: not further down, not behind
  /// another page or app.
  void _markVisible() {
    if (!mounted) return;
    final state = WidgetsBinding.instance.lifecycleState;
    if (state != null && state != AppLifecycleState.resumed) return;
    if (!(ModalRoute.of(context)?.isCurrent ?? true)) return;
    final screen = MediaQuery.sizeOf(context).height;
    bool visible(String id) {
      final box = _cards[id]?.currentContext?.findRenderObject();
      if (box is! RenderBox || !box.attached || !box.hasSize) return false;
      final top = box.localToGlobal(Offset.zero).dy;
      // The mark, the day and the hours.
      return top + box.size.height > kToolbarHeight * 2 && top + box.size.height * 0.6 < screen;
    }

    final seen = [
      for (final s in _s.shifts)
        if (s.change != null && visible(s.id)) s.change!.id,
    ];
    if (seen.isNotEmpty) unawaited(_s.seen(seen));
  }

  List<UpcomingShift> get _shown {
    final now = {for (final s in _s.shifts) s.id};
    return [
      for (final s in _s.shifts) s.change == null && _marked[s.id]?.cancelled == false ? s.withChange(_marked[s.id]!.change) : s,
      for (final s in _marked.values)
        if (s.cancelled && !now.contains(s.id)) s,
    ]..sort((a, b) => a.startsAt.compareTo(b.startsAt));
  }

  Future<void> _set({bool? shiftReminder, bool? planChanges}) async {
    try {
      await _s.setKind(shiftReminder: shiftReminder, planChanges: planChanges);
    } on ShiftApiException catch (e) {
      if (mounted) showError(context, apiErrorText(context.l10n, e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final shown = _shown;
    final kinds = _s.kinds;
    return Scaffold(
      appBar: AppBar(title: Text(l.myShiftsTitle)),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: NotificationListener<ScrollEndNotification>(
          onNotification: (_) {
            _markLater();
            return false;
          },
          child: ListView(
            padding: pagePadding,
            children: [
              if (shown.isEmpty && !_s.loaded && !_s.notLoaded)
                const Center(
                  child: Padding(padding: EdgeInsets.all(32), child: CircularProgressIndicator()),
                )
              else if (_s.notLoaded)
                Notice(
                  text: !_s.offline ? l.myShiftsNotNow : (_s.loaded ? l.myShiftsMayBeOld : l.myShiftsNotLoaded),
                  icon: _s.offline ? Icons.cloud_off : Icons.info_outline,
                )
              else if (shown.isEmpty)
                Notice(text: l.myShiftsEmpty),
              if (_marked.isNotEmpty) Notice(key: const Key('my-shifts-count'), text: l.myShiftsCount(_marked.length), icon: Icons.calendar_month),
              for (final s in shown)
                KeyedSubtree(
                  key: _marked.containsKey(s.id) ? _cards.putIfAbsent(s.id, GlobalKey.new) : ValueKey(s.id),
                  child: _ShiftCard(key: Key('my-shift-${s.id}'), shift: s),
                ),
              if (kinds != null) ...[
                const SizedBox(height: 12),
                SectionTitle(l.pushKindsTitle),
                Card(
                  child: Column(
                    children: [
                      SwitchListTile(
                        key: const Key('push-reminder'),
                        title: Text(l.pushKindReminder),
                        value: kinds.shiftReminder,
                        onChanged: (v) => _set(shiftReminder: v),
                      ),
                      SwitchListTile(
                        key: const Key('push-plan'),
                        title: Text(l.pushKindPlan),
                        value: kinds.planChanges,
                        onChanged: (v) => _set(planChanges: v),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
                  child: Text(l.pushKindsHint, style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: context.brand.textMuted)),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// One day's shift: what happened to it, the day, the hours and the bus.
class _ShiftCard extends StatelessWidget {
  const _ShiftCard({super.key, required this.shift});

  final UpcomingShift shift;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final muted = context.brand.textMuted;
    String day(DateTime t) => DateFormat.MMMEd(Localizations.localeOf(context).toLanguageTag()).format(t);
    String hours(DateTime from, DateTime to) => '${clockTime(context, from)}–${clockTime(context, to)}';
    final c = shift.change;
    final before = [
      if (c != null && c.kind == PlanChangeKind.changed && c.startsAt != null && c.endsAt != null) ...[
        if (c.startsAt != shift.startsAt || c.endsAt != shift.endsAt)
          DateUtils.isSameDay(c.startsAt, shift.startsAt) ? hours(c.startsAt!, c.endsAt!) : '${day(c.startsAt!)} ${hours(c.startsAt!, c.endsAt!)}',
        if (c.vehicleName != shift.vehicleName) c.vehicleName ?? l.myShiftsNoBus,
      ],
    ];
    final note = shift.note?.trim() ?? '';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (c != null) ...[
              Tag(switch (c.kind) {
                PlanChangeKind.added => l.myShiftNew,
                PlanChangeKind.changed => l.myShiftChanged,
                PlanChangeKind.cancelled => l.myShiftCancelled,
              }),
              const SizedBox(height: 8),
            ],
            Text(day(shift.startsAt), style: theme.textTheme.titleMedium?.copyWith(color: shift.cancelled ? muted : null)),
            Text(hours(shift.startsAt, shift.endsAt), style: theme.textTheme.titleLarge?.copyWith(color: shift.cancelled ? muted : null)),
            Text(
              shift.vehicleName ?? l.myShiftsNoBus,
              style: theme.textTheme.bodyLarge?.copyWith(color: shift.cancelled || shift.vehicleName == null ? muted : null),
            ),
            if (before.isNotEmpty) Text(l.myShiftBefore(before.join(l.listComma)), style: theme.textTheme.bodyMedium?.copyWith(color: muted)),
            if (shift.cancelled) Text(l.myShiftCancelledHint, style: theme.textTheme.bodyMedium),
            if (note.isNotEmpty) Text(note, style: theme.textTheme.bodyMedium?.copyWith(color: muted)),
          ],
        ),
      ),
    );
  }
}
