import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../l10n/l10n.dart';

/// Screen colours: Auto (follows the phone), Light or Dark. Remembered on
/// this phone only (app-private shared_preferences); nothing is sent.
class ThemeController extends ChangeNotifier {
  ThemeController([SharedPreferencesAsync? prefs]) : _prefs = prefs ?? SharedPreferencesAsync();

  final SharedPreferencesAsync _prefs;

  static const _key = 'ui.theme';

  ThemeMode _mode = ThemeMode.system;
  ThemeMode get mode => _mode;

  /// Reads the stored choice; anything unknown, or storage that cannot be
  /// read (in time), counts as Auto: the app must start whatever happens.
  Future<void> load() async {
    String? stored;
    try {
      stored = await _prefs.getString(_key).timeout(const Duration(seconds: 2));
    } catch (e) {
      debugPrint('Screen colours not read: $e');
    }
    _mode = switch (stored) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
    notifyListeners();
  }

  /// Applies [mode] at once; if it cannot be stored, it still applies until
  /// the app restarts.
  Future<void> set(ThemeMode mode) async {
    if (mode == _mode) return;
    _mode = mode;
    notifyListeners();
    try {
      switch (mode) {
        case ThemeMode.light:
          await _prefs.setString(_key, 'light');
        case ThemeMode.dark:
          await _prefs.setString(_key, 'dark');
        case ThemeMode.system:
          await _prefs.remove(_key);
      }
    } catch (e) {
      debugPrint('Screen colours not stored: $e');
    }
  }
}

/// Gives the screens below the app's [ThemeController].
class ThemeScope extends InheritedNotifier<ThemeController> {
  const ThemeScope({super.key, required ThemeController controller, required super.child}) : super(notifier: controller);

  static ThemeController? maybeOf(BuildContext context) => context.dependOnInheritedWidgetOfExactType<ThemeScope>()?.notifier;
}

/// The choice on the settings screen: 自動 / ライト / ダーク, the same three
/// labels as in the rider app, Office and the website. Applied at once (not
/// part of the settings form's Save). Shows nothing without a [ThemeScope].
class ThemeChoice extends StatelessWidget {
  const ThemeChoice({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = ThemeScope.maybeOf(context);
    if (controller == null) return const SizedBox.shrink();
    final l = context.l10n;
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Read once, as the label of the buttons below.
        ExcludeSemantics(child: Text(l.settingsTheme, style: theme.textTheme.titleMedium)),
        const SizedBox(height: 8),
        // Screen readers say what the three buttons choose.
        Semantics(
          container: true,
          label: l.settingsTheme,
          child: SegmentedButton<ThemeMode>(
            key: const Key('theme-choice'),
            showSelectedIcon: false,
            segments: [
              ButtonSegment(
                value: ThemeMode.system,
                label: Text(l.themeAuto, key: const Key('theme-system')),
              ),
              ButtonSegment(
                value: ThemeMode.light,
                label: Text(l.themeLight, key: const Key('theme-light')),
              ),
              ButtonSegment(
                value: ThemeMode.dark,
                label: Text(l.themeDark, key: const Key('theme-dark')),
              ),
            ],
            selected: {controller.mode},
            onSelectionChanged: (s) => unawaited(controller.set(s.single)),
          ),
        ),
        const SizedBox(height: 4),
        Text(l.themeAutoHint, style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
        const SizedBox(height: 24),
      ],
    );
  }
}
