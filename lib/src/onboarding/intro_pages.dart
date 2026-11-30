import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';

/// Where the person is in the guided first start: a row of small dots
/// (spoken as "Step 2 of 5").
class StepDots extends StatelessWidget {
  const StepDots({super.key, required this.index, required this.count});

  final int index;
  final int count;

  @override
  Widget build(BuildContext context) {
    final bp = context.brand;
    return Semantics(
      label: context.l10n.introStepOf(index + 1, count),
      child: ExcludeSemantics(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < count; i++)
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                margin: const EdgeInsets.only(right: 6),
                width: i == index ? 22 : 8,
                height: 8,
                decoration: BoxDecoration(
                  color: i <= index ? bp.primary : bp.border,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// One screen of the guided first start: a picture, a title, a few calm
/// sentences, one clear button, and maybe a quieter second choice below.
class IntroPage extends StatelessWidget {
  const IntroPage({
    super.key,
    required this.title,
    this.icon,
    this.picture,
    this.body,
    this.content = const [],
    required this.action,
    required this.onAction,
    this.secondary,
    this.onSecondary,
    this.step,
    this.steps,
    this.onBack,
    this.centered = false,
  });

  final String title;
  final IconData? icon;

  /// Instead of [icon] (the brand symbol on the welcome page).
  final Widget? picture;
  final String? body;
  final List<Widget> content;
  final String action;
  final VoidCallback? onAction;
  final String? secondary;
  final VoidCallback? onSecondary;

  /// Position for the dots; none without [steps].
  final int? step;
  final int? steps;
  final VoidCallback? onBack;

  /// Centres the content in the free space (the welcome page, which has
  /// little text and would otherwise leave the screen half empty).
  final bool centered;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final align = centered ? TextAlign.center : null;
    final children = [
      Align(
        alignment: centered ? Alignment.center : AlignmentDirectional.centerStart,
        child: picture ?? TintIcon(icon ?? Icons.info_outline, size: 72),
      ),
      SizedBox(height: centered ? 32 : 20),
      Semantics(header: true, child: Text(title, style: text.headlineSmall, textAlign: align)),
      if (body != null) ...[
        const SizedBox(height: 12),
        Text(body!, style: text.bodyLarge, textAlign: align),
      ],
      ...content,
    ];
    const padding = EdgeInsets.fromLTRB(24, 8, 24, 24);
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        leading: onBack == null ? null : BackButton(onPressed: onBack),
        // No dots for a single page.
        title: steps == null || steps! < 2 ? null : StepDots(index: step ?? 0, count: steps!),
      ),
      // The buttons stay at the bottom, where the thumb is.
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FilledButton(key: const Key('intro-action'), onPressed: onAction, child: Text(action)),
              if (secondary != null) ...[
                const SizedBox(height: 4),
                TextButton(key: const Key('intro-secondary'), onPressed: onSecondary, child: Text(secondary!)),
              ],
            ],
          ),
        ),
      ),
      body: !centered
          ? ListView(padding: padding, children: children)
          // Still scrolls with large text on a small phone.
          : LayoutBuilder(
              builder: (context, box) => SingleChildScrollView(
                padding: padding,
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: math.max(0, box.maxHeight - padding.vertical)),
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
                ),
              ),
            ),
    );
  }
}

/// A line with an icon in front, for short lists on intro pages.
class IntroPoint extends StatelessWidget {
  const IntroPoint(this.icon, this.text, {super.key, this.number});

  final IconData icon;
  final String text;

  /// Shown as a small number badge (the steps of a normal morning).
  final int? number;

  @override
  Widget build(BuildContext context) {
    final bp = context.brand;
    final badge = number == null
        ? null
        : Positioned(
            left: 0,
            top: 0,
            child: Container(
              width: 22,
              height: 22,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: bp.primary, shape: BoxShape.circle),
              child: Text('$number', style: Theme.of(context).textTheme.labelMedium?.copyWith(color: bp.onPrimary)),
            ),
          );
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Row(
        children: [
          SizedBox(
            width: 60,
            height: 56,
            child: Stack(
              children: [
                Positioned(right: 0, bottom: 0, child: TintIcon(icon, size: 52)),
                ?badge,
              ],
            ),
          ),
          const SizedBox(width: 14),
          Expanded(child: Text(text, style: Theme.of(context).textTheme.bodyLarge)),
        ],
      ),
    );
  }
}

/// Space below lists on intro pages, above the bottom buttons.
const introGap = SizedBox(height: tapTarget / 2);
