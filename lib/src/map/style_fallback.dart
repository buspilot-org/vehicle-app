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
/// style has loaded, and without signal that may never happen. (On Android
/// a style that loads only at MapLibre's own second try is not reported
/// either; that counts as not loaded.)
class StyleFallback {
  StyleFallback(this.onChange);

  /// Called when [plain] changed.
  final void Function() onChange;

  /// How long the map's own style may take.
  static const patience = Duration(seconds: 8);

  /// The same when the last call to the engine failed: one kept on the phone
  /// loads well within this, and the map view is shown only for a while.
  static const patienceOffline = Duration(seconds: 2);

  /// On the plain style: the map's own one is tried again after this long
  /// with a connection, then after twice and four times as long. Each try
  /// leaves the map empty until a style loads, at most [patience].
  static const retryEvery = Duration(minutes: 2);

  bool plain = false;
  bool _offline = false;
  Timer? _timer;

  /// How often in a row the map's own style did not load.
  int _failures = 0;

  /// The map's own style has not loaded yet, nor been given up.
  bool _loading = false;

  /// The time for another try passed without signal: it comes with the signal.
  bool _due = false;

  /// The map's own style is to be shown (the first time, or another one for
  /// a new theme or language). Without signal the plain one stays.
  void wanted() {
    if (plain && _offline) return;
    _load();
  }

  void _load() {
    plain = false;
    _loading = true;
    _due = false;
    _wait(_offline ? patienceOffline : patience);
  }

  void _wait(Duration time) {
    _timer?.cancel();
    _timer = Timer(time, () {
      _loading = false;
      plain = true;
      _failures++;
      _retryLater();
      onChange();
    });
  }

  /// A style has loaded: the plain one ([wasPlain]) or the map's own. One
  /// that is no longer wanted says nothing.
  void loaded({required bool wasPlain}) {
    if (wasPlain || plain) return;
    _loading = false;
    _timer?.cancel();
    _failures = 0;
  }

  /// Whether the last call to the engine failed. Once it goes through again,
  /// the map's own style is tried at once; after another failure only now
  /// and then (a weak signal that comes and goes).
  void connection({required bool offline}) {
    final back = _offline && !offline;
    final gone = !_offline && offline;
    _offline = offline;
    if (gone && _loading) _wait(patienceOffline);
    if (back && plain && (_failures <= 1 || _due)) _tryAgain();
  }

  void _retryLater() {
    _timer?.cancel();
    _timer = Timer(retryEvery * (1 << (_failures - 1).clamp(0, 2)), () => _offline ? _due = true : _tryAgain());
  }

  void _tryAgain() {
    _load();
    onChange();
  }

  void dispose() => _timer?.cancel();
}
