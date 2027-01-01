import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Whether Crew runs on an iPhone or iPad (trial, vehicle-app#297).
///
/// There is no background service of our own there: iOS keeps the whole app
/// running while it receives positions, and suspends it otherwise.
bool get onIphone => defaultTargetPlatform == TargetPlatform.iOS;

/// What iOS lets Crew know about the location (`AppDelegate.swift`).
class IphoneLocation {
  const IphoneLocation({required this.allowed, required this.precise, this.alwaysAsked = false});

  /// "While using the app" or "always".
  final bool allowed;

  /// Off: iOS gives places that can be kilometres away.
  final bool precise;

  /// iOS was asked for "always" before, and asks only once.
  final bool alwaysAsked;

  /// Good enough to show riders where the bus is.
  bool get usable => allowed && precise;

  static const _channel = MethodChannel('org.buspilot.vehicle/device');

  static Future<IphoneLocation> read() async {
    final m = await _channel.invokeMapMethod<Object?, Object?>('locationAccess');
    return IphoneLocation(allowed: m?['allowed'] == true, precise: m?['precise'] == true, alwaysAsked: m?['alwaysAsked'] == true);
  }

  /// Asks for "always". Returns at once: iOS may show nothing (it asks only
  /// once, and not after "allow once"). The screens look again when the app is
  /// back in front.
  static Future<void> askAlways() => _channel.invokeMethod<void>('askLocationAlways');
}
