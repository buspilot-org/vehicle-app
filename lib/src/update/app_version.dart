import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';

/// The builds of one app on one platform the server names: below
/// [minBuild] the app may no longer be used (vehicle-app#101), below
/// [latestBuild] a newer one is in the store (vehicle-app#103).
typedef PolicyBuilds = ({int minBuild, int latestBuild});

/// The lowest build of this app the server still supports
/// (vehicle-app#101) and the newest one in the store (vehicle-app#103):
/// the row of `public.app_version_policy` for `app = 'crew'` and the phone's
/// platform. Readable without signing in.
abstract class AppVersionPolicy {
  /// The `min_build` and `latest_build` for [app] on [platform]: both 0
  /// when there is no row (no minimum, no newer build), null when it cannot
  /// be read (offline, an error, no table yet). A row without
  /// `latest_build` (a server before it) counts as 0 there.
  Future<PolicyBuilds?> builds({required String app, required String platform});

  /// Frees what the reads hold (the HTTP client).
  void close();
}

/// Reads the policy with the project's publishable key only (PostgREST), so
/// it works before and without a sign-in and does not depend on the Supabase
/// client having started.
class RestAppVersionPolicy implements AppVersionPolicy {
  RestAppVersionPolicy({required this.supabaseUrl, required this.publishableKey, http.Client? client, this.timeout = const Duration(seconds: 8)})
    : _client = client ?? http.Client();

  final String supabaseUrl;
  final String publishableKey;
  final Duration timeout;
  final http.Client _client;

  @override
  Future<PolicyBuilds?> builds({required String app, required String platform}) async {
    try {
      final base = Uri.parse(supabaseUrl);
      final uri = base.replace(
        path: '${base.path.replaceAll(RegExp(r'/+$'), '')}/rest/v1/app_version_policy',
        // `*`, not the two columns by name: a server without `latest_build`
        // yet would refuse the whole read, and the minimum with it.
        queryParameters: {'select': '*', 'app': 'eq.$app', 'platform': 'eq.$platform', 'limit': '1'},
      );
      final res = await _client.get(uri, headers: {'apikey': publishableKey, 'Accept': 'application/json'}).timeout(timeout);
      if (res.statusCode != 200) return null;
      final rows = jsonDecode(res.body);
      if (rows is! List) return null;
      if (rows.isEmpty) return (minBuild: 0, latestBuild: 0);
      final row = rows.first;
      if (row is! Map) return null;
      final min = _int(row['min_build']);
      if (min == null) return null;
      return (minBuild: min, latestBuild: _int(row['latest_build']) ?? 0);
    } catch (_) {
      // Never blocks: a failed read counts as "no minimum" and shows no
      // newer build.
      return null;
    }
  }

  static int? _int(Object? value) => value is int ? value : (value is num ? value.toInt() : null);

  @override
  void close() => _client.close();
}

/// The platform name used in `app_version_policy.platform`.
String policyPlatform([TargetPlatform? platform]) => switch (platform ?? defaultTargetPlatform) {
  TargetPlatform.iOS => 'ios',
  _ => 'android',
};

/// The build number of this app (Android `versionCode`), or null if unknown.
Future<int?> appBuildNumber() async {
  try {
    return int.tryParse((await PackageInfo.fromPlatform()).buildNumber);
  } catch (_) {
    return null;
  }
}

/// Whether this build is below the server's minimum, or below its newest
/// build. Reads at start and on return to the foreground, at most once an
/// hour. A failed read keeps the last answer (false at first): it never
/// blocks and shows nothing new.
class UpdateCheck extends ChangeNotifier {
  UpdateCheck({
    required this.policy,
    Future<int?> Function()? buildNumber,
    String? platform,
    DateTime Function()? clock,
    this.app = 'crew',
    this.interval = const Duration(hours: 1),
    this.retryAfterFailure = const Duration(minutes: 5),
  }) : _buildNumber = buildNumber ?? appBuildNumber,
       platform = platform ?? policyPlatform(),
       _clock = clock ?? DateTime.now;

  final AppVersionPolicy policy;
  final String app;
  final String platform;
  final Duration interval;

  /// After a failed read (offline at the depot, say), the next return to the
  /// foreground may read again this soon.
  final Duration retryAfterFailure;
  final Future<int?> Function() _buildNumber;
  final DateTime Function() _clock;

  /// When the next read may happen.
  DateTime? _nextRead;
  bool _reading = false;
  bool _disposed = false;

  /// This build is below `min_build`: the "please update" screen shows
  /// (after a running shift).
  bool get updateRequired => _updateRequired;
  bool _updateRequired = false;

  /// This build is below `latest_build` but not below `min_build`: a newer
  /// build is in the store, and the calm "new version" line may show before
  /// a shift (vehicle-app#103).
  bool get updateAvailable => _updateAvailable;
  bool _updateAvailable = false;

  /// Reads the policy unless it was read less than [interval] ago. Not
  /// awaited at start: the app does not wait for it.
  Future<void> check() async {
    final now = _clock();
    final next = _nextRead;
    if (_reading || _disposed || (next != null && now.isBefore(next))) return;
    _reading = true;
    _nextRead = now.add(retryAfterFailure);
    try {
      final (builds, build) = await (policy.builds(app: app, platform: platform), _buildNumber()).wait;
      // Not read, or no build number: keep the last answer.
      if (builds == null || build == null || _disposed) return;
      _nextRead = now.add(interval);
      final required = build < builds.minBuild;
      final available = !required && build < builds.latestBuild;
      if (required != _updateRequired || available != _updateAvailable) {
        _updateRequired = required;
        _updateAvailable = available;
        notifyListeners();
      }
    } catch (_) {
      // Never blocks.
    } finally {
      _reading = false;
    }
  }

  @override
  void dispose() {
    _disposed = true;
    policy.close();
    super.dispose();
  }
}
