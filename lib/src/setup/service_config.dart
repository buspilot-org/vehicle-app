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

  /// Whether [supabaseUrl] and [positionsUrl] (a setup code's) are this
  /// service's: the same origin (scheme, host and port) for both
  /// (vehicle-app#161).
  bool matches({required String supabaseUrl, required String positionsUrl}) =>
      sameOrigin(supabaseUrl, this.supabaseUrl) && sameOrigin(positionsUrl, this.positionsUrl);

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

/// `scheme://host[:port]` of [url], lower case, the port only when it is not
/// the scheme's default; empty when [url] has no http(s) host.
String originOf(String url) {
  final u = Uri.tryParse(url.trim());
  if (u == null || u.host.isEmpty || !(u.scheme == 'https' || u.scheme == 'http')) return '';
  final port = u.hasPort && u.port != (u.scheme == 'https' ? 443 : 80) ? ':${u.port}' : '';
  final host = u.host.toLowerCase();
  // An IPv6 address keeps its brackets, so its colons and the port's differ.
  return '${u.scheme}://${host.contains(':') ? '[$host]' : host}$port';
}

/// Whether [a] and [b] have the same, non-empty origin.
bool sameOrigin(String a, String b) {
  final o = originOf(a);
  return o.isNotEmpty && o == originOf(b);
}

/// A setup code (or the same values typed in) in a build with a [service]
/// must be for that service, its project and its engine (vehicle-app#161):
/// otherwise the person's sign-in, the positions and the access token would
/// go to whoever printed the code. Throws [SetupException] with
/// [SetupError.otherService]. Without a service (a self-hosted build) every
/// code is taken; the person sees its addresses before it is used.
void checkSetupForService(SetupPayload setup, ServiceConfig? service) {
  if (service == null) return;
  // The field that differs, for the form typed by hand.
  if (!sameOrigin(setup.supabaseUrl, service.supabaseUrl)) throw const SetupException(SetupError.otherService, 'supabaseUrl');
  checkPositionsForService(setup.traccarUrl, service, field: 'traccarUrl');
}

/// The positions URL of the bus's code in a build with a [service]: it must
/// be the service's engine (the bus's ID and positions go there). Throws
/// [SetupException] with [SetupError.otherService].
void checkPositionsForService(String positionsUrl, ServiceConfig? service, {String field = 'positionsUrl'}) {
  if (service == null) return;
  if (!sameOrigin(positionsUrl, service.positionsUrl)) throw SetupException(SetupError.otherService, field);
}
