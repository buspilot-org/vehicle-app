import 'package:flutter/foundation.dart' show LicenseEntryWithLineBreaks, LicenseRegistry;
import 'package:flutter/services.dart' show rootBundle;
import 'package:material_ui/material_ui.dart';

import 'src/app_home.dart';
import 'src/l10n/l10n.dart';

import 'src/tracking/tracking_controller.dart';
import 'src/ui/splash.dart';
import 'src/ui/theme.dart';
import 'src/ui/theme_choice.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // The bundled brand font's licence, shown on the licence screen.
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(['M PLUS Rounded 1c'], await rootBundle.loadString('assets/fonts/OFL.txt'));
  });
  initTrackingCommunication();
  // Read before the first frame, so a chosen theme does not flash.
  final theme = ThemeController();
  await theme.load();
  runApp(BuspilotVehicleApp(trackingController: TrackingController(), theme: theme, splash: true));
}

class BuspilotVehicleApp extends StatefulWidget {
  const BuspilotVehicleApp({super.key, required this.trackingController, required this.theme, this.splash = false});

  final TrackingController trackingController;

  /// Screen colours chosen in settings: Auto (the phone's), Light or Dark.
  final ThemeController theme;

  /// Show the short symbol animation over the app (cold start only).
  final bool splash;

  @override
  State<BuspilotVehicleApp> createState() => _BuspilotVehicleAppState();
}

class _BuspilotVehicleAppState extends State<BuspilotVehicleApp> {
  late bool _splash = widget.splash;

  /// The first screen after loading is ready (the splash may end).
  bool _loaded = false;

  @override
  Widget build(BuildContext context) {
    return ThemeScope(
      controller: widget.theme,
      child: ListenableBuilder(listenable: widget.theme, builder: (context, _) => _app()),
    );
  }

  Widget _app() {
    return MaterialApp(
      onGenerateTitle: (c) => c.l10n.appTitle,
      // Auto follows the phone; settings can fix it to light or dark.
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      themeMode: widget.theme.mode,
      // Follows the phone language; English for languages without texts.
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: appLocalizationsDelegates,
      // All preferred locales, as appL10n() for the background texts.
      localeListResolutionCallback: (locales, _) => resolveAppLocales(locales),
      builder: (context, child) => Stack(
        fit: StackFit.expand,
        children: [
          // Screen readers see only the splash while it shows.
          if (child != null) ExcludeSemantics(excluding: _splash, child: child),
          if (_splash) SplashOverlay(ready: _loaded, onDone: () => setState(() => _splash = false)),
        ],
      ),
      home: AppHome(
        trackingController: widget.trackingController,
        onLoaded: () {
          if (!_loaded && mounted) setState(() => _loaded = true);
        },
      ),
    );
  }
}
