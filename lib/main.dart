import 'dart:async' show unawaited;

import 'package:flutter/foundation.dart' show LicenseEntryWithLineBreaks, LicenseRegistry;
import 'package:flutter/services.dart' show rootBundle;
import 'package:material_ui/material_ui.dart';

import 'src/app_home.dart';
import 'src/app_session.dart';
import 'src/car/car_screen.dart';
import 'src/device/ios_window.dart';
import 'src/l10n/l10n.dart';

import 'src/tracking/tracking_controller.dart';
import 'src/ui/splash.dart';
import 'src/map/map_theme.dart';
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
    // The car screen's map and KUKSA client (vehicle-app#151, #153): its licence file is at the
    // repository's root, outside the package, so Flutter does not find it.
    yield const LicenseEntryWithLineBreaks(['maplibre_ivi', 'maplibre_ivi_vehicle'], _maplibreIviNotice);
  });
  // The foreground service exists only on phones (vehicle-app#150).
  if (!carScreen) initTrackingCommunication();
  // Not from a widget: the car's screen may start the app with the phone's
  // off (vehicle-app#254).
  final session = AppSession(trackingController: TrackingController());
  unawaited(session.load());
  // The splash's wordmark decodes while the theme is read.
  prepareSplash();
  // Read before the first frame, so a chosen theme does not flash and the
  // Japanese texts are there at once.
  final theme = ThemeController();
  await Future.wait([theme.load(), session.mapTheme.load(), loadJaPhrases()]);
  runApp(BuspilotVehicleApp(session: session, theme: theme, splash: true));
}

const _budouxNotice =
    'Japanese line breaks use the BudouX model (lib/models/ja.json of the budoux_dart package), '
    'from google/budoux. Copyright 2021 Google LLC. Licensed under the Apache License, Version 2.0: '
    'https://www.apache.org/licenses/LICENSE-2.0';

const _maplibreIviNotice = '''BSD 2-Clause License

Copyright (c) 2026, the maplibre-ivi contributors

Redistribution and use in source and binary forms, with or without
modification, are permitted provided that the following conditions are met:

1. Redistributions of source code must retain the above copyright notice, this
   list of conditions and the following disclaimer.

2. Redistributions in binary form must reproduce the above copyright notice,
   this list of conditions and the following disclaimer in the documentation
   and/or other materials provided with the distribution.

THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS"
AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE
IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE ARE
DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT HOLDER OR CONTRIBUTORS BE LIABLE
FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL
DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR
SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER
CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY,
OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE
OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.''';

class BuspilotVehicleApp extends StatefulWidget {
  const BuspilotVehicleApp({super.key, required this.session, required this.theme, this.splash = false});

  final AppSession session;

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
      child: MapThemeScope(
        controller: widget.session.mapTheme,
        child: ListenableBuilder(listenable: widget.theme, builder: (context, _) => _app()),
      ),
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
          SplashFrame(
            splash: _splash,
            ready: _loaded,
            onDone: () => setState(() => _splash = false),
            child: child == null ? null : BelowWindowButtons(child: child),
          ),
      home: AppHome(
        session: widget.session,
        onLoaded: () {
          if (!_loaded && mounted) setState(() => _loaded = true);
        },
      ),
    );
  }
}
