import 'package:flutter/foundation.dart' show LicenseEntryWithLineBreaks, LicenseRegistry;
import 'package:flutter/services.dart' show rootBundle;
import 'package:material_ui/material_ui.dart';

import 'src/app_home.dart';
import 'src/car/car_screen.dart';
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
    // The phrase model for Japanese line breaks (budoux_dart's own licence
    // file is the unfilled Apache template).
    yield const LicenseEntryWithLineBreaks(['budoux_dart'], _budouxNotice);
  });
  // The foreground service exists only on phones (vehicle-app#150).
  if (!carScreen) initTrackingCommunication();
  // The splash's wordmark decodes while the theme is read.
  prepareSplash();
  // Read before the first frame, so a chosen theme does not flash and the
  // Japanese texts are there at once.
  final theme = ThemeController();
  await Future.wait([theme.load(), loadJaPhrases()]);
  runApp(BuspilotVehicleApp(trackingController: TrackingController(), theme: theme, splash: true));
}

const _budouxNotice =
    'Japanese line breaks use the BudouX model (lib/models/ja.json of the budoux_dart package), '
    'from google/budoux. Copyright 2021 Google LLC. Licensed under the Apache License, Version 2.0: '
    'https://www.apache.org/licenses/LICENSE-2.0';

class BuspilotVehicleApp extends StatefulWidget {
  const BuspilotVehicleApp({super.key, required this.trackingController, required this.theme, this.splash = false});

  final TrackingController trackingController;

  /// Screen colours chosen in settings: Auto (the phone's), Light or Dark.
  final ThemeController theme;

  /// Show the splash over the app (cold start only): the symbol loops until
  /// the first screen has loaded.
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
      builder: (context, child) =>
          SplashFrame(splash: _splash, ready: _loaded, onDone: () => setState(() => _splash = false), child: child),
      home: AppHome(
        trackingController: widget.trackingController,
        onLoaded: () {
          if (!_loaded && mounted) setState(() => _loaded = true);
        },
      ),
    );
  }
}
