import 'dart:async';

import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../l10n/l10n.dart';

/// The look of the map (vehicle-app#266), each with a light and a dark
/// version: on phones, tablets and the car's screen alike.
enum MapTheme {
  /// Karida's driving map in its own colours.
  standard('drive'),

  /// The same map in warm colours.
  goldenHour('drive-golden'),

  /// The rider app's map: softer, without 3D buildings.
  quiet('buspilot');

  const MapTheme(this.style);

  /// The first part of its styles' names on the website.
  final String style;
}

/// The driver's choice of [MapTheme], kept on this device only.
class MapThemeController extends ValueNotifier<MapTheme> {
  MapThemeController() : super(MapTheme.standard);

  static const _key = 'ui.map-theme';
  bool _chosen = false;

  /// Reads the stored choice; without one, or if it cannot be read, the
  /// standard map stays.
  Future<void> load() async {
    try {
      final stored = await SharedPreferencesAsync().getString(_key).timeout(const Duration(seconds: 2));
      final theme = MapTheme.values.where((t) => t.name == stored).firstOrNull;
      if (theme != null && !_chosen) value = theme;
    } catch (e) {
      debugPrint('Map theme not read: $e');
    }
  }

  /// Applies at once; if it cannot be stored, it holds until the app restarts.
  Future<void> choose(MapTheme theme) async {
    _chosen = true;
    value = theme;
    try {
      await SharedPreferencesAsync().setString(_key, theme.name);
    } catch (e) {
      debugPrint('Map theme not stored: $e');
    }
  }
}

/// Gives the screens below the app's [MapThemeController].
class MapThemeScope extends InheritedNotifier<MapThemeController> {
  const MapThemeScope({super.key, required MapThemeController controller, required super.child}) : super(notifier: controller);

  static MapThemeController? maybeOf(BuildContext context) => context.dependOnInheritedWidgetOfExactType<MapThemeScope>()?.notifier;

  /// The theme to draw the map in here; it is drawn anew when that changes.
  static MapTheme of(BuildContext context) => maybeOf(context)?.value ?? MapTheme.standard;
}

/// The choice on the settings screen, applied at once. Shows nothing without
/// a [MapThemeScope].
class MapThemePicker extends StatelessWidget {
  const MapThemePicker({super.key});

  /// Only these phones show Crew on a car's screen.
  static bool get _android => defaultTargetPlatform == TargetPlatform.android;

  @override
  Widget build(BuildContext context) {
    final controller = MapThemeScope.maybeOf(context);
    if (controller == null) return const SizedBox.shrink();
    final l = context.l10n;
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Read once, as the label of the buttons below.
        ExcludeSemantics(child: Text(l.settingsMapTheme, style: theme.textTheme.titleMedium)),
        const SizedBox(height: 8),
        Semantics(
          container: true,
          label: l.settingsMapTheme,
          child: SegmentedButton<MapTheme>(
            key: const Key('map-theme-choice'),
            showSelectedIcon: false,
            segments: [
              ButtonSegment(value: MapTheme.standard, label: Text(l.mapThemeStandard, textAlign: TextAlign.center)),
              ButtonSegment(value: MapTheme.goldenHour, label: Text(l.mapThemeGoldenHour, textAlign: TextAlign.center)),
              ButtonSegment(value: MapTheme.quiet, label: Text(l.mapThemeQuiet, textAlign: TextAlign.center)),
            ],
            selected: {controller.value},
            onSelectionChanged: (s) => unawaited(controller.choose(s.single)),
          ),
        ),
        const SizedBox(height: 4),
        Text([l.mapThemeHint, if (_android) l.mapThemeCarHint].join(l.localeName == 'ja' ? '' : ' '), style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
        const SizedBox(height: 24),
      ],
    );
  }
}

/// The same choice from the menu, on a bus's own screen: it has no settings.
Future<void> showMapThemeSheet(BuildContext context) => showModalBottomSheet<void>(
  context: context,
  showDragHandle: true,
  isScrollControlled: true,
  builder: (_) => const SafeArea(
    child: SingleChildScrollView(padding: EdgeInsets.symmetric(horizontal: 16), child: MapThemePicker()),
  ),
);
