import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

/// Crew's release notes on the website (vehicle-app#104, website#66), in
/// the app's language: Japanese, else English.
Uri whatsNewUri(Locale locale) =>
    Uri.parse(locale.languageCode == 'ja' ? 'https://buspilot.org/updates/crew' : 'https://buspilot.org/en/updates/crew');

/// Opens [uri] in the browser; false if it did not open.
Future<bool> openWebPage(Uri uri) async {
  try {
    return await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {
    return false;
  }
}
