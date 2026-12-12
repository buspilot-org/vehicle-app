import 'package:flutter/widgets.dart';

/// The map styles, as in the rider app (OpenMapTiles, vehicle-app#127).
const _buspilotMapStyle = 'https://buspilot.org/maps/styles/buspilot-{lang}.json';
const _buspilotMapStyleDark = 'https://buspilot.org/maps/styles/buspilot-{lang}-dark.json';

/// Development only: a MapLibre style URL instead (`{lang}` allowed), or
/// `none` for a build without the map view.
const _override = String.fromEnvironment('MAP_STYLE_OVERRIDE');
const _overrideDark = String.fromEnvironment('MAP_STYLE_OVERRIDE_DARK');

/// False: the build has no map view.
const mapsAvailable = _override != 'none';

/// The style for the language and brightness.
String mapStyleFor(String language, Brightness brightness) {
  final light = _override == '' ? _buspilotMapStyle : _override;
  final dark = _override == '' ? _buspilotMapStyleDark : (_overrideDark == '' ? light : _overrideDark);
  return (brightness == Brightness.dark ? dark : light).replaceAll('{lang}', language == 'ja' ? 'ja' : 'en');
}
