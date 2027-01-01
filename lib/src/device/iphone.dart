import 'package:flutter/foundation.dart';

/// Whether Crew runs on an iPhone (trial, vehicle-app#297).
///
/// There is no background service of our own there: iOS keeps the whole app
/// running while it receives positions, and suspends it otherwise.
bool get onIphone => defaultTargetPlatform == TargetPlatform.iOS;
