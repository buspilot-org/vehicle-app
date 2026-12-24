import 'dart:async';
import 'dart:convert';

/// A map style without any map: one colour. The route line, the stops and
/// the bus are drawn on it as on the real map.
String plainMapStyle(String background) => jsonEncode({
  'version': 8,
  'sources': <String, Object?>{},
  'layers': [
    {
      'id': 'background',
      'type': 'background',
      'paint': {'background-color': background},
    },
  ],
});

/// Decides when the map view uses [plainMapStyle] (vehicle-app#186):
/// MapLibre draws nothing at all, not even our own line and stops, until a
/// style has loaded, and without signal that may never happen.
class StyleFallback {
  StyleFallback(this.onChange);

  /// Called when [plain] changed.
  final void Function() onChange;

  /// How long the map's own style may take.
  static const patience = Duration(seconds: 8);

  /// On the plain style although there is a connection (the map's host is
  /// slow or down): the map's own style is tried again this often.
  static const retryEvery = Duration(minutes: 2);

  bool plain = false;
  bool _offline = false;
  Timer? _timer;

  /// The map's own style is being loaded (the first time, or another one).
  void loading() {
    plain = false;
    _timer?.cancel();
    _timer = Timer(patience, () {
      plain = true;
      _retryLater();
      onChange();
    });
  }

  /// A style has loaded; [plain] says which.
  void loaded() {
    if (!plain) _timer?.cancel();
  }

  /// Whether the last call to the engine failed. Once it goes through again,
  /// the map's own style is tried at once.
  void connection({required bool offline}) {
    final back = _offline && !offline;
    _offline = offline;
    if (back && plain) _tryAgain();
  }

  void _retryLater() {
    _timer?.cancel();
    _timer = Timer(retryEvery, () => _offline ? _retryLater() : _tryAgain());
  }

  void _tryAgain() {
    loading();
    onChange();
  }

  void dispose() => _timer?.cancel();
}
