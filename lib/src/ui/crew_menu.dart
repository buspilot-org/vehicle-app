import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// One entry of the ⋮ menu (vehicle-app#86): an icon so it is recognised
/// at a glance, always next to its plain-words label, never instead of it.
class CrewMenuEntry<T> {
  const CrewMenuEntry({required this.value, required this.icon, required this.label, this.checked});

  final T value;
  final IconData icon;
  final String label;

  /// For an entry that switches something on or off (the shared phone):
  /// shown as a check box at the end of the line. Null for a normal entry.
  final bool? checked;
}

/// The menu's entries, group by group, with a divider between groups.
/// Empty groups are left out, so no divider stands alone.
List<PopupMenuEntry<T>> crewMenuItems<T>(List<List<CrewMenuEntry<T>>> groups) {
  final items = <PopupMenuEntry<T>>[];
  for (final group in groups.where((g) => g.isNotEmpty)) {
    if (items.isNotEmpty) items.add(const PopupMenuDivider(height: 17));
    items.addAll(group.map((e) => PopupMenuItem<T>(value: e.value, height: tapTarget, child: CrewMenuRow(entry: e))));
  }
  return items;
}

/// The line of one entry: icon, label, and for an on/off entry a check box
/// at the end (vehicle-app#80: lined up with the other entries).
class CrewMenuRow extends StatelessWidget {
  const CrewMenuRow({super.key, required this.entry});

  final CrewMenuEntry<Object?> entry;

  @override
  Widget build(BuildContext context) {
    final bp = context.brand;
    final checked = entry.checked;
    final row = Row(
      children: [
        Icon(entry.icon, color: bp.primary, size: 24),
        const SizedBox(width: 16),
        Expanded(child: Text(entry.label)),
        if (checked != null) ...[
          const SizedBox(width: 16),
          Icon(checked ? Icons.check_box : Icons.check_box_outline_blank, color: checked ? bp.primary : bp.textMuted, size: 24),
        ],
      ],
    );
    // Screen readers say whether the on/off entry is on.
    return checked == null ? row : Semantics(checked: checked, child: row);
  }
}
