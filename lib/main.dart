import 'package:flutter/foundation.dart' show LicenseEntryWithLineBreaks, LicenseRegistry;
import 'package:flutter/services.dart' show rootBundle;
import 'package:material_ui/material_ui.dart';

import 'src/app_home.dart';
import 'src/l10n/l10n.dart';

import 'src/tracking/tracking_controller.dart';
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
  runApp(BuspilotVehicleApp(trackingController: TrackingController(), theme: theme));
}

class BuspilotVehicleApp extends StatelessWidget {
  const BuspilotVehicleApp({super.key, required this.trackingController, required this.theme});

  final TrackingController trackingController;

  /// Screen colours chosen in settings: Auto (the phone's), Light or Dark.
  final ThemeController theme;

  @override
  Widget build(BuildContext context) {
    return ThemeScope(
      controller: theme,
      child: ListenableBuilder(
        listenable: theme,
        builder: (context, _) => _app(),
      ),
    );
  }

  Widget _app() {
    return MaterialApp(
      onGenerateTitle: (c) => c.l10n.appTitle,
      // Auto follows the phone; settings can fix it to light or dark.
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      themeMode: theme.mode,
      // Follows the phone language; English for languages without texts.
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: appLocalizationsDelegates,
      // All preferred locales, as appL10n() for the background texts.
      localeListResolutionCallback: (locales, _) => resolveAppLocales(locales),
      home: AppHome(trackingController: trackingController),
    );
  }
}
