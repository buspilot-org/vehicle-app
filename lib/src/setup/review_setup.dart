import 'setup_payload.dart';

/// The setup for app store reviewers (server#64), given at build time:
/// `--dart-define-from-file=config/review.json` with `REVIEW_SETUP` set to
/// the demo operator's setup QR code text (README, "Sign-in for app review").
/// It holds no secrets, like every setup code.
///
/// Without it (all builds but the Play build), the app shows no review entry.
const _reviewSetupText = String.fromEnvironment('REVIEW_SETUP');

/// The review setup, or null when the build has none or it is invalid.
SetupPayload? buildReviewSetup() => parseReviewSetup(_reviewSetupText);

SetupPayload? parseReviewSetup(String text) {
  if (text.trim().isEmpty) return null;
  try {
    return SetupPayload.parse(text, allowHttp: false);
  } on SetupException {
    return null;
  }
}

/// Whether [setup] is the review setup: then the sign-in screen offers the
/// review sign-in. Never for an operator's own setup.
bool isReviewSetup(SetupPayload? review, SetupPayload setup) =>
    review != null && review.supabaseUrl == setup.supabaseUrl && review.operatorId == setup.operatorId;
