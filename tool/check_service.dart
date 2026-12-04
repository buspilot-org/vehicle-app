// Checks config/service.json before a Play build (README, "Build config"):
// the app's own parser must accept BUSPILOT_SERVICE, otherwise the bundle
// would have no "Sign in with email" and crews could set up a phone only
// with the QR code from Office.
//
//   dart run tool/check_service.dart config/service.json
import 'dart:convert';
import 'dart:io';

import 'package:buspilot_vehicle/src/setup/service_config.dart';

void main(List<String> args) {
  final path = args.isEmpty ? 'config/service.json' : args.first;
  Object? config;
  try {
    config = jsonDecode(File(path).readAsStringSync());
  } on Object catch (e) {
    stderr.writeln('$path: not readable JSON ($e).');
    exit(1);
  }
  final text = config is Map ? config['BUSPILOT_SERVICE'] : null;
  final service = text is String ? parseService(text, allowHttp: false) : null;
  if (service == null) {
    stderr.writeln('$path: BUSPILOT_SERVICE is missing or not valid (https only, a publishable key).');
    exit(1);
  }
  stdout.writeln('Service: ${service.supabaseUrl}, engine ${service.positionsUrl}');
  // The sign-in captcha (vehicle-app#92): without a site key, crews cannot
  // sign in once captcha is on for the project. A warning, not a stop:
  // self-hosted services may not use it.
  final siteKey = config is Map ? config['TURNSTILE_SITE_KEY'] : null;
  if (siteKey is String && siteKey.trim().isNotEmpty) {
    stdout.writeln('Sign-in captcha: on (Turnstile site key set)');
  } else {
    stderr.writeln('Warning: $path has no TURNSTILE_SITE_KEY. This build sends no captcha token; '
        'once captcha is on for the project, crews cannot sign in with it.');
  }
}
