import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import 'theme.dart';

/// The Arrival symbol (brand logo) from assets/brand/.
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 28});

  final double size;

  @override
  Widget build(BuildContext context) =>
      Image.asset('assets/brand/symbol.png', width: size, height: size, excludeFromSemantics: true);
}

/// App bar title with the symbol in front, as in the rider app. For the
/// main screens; pushed screens (with a back arrow) show the title alone.
class BrandTitle extends StatelessWidget {
  const BrandTitle(this.title, {super.key});

  final String title;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      const BrandMark(),
      const SizedBox(width: 12),
      Flexible(child: Text(title, overflow: TextOverflow.ellipsis)),
    ],
  );
}

/// A heading above a group of cards, in the brand colour.
class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.padding = const EdgeInsets.fromLTRB(20, 20, 20, 6)});

  final String text;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => Padding(
    padding: padding,
    child: Semantics(
      header: true,
      child: Text(text, style: Theme.of(context).textTheme.titleMedium?.copyWith(color: context.brand.primaryStrong)),
    ),
  );
}

/// How a [Notice] looks. There is no alarm style: problems are shown calmly,
/// in soft amber, and always say what to do (the no-stress rule).
enum NoticeTone {
  /// Information (asagi tint).
  info,

  /// Everything works (green tint).
  ok,

  /// Needs attention, not urgent (soft amber tint).
  attention,
}

/// A tinted panel with an icon, a text and at most one action, shown as a
/// full-width button below the text so that it is easy to hit.
class Notice extends StatelessWidget {
  const Notice({
    super.key,
    required this.text,
    this.tone = NoticeTone.info,
    this.icon,
    this.action,
    this.onAction,
    this.onDismiss,
    this.dismissTooltip,
    this.margin = const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
  });

  final String text;
  final NoticeTone tone;
  final IconData? icon;
  final String? action;
  final VoidCallback? onAction;
  final VoidCallback? onDismiss;
  final String? dismissTooltip;
  final EdgeInsetsGeometry margin;

  @override
  Widget build(BuildContext context) {
    final bp = context.brand;
    final (bg, fg, defaultIcon) = switch (tone) {
      NoticeTone.info => (bp.primaryTint, bp.onPrimaryTint, Icons.info_outline),
      NoticeTone.ok => (bp.onTimeTint, bp.onTimeText, Icons.check_circle_outline),
      NoticeTone.attention => (bp.arrivingTint, bp.arrivingText, Icons.error_outline),
    };
    final textStyle = Theme.of(context).textTheme.bodyLarge?.copyWith(color: bp.text);
    return Padding(
      padding: margin,
      child: DecoratedBox(
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(cardRadius)),
        child: Padding(
          padding: EdgeInsets.fromLTRB(16, 14, onDismiss == null ? 16 : 4, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(padding: const EdgeInsets.only(top: 2), child: Icon(icon ?? defaultIcon, color: fg, size: 24)),
                  const SizedBox(width: 12),
                  Expanded(child: Text(text, style: textStyle)),
                  if (onDismiss != null)
                    IconButton(
                      tooltip: dismissTooltip,
                      icon: Icon(Icons.close, color: fg),
                      constraints: const BoxConstraints.tightFor(width: 48, height: 48),
                      padding: EdgeInsets.zero,
                      onPressed: onDismiss,
                    ),
                ],
              ),
              if (action != null) ...[
                const SizedBox(height: 12),
                Padding(
                  padding: EdgeInsets.only(right: onDismiss == null ? 0 : 12),
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: bp.surface,
                      foregroundColor: bp.primaryStrong,
                      side: BorderSide(color: bp.primary, width: 1.5),
                    ),
                    onPressed: onAction,
                    child: Text(action!),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// An icon in a round asagi tint, in front of list rows (vehicles, steps).
class TintIcon extends StatelessWidget {
  const TintIcon(this.icon, {super.key, this.size = 44});

  final IconData icon;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(color: context.brand.primaryTint, shape: BoxShape.circle),
    child: Icon(icon, color: context.brand.onPrimaryTint, size: size * 0.55),
  );
}

/// A small label on a tint ("Driver", "Today's plan", "Last time").
class Tag extends StatelessWidget {
  const Tag(this.text, {super.key, this.icon});

  final String text;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final fg = context.brand.onPrimaryTint;
    return Align(
      alignment: AlignmentDirectional.centerStart,
      widthFactor: 1,
      child: DecoratedBox(
        decoration: BoxDecoration(color: context.brand.primaryTint, borderRadius: BorderRadius.circular(8)),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[Icon(icon, size: 16, color: fg), const SizedBox(width: 4)],
              Text(text, style: Theme.of(context).textTheme.labelLarge?.copyWith(color: fg)),
            ],
          ),
        ),
      ),
    );
  }
}

/// The bus in a round asagi tint. A vehicle with its own tracker gets a
/// small badge (an antenna) at the bottom right, with a spoken label; the
/// plain-words explanation is on the shift screen, not in every row.
class VehicleAvatar extends StatelessWidget {
  const VehicleAvatar({super.key, this.ownTracker = false, this.size = 44});

  final bool ownTracker;
  final double size;

  @override
  Widget build(BuildContext context) {
    final bp = context.brand;
    final avatar = TintIcon(Icons.directions_bus, size: size);
    // The same box with and without the badge, so that names line up.
    if (!ownTracker) return SizedBox(width: size + 4, height: size + 4, child: Align(alignment: Alignment.topLeft, child: avatar));
    final badge = size * 0.5;
    return Semantics(
      label: context.l10n.vehicleHasTracker,
      child: SizedBox(
        width: size + 4,
        height: size + 4,
        child: Stack(
          children: [
            avatar,
            Positioned(
              right: 0,
              bottom: 0,
              child: Container(
                width: badge,
                height: badge,
                decoration: BoxDecoration(
                  color: bp.surface,
                  shape: BoxShape.circle,
                  border: Border.all(color: bp.primary, width: 1.5),
                ),
                child: Icon(Icons.cell_tower, size: badge * 0.65, color: bp.primary),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Page padding for scrolling screens, with room below the last button.
const pagePadding = EdgeInsets.only(top: 8, bottom: 32);
