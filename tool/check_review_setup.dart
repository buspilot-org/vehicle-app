// Checks config/review.json before a store build (README, "Sign-in for app
// review"): the app's own parser must accept REVIEW_SETUP, otherwise the
// bundle would have no review entry and Play's review would fail.
//
//   dart run tool/check_review_setup.dart config/review.json
import 'dart:convert';
import 'dart:io';

import 'package:buspilot_vehicle/src/setup/review_setup.dart';

void main(List<String> args) {
  final path = args.isEmpty ? 'config/review.json' : args.first;
  Object? config;
  try {
    config = jsonDecode(File(path).readAsStringSync());
  } on Object catch (e) {
    stderr.writeln('$path: not readable JSON ($e).');
    exit(1);
  }
  final text = config is Map ? config['REVIEW_SETUP'] : null;
  final setup = text is String ? parseReviewSetup(text) : null;
  if (setup == null) {
    stderr.writeln('$path: REVIEW_SETUP is missing or not a valid setup code (https only).');
    exit(1);
  }
  stdout.writeln('App review setup: ${setup.operatorName ?? setup.operatorId} at ${setup.supabaseUrl}');
}
