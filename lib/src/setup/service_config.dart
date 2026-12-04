import 'dart:convert';

import 'setup_payload.dart';

/// The Buspilot service this build signs in to (vehicle-app#82): the
/// Supabase project, its publishable key and the engine's position URL,
/// given at build time with `--dart-define-from-file=config/service.json`
/// (README, "Build config").
///
/// These are the same for every operator of one Buspilot service (Office
/// puts the same values in every setup code), so a person can sign in
/// first and the app learns the operator from their staff roles. The
/// setup code from Office stays for shared phones and for other services.
/// Like the setup code, it holds no secrets.
///
/// Without it (a plain `flutter run`), the first screen offers only the
/// setup code, as before sign-in first existed.
const _serviceText = String.fromEnvironment('BUSPILOT_SERVICE');

class ServiceConfig {
  const ServiceConfig({required this.supabaseUrl, required this.supabaseKey, required this.positionsUrl});

  final String supabaseUrl;
  final String supabaseKey;

  /// The engine's position URL (the setup code's `traccarUrl`).
  final String positionsUrl;

  /// The setup for one operator of this service: the same as the operator's
  /// setup code for a personal phone, without the operator's name (read from
  /// the server after sign-in, vehicle-app#108).
  SetupPayload setupFor({required String operatorId}) => SetupPayload.validated(
    supabaseUrl: supabaseUrl,
    supabaseKey: supabaseKey,
    traccarUrl: positionsUrl,
    operatorId: operatorId,
    // Already checked when parsed.
    allowHttp: true,
  );
}

/// The service of this build, or null when the build has none or it is
/// invalid.
ServiceConfig? buildService({required bool allowHttp}) => parseService(_serviceText, allowHttp: allowHttp);

/// Parses `{"supabaseUrl": …, "supabaseKey": …, "positionsUrl": …}`; null
/// when empty or invalid (http only with [allowHttp], publishable keys only).
ServiceConfig? parseService(String text, {required bool allowHttp}) {
  if (text.trim().isEmpty) return null;
  try {
    final json = jsonDecode(text);
    if (json is! Map<String, Object?>) return null;
    String str(String key) => json[key] is String ? (json[key] as String).trim() : '';
    // The same checks as a setup code, with a placeholder operator.
    final p = SetupPayload.validated(
      supabaseUrl: str('supabaseUrl'),
      supabaseKey: str('supabaseKey'),
      traccarUrl: str('positionsUrl'),
      operatorId: '00000000-0000-4000-8000-000000000000',
      allowHttp: allowHttp,
    );
    return ServiceConfig(supabaseUrl: p.supabaseUrl, supabaseKey: p.supabaseKey, positionsUrl: p.traccarUrl);
  } on FormatException {
    return null;
  } on SetupException {
    return null;
  }
}
