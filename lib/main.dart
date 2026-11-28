import 'package:flutter/foundation.dart' show LicenseEntryWithLineBreaks, LicenseRegistry;
import 'package:flutter/services.dart' show rootBundle;
import 'package:material_ui/material_ui.dart';

import 'src/l10n/l10n.dart';

import 'src/tracking/tracking_controller.dart';
import 'src/tracking/tracking_screen.dart';
import 'src/ui/theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // The bundled brand font's licence, shown on the licence screen.
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(['M PLUS Rounded 1c'], await rootBundle.loadString('assets/fonts/OFL.txt'));
  });
  initTrackingCommunication();
  runApp(BuspilotVehicleApp(trackingController: TrackingController()));
}

class BuspilotVehicleApp extends StatelessWidget {
  const BuspilotVehicleApp({super.key, required this.trackingController});

  final TrackingController trackingController;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      onGenerateTitle: (c) => c.l10n.appTitle,
      // Light only, as before: every bus phone looks the same, whatever its
      // system setting.
      theme: buildTheme(Brightness.light),
      // Follows the phone language; English for languages without texts.
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: appLocalizationsDelegates,
      // All preferred locales, as appL10n() for the background texts.
      localeListResolutionCallback: (locales, _) => resolveAppLocales(locales),
      home: TrackingScreen(controller: trackingController),
    );
  }
}
