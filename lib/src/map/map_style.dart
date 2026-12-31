import 'package:flutter/widgets.dart';

/// The driving map of Karida Maps, by day and at night (vehicle-app#263). The
/// website sends these addresses on to it, so the source can change without an
/// app update. The rider app keeps the quieter map, `buspilot-{lang}.json`.
const _driveMapStyle = 'https://buspilot.org/maps/styles/drive-{lang}.json';
const _driveMapStyleDark = 'https://buspilot.org/maps/styles/drive-{lang}-dark.json';

/// Development only: a MapLibre style URL instead (`{lang}` allowed), or
/// `none` for a build without the map view.
const _override = String.fromEnvironment('MAP_STYLE_OVERRIDE');
const _overrideDark = String.fromEnvironment('MAP_STYLE_OVERRIDE_DARK');

/// False: the build has no map view.
const mapsAvailable = _override != 'none';

/// The style for the language and brightness.
String mapStyleFor(String language, Brightness brightness) {
  final light = _override == '' ? _driveMapStyle : _override;
  final dark = _override == '' ? _driveMapStyleDark : (_overrideDark == '' ? light : _overrideDark);
  return (brightness == Brightness.dark ? dark : light).replaceAll('{lang}', language == 'ja' ? 'ja' : 'en');
}
