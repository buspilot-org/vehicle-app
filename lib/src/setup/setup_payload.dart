import 'dart:convert';

/// Whether the phone belongs to a person or lies on a shelf in the depot.
enum PhoneKind {
  /// The driver's own phone or a phone kept in one bus: stays signed in.
  personal,

  /// Any driver picks it up: signs out at the end of each shift.
  shelf,
}

/// Why a setup code or manual setup was refused.
enum SetupError {
  /// Not a Buspilot setup code (another QR code, or not JSON).
  notSetupCode,

  /// Made for a newer app version.
  newerVersion,

  /// A required value is missing or not a valid URL / UUID.
  invalidValue,

  /// The key is a secret or service-role key; only the publishable key
  /// belongs on a phone.
  secretKey,

  /// A plain http:// URL in a release build.
  insecureUrl,

  /// The operator's setup code (staff sign in) where the code of a phone
  /// that stays in one bus was expected.
  shiftCode,

  /// A code for another service than the one of this build
  /// (vehicle-app#161): another Supabase project or another engine.
  otherService,
}

class SetupException implements Exception {
  const SetupException(this.error, [this.field]);

  final SetupError error;

  /// The payload key that failed, if any (for the manual form).
  final String? field;

  @override
  String toString() => 'SetupException($error${field == null ? '' : ', $field'})';
}

/// The phone setup that Office shows as a QR code (format v1, documented in
/// README.md, "Phone setup QR code", and on office#19).
///
/// The publishable key is no secret (Office uses the same one in the
/// browser), and the person signs in on the phone afterwards. A code for one
/// shared phone also has a one-time code ([phoneCode], vehicle-app#203): it
/// is sent once to the service and never stored, shown or logged.
class SetupPayload {
  const SetupPayload({
    required this.supabaseUrl,
    required this.supabaseKey,
    required this.traccarUrl,
    required this.operatorId,
    this.operatorName,
    this.phone = PhoneKind.personal,
    this.phoneCode,
  });

  static const type = 'buspilot-setup';
  static const version = 1;
  static const maxOperatorNameLength = 100;

  final String supabaseUrl;
  final String supabaseKey;
  final String traccarUrl;
  final String operatorId;
  final String? operatorName;
  final PhoneKind phone;

  /// The one-time code that registers this one shared phone with the
  /// operator (server#390); null for a personal phone and in codes from
  /// before shared phones were registered.
  final String? phoneCode;

  /// Parses the text of a scanned QR code. Throws [SetupException].
  factory SetupPayload.parse(String text, {required bool allowHttp}) {
    Object? json;
    try {
      json = jsonDecode(text.trim());
    } on FormatException {
      throw const SetupException(SetupError.notSetupCode);
    }
    if (json is! Map<String, Object?> || json['t'] != type) {
      throw const SetupException(SetupError.notSetupCode);
    }
    final v = json['v'];
    if (v is! int || v < 1) throw const SetupException(SetupError.invalidValue, 'v');
    if (v > version) throw const SetupException(SetupError.newerVersion);
    String? str(String key) => json is Map && json[key] is String ? (json[key] as String).trim() : null;
    final phone = str('phone');
    return SetupPayload.validated(
      supabaseUrl: str('supabaseUrl') ?? '',
      supabaseKey: str('supabaseKey') ?? '',
      traccarUrl: str('traccarUrl') ?? '',
      operatorId: str('operatorId') ?? '',
      operatorName: str('operatorName'),
      phone: phone == 'shelf' ? PhoneKind.shelf : PhoneKind.personal,
      phoneCode: str('phoneCode'),
      allowHttp: allowHttp,
    );
  }

  /// Checks every value (also for the manual form). Throws [SetupException].
  factory SetupPayload.validated({
    required String supabaseUrl,
    required String supabaseKey,
    required String traccarUrl,
    required String operatorId,
    String? operatorName,
    PhoneKind phone = PhoneKind.personal,
    String? phoneCode,
    required bool allowHttp,
  }) {
    final s = supabaseUrl.trim();
    final t = traccarUrl.trim();
    final k = supabaseKey.trim();
    final o = operatorId.trim().toLowerCase();
    _checkUrl(s, 'supabaseUrl', allowHttp: allowHttp);
    _checkUrl(t, 'traccarUrl', allowHttp: allowHttp);
    final keyError = validateSupabaseKey(k);
    if (keyError != null) throw SetupException(keyError, 'supabaseKey');
    if (!isUuid(o)) throw const SetupException(SetupError.invalidValue, 'operatorId');
    var name = operatorName?.trim();
    if (name != null && name.isEmpty) name = null;
    if (name != null && name.length > maxOperatorNameLength) {
      name = name.substring(0, maxOperatorNameLength);
    }
    final code = phone == PhoneKind.shelf ? phoneCode : null;
    if (code != null && !_phoneCode.hasMatch(code)) throw const SetupException(SetupError.invalidValue, 'phoneCode');
    return SetupPayload(
      supabaseUrl: _stripSlash(s),
      supabaseKey: k,
      traccarUrl: t,
      operatorId: o,
      operatorName: name,
      phone: phone,
      phoneCode: code,
    );
  }

  /// The payload as Office encodes it in the QR code.
  String encode() => jsonEncode({
    't': type,
    'v': version,
    'supabaseUrl': supabaseUrl,
    'supabaseKey': supabaseKey,
    'traccarUrl': traccarUrl,
    'operatorId': operatorId,
    'operatorName': ?operatorName,
    'phone': phone.name,
    'phoneCode': ?phoneCode,
  });

  /// With another kind of phone; the one-time code goes only with a shared one.
  SetupPayload copyWith({PhoneKind? phone}) => SetupPayload(
    supabaseUrl: supabaseUrl,
    supabaseKey: supabaseKey,
    traccarUrl: traccarUrl,
    operatorId: operatorId,
    operatorName: operatorName,
    phone: phone ?? this.phone,
    phoneCode: (phone ?? this.phone) == PhoneKind.shelf ? phoneCode : null,
  );

  /// The same setup once the one-time code is used up.
  SetupPayload withoutPhoneCode() => SetupPayload(
    supabaseUrl: supabaseUrl,
    supabaseKey: supabaseKey,
    traccarUrl: traccarUrl,
    operatorId: operatorId,
    operatorName: operatorName,
    phone: phone,
  );

  @override
  bool operator ==(Object other) =>
      other is SetupPayload &&
      other.supabaseUrl == supabaseUrl &&
      other.supabaseKey == supabaseKey &&
      other.traccarUrl == traccarUrl &&
      other.operatorId == operatorId &&
      other.operatorName == operatorName &&
      other.phone == phone &&
      other.phoneCode == phoneCode;

  @override
  int get hashCode => Object.hash(supabaseUrl, supabaseKey, traccarUrl, operatorId, operatorName, phone, phoneCode);
}

final _uuid = RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$');

/// As Office issues it (`ABCD-EF23-4567`), dashes and spaces optional.
final _phoneCode = RegExp(r'^(?:[A-Za-z0-9][\s-]*){12}$');

bool isUuid(String s) => _uuid.hasMatch(s.toLowerCase());

String _stripSlash(String url) => url.endsWith('/') ? url.substring(0, url.length - 1) : url;

/// Throws [SetupException] unless [value] is an http(s) URL with a host
/// (http only with [allowHttp]).
void checkSetupUrl(String value, String field, {required bool allowHttp}) => _checkUrl(value, field, allowHttp: allowHttp);

void _checkUrl(String value, String field, {required bool allowHttp}) {
  final uri = Uri.tryParse(value);
  if (uri == null || uri.host.isEmpty || !(uri.scheme == 'https' || uri.scheme == 'http')) {
    throw SetupException(SetupError.invalidValue, field);
  }
  if (uri.scheme == 'http' && !allowHttp) throw SetupException(SetupError.insecureUrl, field);
}

/// Null for a publishable key. A secret key (`sb_secret_…`) or a legacy JWT
/// for the `service_role` would give every phone full database access, so
/// the app never stores one, even if a wrong code was printed.
SetupError? validateSupabaseKey(String key) {
  if (key.isEmpty || key.contains(RegExp(r'\s'))) return SetupError.invalidValue;
  if (key.startsWith('sb_secret_')) return SetupError.secretKey;
  final parts = key.split('.');
  if (parts.length == 3) {
    try {
      final claims = jsonDecode(utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))));
      if (claims is Map && claims['role'] != 'anon') return SetupError.secretKey;
    } on FormatException {
      return SetupError.invalidValue;
    }
  }
  return null;
}
