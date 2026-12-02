import 'dart:async';

import 'package:buspilot_vehicle/src/l10n/l10n.dart';
import 'package:flutter_test/flutter_test.dart';

/// Every test file: the Japanese phrase model is read once before the
/// tests, as main() does before the first frame, so Japanese texts load at
/// once (vehicle-app#25).
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  await loadJaPhrases();
  await testMain();
}
