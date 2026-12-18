import 'dart:async';

import 'package:buspilot_vehicle/src/car/car_screen.dart';
import 'package:buspilot_vehicle/src/l10n/l10n.dart';
import 'package:flutter_test/flutter_test.dart';

/// Every test file: the Japanese phrase model is read once before the
/// tests, as main() does before the first frame, so Japanese texts load at
/// once (vehicle-app#25).
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  // Phone behaviour on every host, also on Linux CI; the car screen's own
  // tests turn it on (vehicle-app#150).
  carScreenOverride = false;
  // No language from the machine's LANG (vehicle-app#177).
  systemEnvOverride = const {};
  await loadJaPhrases();
  await testMain();
}
