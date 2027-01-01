import 'package:flutter/widgets.dart';

import 'map_theme.dart';

/// The maps on the website, by day and at night. `drive` is the driving map of
/// Karida Maps (vehicle-app#263), `drive-golden` the same in warm colours
/// (vehicle-app#266): the website sends these addresses on to it, so the source
/// can change without an app update. `buspilot` is the rider app's quieter map.
const _style = 'https://buspilot.org/maps/styles/{theme}-{lang}.json';
const _styleDark = 'https://buspilot.org/maps/styles/{theme}-{lang}-dark.json';

/// Development only: a MapLibre style URL instead (`{lang}` and `{theme}`
/// allowed), or `none` for a build without the map view.
const _override = String.fromEnvironment('MAP_STYLE_OVERRIDE');
const _overrideDark = String.fromEnvironment('MAP_STYLE_OVERRIDE_DARK');

/// False: the build has no map view.
const mapsAvailable = _override != 'none';

/// The style for the language, brightness and the driver's choice.
String mapStyleFor(String language, Brightness brightness, [MapTheme theme = MapTheme.standard]) {
  final light = _override == '' ? _style : _override;
  final dark = _override == '' ? _styleDark : (_overrideDark == '' ? light : _overrideDark);
  return (brightness == Brightness.dark ? dark : light).replaceAll('{lang}', language == 'ja' ? 'ja' : 'en').replaceAll('{theme}', theme.style);
}
