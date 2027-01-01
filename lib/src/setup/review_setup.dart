import 'setup_payload.dart';

/// The setup for app store reviewers (server#64), given at build time:
/// `--dart-define-from-file=config/review.json` with `REVIEW_SETUP` set to
/// the demo operator's setup QR code text (README, "Sign-in for app review").
/// It holds no secrets, like every setup code.
///
/// Without it (all builds but those for the app stores), the app shows no review entry.
const _reviewSetupText = String.fromEnvironment('REVIEW_SETUP');

/// The review setup, or null when the build has none or it is invalid.
/// Debug builds also take http (a local stack, to try the review sign-in).
/// (Plain Dart, no Flutter import: tool/check_review_setup.dart uses this
/// file with `dart run`.)
SetupPayload? buildReviewSetup() => parseReviewSetup(_reviewSetupText, allowHttp: _debugBuild);

/// Flutter's kDebugMode, without importing Flutter.
const _debugBuild = !bool.fromEnvironment('dart.vm.product') && !bool.fromEnvironment('dart.vm.profile');

/// Https only unless [allowHttp] (debug builds).
SetupPayload? parseReviewSetup(String text, {bool allowHttp = false}) {
  if (text.trim().isEmpty) return null;
  try {
    return SetupPayload.parse(text, allowHttp: allowHttp);
  } on SetupException {
    return null;
  }
}

/// Whether [setup] is the review setup: then the sign-in screen offers the
/// review sign-in. Never for an operator's own setup.
bool isReviewSetup(SetupPayload? review, SetupPayload setup) =>
    review != null && review.supabaseUrl == setup.supabaseUrl && review.operatorId == setup.operatorId;
