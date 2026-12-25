import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../ui/theme.dart';

/// The most photos one question takes, as on the server.
const maxPhotosPerItem = 3;

/// The answer to a photo question of a checklist (server#32): up to
/// [maxPhotosPerItem] photos, or for a [required] one "no photo this time".
/// A photo is asked for, never insisted on.
class ChecklistPhotoField extends StatelessWidget {
  const ChecklistPhotoField({
    super.key,
    required this.photos,
    required this.required,
    required this.none,
    required this.onNone,
    required this.onAdd,
    required this.onRemove,
    this.enabled = true,
  });

  final List<Uint8List> photos;

  /// False while the checklist is being sent: what is sent stays as it is.
  final bool enabled;
  final bool required;

  /// The person said that there is no photo this time.
  final bool none;
  final ValueChanged<bool> onNone;

  /// Null where no photo can be taken (a car screen has no camera).
  final VoidCallback? onAdd;
  final ValueChanged<int> onRemove;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final muted = Theme.of(context).textTheme.bodyMedium?.copyWith(color: context.brand.textMuted);
    if (onAdd == null) return Text(l.checklistPhotoNoCamera, style: muted);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (photos.isNotEmpty) ...[
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              for (final (i, p) in photos.indexed)
                Stack(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Image.memory(p, width: 120, height: 120, cacheWidth: 360, fit: BoxFit.cover, semanticLabel: l.photoNumber(i + 1)),
                    ),
                    Positioned(
                      top: 0,
                      right: 0,
                      child: IconButton.filledTonal(
                        tooltip: l.checklistPhotoRemove,
                        constraints: const BoxConstraints.tightFor(width: 48, height: 48),
                        onPressed: enabled ? () => onRemove(i) : null,
                        icon: const Icon(Icons.close),
                      ),
                    ),
                  ],
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(l.checklistPhotoSends, style: muted),
          const SizedBox(height: 12),
        ],
        if (photos.length < maxPhotosPerItem)
          OutlinedButton.icon(
            key: const Key('photo-take'),
            style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(tapTarget)),
            onPressed: enabled ? onAdd : null,
            icon: const Icon(Icons.photo_camera_outlined),
            label: Text(photos.isEmpty ? l.checklistPhotoTake : l.checklistPhotoTakeMore),
          ),
        if (required && photos.isEmpty) ...[
          const SizedBox(height: 12),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: ChoiceChip(key: const Key('photo-none'), label: Text(l.checklistPhotoNone), selected: none, onSelected: enabled ? onNone : null),
          ),
        ],
      ],
    );
  }
}
