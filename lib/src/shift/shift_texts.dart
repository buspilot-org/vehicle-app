import 'package:material_ui/material_ui.dart';

import '../car/car_screen.dart';
import '../l10n/l10n.dart';
import '../setup/setup_payload.dart';
import 'shift_api.dart';

/// The message for a failed server call.
String apiErrorText(AppLocalizations l, ShiftApiException e) => switch (e.error) {
  ShiftApiError.network => l.errNetwork,
  ShiftApiError.serverBusy => l.errServerBusy,
  ShiftApiError.invalidCode => l.errInvalidCode,
  ShiftApiError.rateLimited => l.errRateLimited,
  ShiftApiError.captchaFailed => l.errCaptchaFailed,
  // No captcha on a car screen (vehicle-app#150): no update helps there.
  ShiftApiError.captchaNotSetUp => carScreen ? l.errCarScreenSignIn : l.errCaptchaNotSetUp,
  ShiftApiError.signedOut => l.errSignedOut,
  ShiftApiError.otherPersonsShift => l.errOtherPersonsShift,
  ShiftApiError.notAllowed => l.errNotAllowed,
  ShiftApiError.refused => e.detail == 'vehicle is not active' ? l.errVehicleInactive : l.errDeviceRefused,
  ShiftApiError.checklistChanged => l.checklistChanged,
  ShiftApiError.answerTooLong => l.errAnswerTooLong,
  ShiftApiError.limitReached => (e.detail ?? '').contains('_per_day:') ? l.errLimitToday : l.errLimitReached,
  ShiftApiError.startNotSent => l.errStartNotSent,
  ShiftApiError.alreadySaved || ShiftApiError.other => l.errServer,
};

String setupErrorText(AppLocalizations l, SetupError e) => switch (e) {
  SetupError.notSetupCode => l.setupErrNotSetupCode,
  SetupError.newerVersion => l.setupErrNewerVersion,
  SetupError.invalidValue => l.setupErrInvalid,
  SetupError.secretKey => l.setupErrSecretKey,
  SetupError.insecureUrl => l.setupErrInsecure,
  SetupError.shiftCode => l.fixedErrShiftCode,
  SetupError.otherService => l.setupErrOtherService,
};

/// "7:40" in the UI's time format.
String clockTime(BuildContext context, DateTime t) =>
    MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay.fromDateTime(t.toLocal()));
