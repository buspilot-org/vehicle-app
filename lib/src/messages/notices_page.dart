import 'dart:async';

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../road/road_controller.dart';
import '../shift/shift_controller.dart';
import '../shift/shift_texts.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';
import 'crew_messages.dart';
import 'messages_models.dart';
import 'while_standing.dart';

/// "7:40", with the date on another day than [now].
String messageTime(BuildContext context, DateTime at, DateTime now) {
  final time = clockTime(context, at);
  if (DateUtils.isSameDay(at, now)) return time;
  return '${DateFormat.MMMEd(Localizations.localeOf(context).toLanguageTag()).format(at)} $time';
}

Future<void> openNotices(BuildContext context, ShiftController controller, {RoadController? road}) async {
  final messages = controller.messages;
  if (messages == null || !await standsStill(context, controller, road) || !context.mounted) return;
  await Navigator.of(context).push(
    MaterialPageRoute<void>(
      settings: const RouteSettings(name: noticesRoute),
      builder: (_) => WhileStanding(controller: controller, road: road, child: NoticesPage(messages: messages, now: () => controller.now)),
    ),
  );
}

const noticesRoute = 'office-notices';

/// The notices from the office (vehicle-app#213), new ones first. Opening
/// the page counts as reading them.
class NoticesPage extends StatefulWidget {
  const NoticesPage({super.key, required this.messages, required this.now});

  final CrewMessages messages;
  final DateTime Function() now;

  @override
  State<NoticesPage> createState() => _NoticesPageState();
}

class _NoticesPageState extends State<NoticesPage> {
  /// Marked "new" as long as the page is open, although they count as read.
  final Set<String> _new = {};

  @override
  void initState() {
    super.initState();
    widget.messages.addListener(_changed);
    unawaited(widget.messages.refresh());
    WidgetsBinding.instance.addPostFrameCallback((_) => _changed(opened: true));
  }

  @override
  void dispose() {
    widget.messages.removeListener(_changed);
    super.dispose();
  }

  void _changed({bool opened = false}) {
    if (!mounted) return;
    setState(() => _new.addAll([for (final n in widget.messages.notices) if (!n.read) n.id]));
    // Only what is on the screen, not behind another page or app.
    final state = WidgetsBinding.instance.lifecycleState;
    if (_new.isEmpty || (state != null && state != AppLifecycleState.resumed)) return;
    if (ModalRoute.of(context)?.isCurrent ?? true) unawaited(widget.messages.markRead(opened: opened));
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final m = widget.messages;
    final sorted = <CrewNotice>[
      ...m.notices.where((n) => _new.contains(n.id)),
      ...m.notices.where((n) => !_new.contains(n.id)),
    ];
    return Scaffold(
      appBar: AppBar(title: Text(l.noticesTitle)),
      body: RefreshIndicator(
        onRefresh: m.refresh,
        child: ListView(
          padding: pagePadding,
          children: [
            if (sorted.isEmpty && !m.loaded && !m.notLoaded)
              const Center(child: Padding(padding: EdgeInsets.all(32), child: CircularProgressIndicator()))
            else if (sorted.isEmpty)
              Notice(text: m.loaded ? l.noticesEmpty : l.noticesNotLoaded),
            for (final n in sorted)
              MessageCard(
                key: Key('notice-${n.id}'),
                body: n.body,
                at: messageTime(context, n.at, widget.now()),
                tags: [if (_new.contains(n.id)) l.noticeNew, if (n.forMe) l.noticeForYou],
              ),
          ],
        ),
      ),
    );
  }
}

/// One message: its tags and time, then the text.
class MessageCard extends StatelessWidget {
  const MessageCard({super.key, required this.body, required this.at, this.tags = const []});

  final String body;
  final String at;
  final List<String> tags;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 12,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                for (final t in tags) Tag(t),
                Text(at, style: theme.textTheme.bodyMedium?.copyWith(color: context.brand.textMuted)),
              ],
            ),
            const SizedBox(height: 8),
            Text(body, style: theme.textTheme.bodyLarge),
          ],
        ),
      ),
    );
  }
}
