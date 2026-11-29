// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'Buspilot';

  @override
  String get notificationText => 'Tracking is on';

  @override
  String get notificationChannelName => 'Location tracking';

  @override
  String get openButton => 'Open';

  @override
  String get saveButton => 'Save';

  @override
  String get cancelButton => 'Cancel';

  @override
  String get refreshButton => 'Refresh';

  @override
  String get clearButton => 'Clear';

  @override
  String get doneButton => 'Done';

  @override
  String get yes => 'yes';

  @override
  String get no => 'no';

  @override
  String get bleDebugTitle => 'BLE tags (debug)';

  @override
  String get deviceStatusTitle => 'Device status';

  @override
  String get settingsTitle => 'Settings';

  @override
  String get licencesTooltip => 'Licences';

  @override
  String get permissionsMissingTitle => 'Permissions missing';

  @override
  String get permissionsMissingBody => 'Tracking cannot run without them.';

  @override
  String get fixButton => 'Fix';

  @override
  String get settingsIncompleteTitle => 'Settings incomplete';

  @override
  String get settingsIncompleteBody => 'Check the server URL and the IDs.';

  @override
  String get trackingOn => 'Tracking is on';

  @override
  String get trackingOff => 'Tracking is off';

  @override
  String get trackingOnBody =>
      'Positions go to Traccar. GPS pauses while the bus is parked.';

  @override
  String get trackingOffBody => 'Positions are not sent.';

  @override
  String get startTracking => 'Start tracking';

  @override
  String get stopTracking => 'Stop tracking';

  @override
  String get companionTitle => 'Tags and device health';

  @override
  String get companionRunning => 'Running in the background';

  @override
  String get companionNotRunning => 'Not running';

  @override
  String get eventsTitle => 'Events to the Buspilot engine';

  @override
  String eventsCounts(int waiting, int sent) {
    return '$waiting waiting · $sent sent';
  }

  @override
  String eventsLastSent(String time) {
    return 'last $time';
  }

  @override
  String eventsDropped(int count) {
    return '$count dropped (queue full)';
  }

  @override
  String get eventsNoEngine => 'No engine URL set: events stay on the phone.';

  @override
  String eventsRetry(String time) {
    return 'retry $time';
  }

  @override
  String get tagsTitle => 'Tags';

  @override
  String get tagsNotConfigured => 'No tag IDs set: not scanning';

  @override
  String tagsOnBoard(int count) {
    return '$count on board';
  }

  @override
  String get batteryTitle => 'Battery';

  @override
  String get needsAttention => 'Needs attention';

  @override
  String get deviceIdLabel => 'Device ID';

  @override
  String get lastUploadTitle => 'Last position upload';

  @override
  String get lastUploadNone => 'None in the log';

  @override
  String get sdkLogTitle => 'Traccar SDK log';

  @override
  String sdkLogEntries(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count entries',
      one: '1 entry',
    );
    return '$_temp0';
  }

  @override
  String get tagScanStopped => 'stopped';

  @override
  String get tagScanScanning => 'scanning';

  @override
  String get tagScanWaitingForBluetooth => 'waiting for Bluetooth';

  @override
  String get tagScanLocationOff => 'location is off';

  @override
  String get tagScanNoPermission => 'Nearby devices permission missing';

  @override
  String get tagScanNotConfigured => 'no tag IDs set';

  @override
  String get tagScanBusy => 'another scan is running';

  @override
  String get tagScanError => 'scan stopped, retrying';

  @override
  String get warningShortBatteryHot => 'battery hot';

  @override
  String get warningShortFullCharge => 'at 100 % too long';

  @override
  String get warningShortBatteryHealth => 'battery health';

  @override
  String get serverUrlLabel => 'Server URL';

  @override
  String get serverUrlHelper => 'Traccar OsmAnd endpoint';

  @override
  String get deviceIdHelper => 'Register this ID in Traccar for this bus';

  @override
  String get newRandomId => 'New random ID';

  @override
  String get sectionPositions => 'Positions';

  @override
  String get accuracyLabel => 'Accuracy';

  @override
  String get accuracyHelper =>
      'High: GPS with the interval below (recommended). Highest: every GPS fix, about one per second.';

  @override
  String get accuracyHighest => 'Highest';

  @override
  String get accuracyHigh => 'High (GPS)';

  @override
  String get accuracyMedium => 'Medium (about 100 m)';

  @override
  String get accuracyLow => 'Low (about 1 km)';

  @override
  String get intervalLabel => 'Interval (seconds)';

  @override
  String get intervalHelper => 'Time between positions while driving';

  @override
  String get distanceLabel => 'Distance (metres)';

  @override
  String get distanceHelper =>
      '0 = use the interval (recommended). More than 0: send after moving this far instead; the interval is then ignored.';

  @override
  String get pauseGpsTitle => 'Pause GPS while parked';

  @override
  String get pauseGpsSubtitle =>
      'Saves battery: GPS stops when the phone has been still for a while and starts again when the bus moves.';

  @override
  String get parkedAfterLabel => 'Parked after (seconds)';

  @override
  String get parkedAfterHelper =>
      'Longer than a stop at a bus stop or traffic light';

  @override
  String get heartbeatLabel => 'Position while parked every (seconds)';

  @override
  String get heartbeatHelper => '0 = none. Each one switches GPS on briefly.';

  @override
  String get sectionEngine => 'Buspilot engine';

  @override
  String get engineUrlLabel => 'Engine URL';

  @override
  String get engineUrlHelper =>
      'Receives tag and device events. Empty: events are kept on the phone and sent once a URL is set.';

  @override
  String get vehicleTokenLabel => 'Vehicle token';

  @override
  String get vehicleTokenHelper => 'Issued by the operator for this bus';

  @override
  String get hideButton => 'Hide';

  @override
  String get showButton => 'Show';

  @override
  String get iBeaconLabel => 'iBeacon UUIDs';

  @override
  String get iBeaconHelper => 'One per line. Only these tags are reported.';

  @override
  String get eddystoneLabel => 'Eddystone namespaces';

  @override
  String get eddystoneHelper =>
      'One per line, 20 hex digits. With no UUIDs and no namespaces, the phone does not scan for tags.';

  @override
  String get settingsPrivacyNote =>
      'Stored only on this phone. The app sends the bus position, speed, direction and battery level to Traccar, and tag IDs and battery state to the Buspilot engine. No names or other personal data.';

  @override
  String get errServerUrlEmpty => 'Enter the Traccar server URL.';

  @override
  String errUrlNotFull(String example) {
    return 'Enter a full URL, for example $example';
  }

  @override
  String get errUrlHttp =>
      'Use https://. Plain http:// is only allowed in debug builds.';

  @override
  String get errUrlScheme => 'The URL must start with https://';

  @override
  String get errUrlUserInfo => 'Do not put a user name or password in the URL.';

  @override
  String get errUrlFragment => 'Remove the # part from the URL.';

  @override
  String get errUrlQuery => 'Remove the ? part from the URL.';

  @override
  String get errDeviceIdEmpty => 'Enter a device ID.';

  @override
  String errMaxChars(int max) {
    return 'Use at most $max characters.';
  }

  @override
  String get errDeviceIdChars =>
      'Use only letters, digits, dot, dash and underscore.';

  @override
  String errSecondsRange(int min, int max) {
    return 'Enter $min to $max seconds.';
  }

  @override
  String errMetresRange(int max) {
    return 'Enter 0 to $max metres.';
  }

  @override
  String get errHeartbeatEmpty => 'Enter a number of seconds (0 = off).';

  @override
  String errHeartbeatRange(int min, int max) {
    return 'Enter 0 (off) or $min to $max seconds.';
  }

  @override
  String get errTokenChars =>
      'Use only letters, digits and symbols, without spaces.';

  @override
  String errNotIBeacon(String id) {
    return 'Not an iBeacon UUID: $id';
  }

  @override
  String errNotEddystone(String id) {
    return 'Not an Eddystone namespace (20 hex digits): $id';
  }

  @override
  String get permissionsTitle => 'Permissions';

  @override
  String get permissionsIntro =>
      'This phone sends the bus position to the Buspilot server, also with the screen off. Please allow the following. The app collects no personal data.';

  @override
  String get allowButton => 'Allow';

  @override
  String get openSettingsButton => 'Open settings';

  @override
  String get stepNotificationsTitle => 'Notifications';

  @override
  String get stepNotificationsText =>
      'A permanent notification shows that tracking is running.';

  @override
  String get stepLocationTitle => 'Location';

  @override
  String get stepLocationText =>
      'Needed to know where the bus is. Choose \"Precise\".';

  @override
  String get stepLocationDeniedText =>
      'Location was denied. Open the app settings and allow precise location.';

  @override
  String get stepLocationAlwaysTitle => 'Location all the time';

  @override
  String get stepLocationAlwaysText =>
      'Choose \"Allow all the time\", so tracking keeps running with the screen off and restarts after the phone reboots.';

  @override
  String get stepLocationAlwaysSettingsHint =>
      'In the app settings, open Permissions › Location.';

  @override
  String get stepActivityTitle => 'Physical activity';

  @override
  String get stepActivityText =>
      'Lets the phone notice when the bus is parked and switch GPS off to save battery.';

  @override
  String get stepLocationOnTitle => 'Location switched on';

  @override
  String get stepLocationOnText => 'Location must be on in the phone settings.';

  @override
  String get stepBatteryTitle => 'No battery optimisation';

  @override
  String get stepBatteryText =>
      'Stops Android from pausing tracking to save power.';

  @override
  String get stepNearbyTitle => 'Nearby devices (recommended)';

  @override
  String get stepNearbyText =>
      'Needed to detect the Bluetooth tags on board. Not needed if this bus uses no tags.';

  @override
  String get stepsNeeded => 'Steps 1–6 needed';

  @override
  String get leaveKioskTitle => 'Leave kiosk mode?';

  @override
  String get leaveKioskBody =>
      'Other apps and the system settings become usable on this phone. Kiosk mode stays off after a restart until you start it again.';

  @override
  String get leaveKioskButton => 'Leave kiosk mode';

  @override
  String kioskProblem(String detail) {
    return 'Kiosk mode: $detail';
  }

  @override
  String get kioskAndroidOnly => 'Kiosk mode is only available on Android.';

  @override
  String get settingsNotOpened =>
      'Could not open the settings. Leave kiosk mode first.';

  @override
  String get noWarnings => 'No warnings';

  @override
  String get noReadingYet => 'No reading yet';

  @override
  String get batteryLevel => 'Level';

  @override
  String get batteryStatus => 'Status';

  @override
  String get batteryPowerSource => 'Power source';

  @override
  String get batteryTemperature => 'Temperature';

  @override
  String get batteryHealth => 'Health';

  @override
  String get batteryVoltage => 'Voltage';

  @override
  String get batteryChargeCycles => 'Charge cycles';

  @override
  String get chargeStatusCharging => 'charging';

  @override
  String get chargeStatusDischarging => 'discharging';

  @override
  String get chargeStatusFull => 'full';

  @override
  String get chargeStatusNotCharging => 'not charging';

  @override
  String get unknownValue => 'unknown';

  @override
  String get powerSourceNone => 'none';

  @override
  String get powerSourceAc => 'charger';

  @override
  String get powerSourceUsb => 'USB';

  @override
  String get powerSourceWireless => 'wireless';

  @override
  String get powerSourceDock => 'dock';

  @override
  String get healthGood => 'good';

  @override
  String get healthOverheat => 'overheated';

  @override
  String get healthDead => 'dead';

  @override
  String get healthOverVoltage => 'over voltage';

  @override
  String get healthFailure => 'failure';

  @override
  String get healthCold => 'cold';

  @override
  String get dedicatedPhoneTitle => 'Dedicated phone';

  @override
  String get deviceOwnerLabel => 'Device owner';

  @override
  String get kioskLabel => 'Kiosk';

  @override
  String get kioskLocked => 'locked (device owner)';

  @override
  String get kioskPinned => 'screen pinned';

  @override
  String get kioskOff => 'off';

  @override
  String get batteryOptimisationLabel => 'Battery optimisation';

  @override
  String get batteryOptimisationDisabled => 'disabled for this app';

  @override
  String get batteryOptimisationActive => 'active';

  @override
  String get startKioskButton => 'Start kiosk mode';

  @override
  String get longPressToLeaveKiosk => 'Long-press to leave kiosk mode.';

  @override
  String get leaveKioskLongPressButton => 'Leave kiosk mode (long-press)';

  @override
  String get batteryOptimisationSettingsButton =>
      'Battery optimisation settings';

  @override
  String warnBatteryHot(String temperature, String limit) {
    return 'Battery is $temperature °C (limit $limit °C). Keep the phone out of direct sun and away from heater vents.';
  }

  @override
  String warnFullCharge(String duration) {
    return 'Battery has been at 100 % on power for $duration. Turn on the charging limit, or power the phone only while the engine runs.';
  }

  @override
  String warnBatteryHealth(String health) {
    return 'Android reports battery health \"$health\". Check the phone and plan to replace it.';
  }

  @override
  String durationHoursMinutes(int hours, int minutes) {
    return '${hours}h ${minutes}min';
  }

  @override
  String durationMinutes(int minutes) {
    return '${minutes}min';
  }

  @override
  String get errDeviceInfoAndroidOnly =>
      'Device information is only available on Android.';

  @override
  String errDeviceStateRead(String detail) {
    return 'Could not read device state: $detail';
  }

  @override
  String get bleScanButton => 'Scan';

  @override
  String get bleStopButton => 'Stop';

  @override
  String bleState(String state) {
    return 'State: $state';
  }

  @override
  String blePresent(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count tags present',
      one: '1 tag present',
    );
    return '$_temp0';
  }

  @override
  String bleTagSeen(String address, int seconds, int sightings) {
    return '$address · seen $seconds s ago · $sightings sightings';
  }

  @override
  String get bleEvents => 'Events';

  @override
  String errSetupFailed(String detail) {
    return 'Could not set up tracking: $detail';
  }

  @override
  String get errCompleteSettings => 'Complete the settings first.';

  @override
  String errStartFailed(String detail) {
    return 'Could not start tracking: $detail';
  }

  @override
  String errCompanionFailed(String detail) {
    return 'Positions are sent, but tags and device health are not: $detail';
  }

  @override
  String errStopFailed(String detail) {
    return 'Could not stop tracking: $detail';
  }

  @override
  String errApplyFailed(String detail) {
    return 'Could not apply the settings: $detail';
  }

  @override
  String get errServiceSettingsIncomplete =>
      'Settings are incomplete. Open the app to fix them.';

  @override
  String errQueueOpen(String detail) {
    return 'Could not open the event queue: $detail';
  }

  @override
  String errEventStore(String detail) {
    return 'Could not store an event: $detail';
  }

  @override
  String get errEngineTimeout => 'No answer from the engine (timeout)';

  @override
  String errNoConnection(String detail) {
    return 'No connection: $detail';
  }

  @override
  String get errTlsHandshake => 'TLS handshake failed';

  @override
  String errConnectionFailed(String detail) {
    return 'Connection failed: $detail';
  }

  @override
  String get errEngineUnauthorized =>
      'Engine rejected the vehicle token (HTTP 401)';

  @override
  String errEngineRejected(int status) {
    return 'The engine did not accept the events (HTTP $status)';
  }

  @override
  String errEventsNotSent(String detail) {
    return 'Events could not be sent: $detail';
  }

  @override
  String errQueueUpdate(String detail) {
    return 'Could not update the event queue: $detail';
  }

  @override
  String get okButton => 'OK';

  @override
  String get closeButton => 'Close';

  @override
  String get retryButton => 'Try again';

  @override
  String get menuTooltip => 'Menu';

  @override
  String get sending => 'Sending…';

  @override
  String get someone => 'another driver';

  @override
  String get setupTitle => 'Set up this phone';

  @override
  String get setupIntro =>
      'Open Buspilot Office on a computer, go to “Set up a phone”, and scan the QR code shown there.';

  @override
  String get setupScanButton => 'Scan QR code';

  @override
  String get setupScanTitle => 'Setup code';

  @override
  String get setupScanHint =>
      'Point the camera at the QR code from Buspilot Office.';

  @override
  String get setupManualButton => 'Enter by hand';

  @override
  String get setupManualTitle => 'Set up by hand';

  @override
  String get setupManualIntro =>
      'The same values as in the setup QR code. Ask your Buspilot administrator.';

  @override
  String get setupSupabaseUrl => 'Buspilot server URL';

  @override
  String get setupSupabaseKey => 'Publishable key';

  @override
  String get setupTraccarUrl => 'Traccar server URL';

  @override
  String get setupOperatorId => 'Operator ID';

  @override
  String get setupDedicatedTitle => 'Phone fixed in one vehicle';

  @override
  String get setupDedicatedBody =>
      'For a phone that always stays in the same vehicle and tracks without sign-in. Its device ID is set in the settings.';

  @override
  String get setupDedicatedButton => 'Use without sign-in';

  @override
  String get setupConfirmTitle => 'Set up this phone?';

  @override
  String setupConfirmBody(String operator) {
    return 'This phone will be used for $operator.';
  }

  @override
  String get setupConfirmBodyNoName =>
      'This phone will be used for the operator with this ID.';

  @override
  String get setupConfirmButton => 'Set up';

  @override
  String get phonePersonal => 'Personal phone';

  @override
  String get phonePersonalBody => 'Stays signed in.';

  @override
  String get phoneShelf => 'Shared phone';

  @override
  String get phoneShelfBody => 'Signs out at the end of each shift.';

  @override
  String get setupErrNotSetupCode => 'This is not a Buspilot setup code.';

  @override
  String get setupErrNewerVersion =>
      'This code needs a newer version of the app. Please update the app.';

  @override
  String get setupErrInvalid => 'A value is missing or not valid.';

  @override
  String get setupErrSecretKey =>
      'This is a secret key. Only the publishable key may be used on a phone.';

  @override
  String get setupErrInsecure => 'Use an https:// address.';

  @override
  String get setUpAgainMenu => 'Set up again';

  @override
  String get cameraPermissionDenied =>
      'Camera access is off. Allow it in the phone\'s settings to scan the code.';

  @override
  String get cameraUnavailable => 'The camera cannot be used right now.';

  @override
  String get signInTitle => 'Sign in';

  @override
  String get signInIntro =>
      'Sign in with the email address you use for Buspilot. We send you a one-time code.';

  @override
  String signInCodeIntro(String email) {
    return 'If $email has a Buspilot account, a code is on its way. Enter it here.';
  }

  @override
  String get emailLabel => 'Email address';

  @override
  String get sendCodeButton => 'Send code';

  @override
  String get codeLabel => 'Code from the email';

  @override
  String get signInButton => 'Sign in';

  @override
  String get otherEmailButton => 'Use another email address';

  @override
  String get signOutMenu => 'Sign out';

  @override
  String notStaffBody(String email, String operator) {
    return '$email is not registered as staff of $operator. Ask your manager to invite you in Buspilot Office, or sign out and use another account.';
  }

  @override
  String get checkInTitle => 'Start a shift';

  @override
  String get todayPlan => 'Today';

  @override
  String get planNoVehicle => 'No vehicle planned yet. Pick one below.';

  @override
  String get pickVehicle => 'Pick a vehicle';

  @override
  String get otherVehicle => 'Another vehicle';

  @override
  String startShiftOn(String vehicle) {
    return 'Start shift on $vehicle';
  }

  @override
  String get lastDriven => 'Last driven';

  @override
  String get vehicleHasTracker => 'Has its own tracker';

  @override
  String get noVehicles =>
      'No vehicles are assigned to you. Ask your manager, or join a shift below.';

  @override
  String get joinTitle => 'Assistant';

  @override
  String get joinBody =>
      'Join the driver\'s shift: scan the code on the driver\'s phone. This phone sends no positions.';

  @override
  String get joinButton => 'Join a shift';

  @override
  String get joinScanTitle => 'Join a shift';

  @override
  String get joinScanHint =>
      'Scan the code on the driver\'s phone (Shift → Code for assistants).';

  @override
  String get joinNotJoinCode =>
      'This is not a shift code. Ask the driver to show the code for assistants.';

  @override
  String get permissionsNeededForShift =>
      'Location permissions are needed to start a shift with this phone.';

  @override
  String get takeoverTitle => 'Vehicle already in a shift';

  @override
  String takeoverBody(String vehicle, String driver, String time) {
    return '$vehicle is in a shift with $driver since $time. Take over?';
  }

  @override
  String takeoverPhoneBody(String vehicle, String driver, String time) {
    return 'This phone is still in a shift on $vehicle with $driver since $time. End that shift and start yours?';
  }

  @override
  String get takeoverButton => 'Take over';

  @override
  String get startBlockedTitle => 'Shift cannot start';

  @override
  String get startBlockedBody =>
      'A check before the shift did not pass (for example the alcohol check). Your manager must confirm it in Buspilot Office before you can start. Please contact the office.';

  @override
  String get checklistTitle => 'Check';

  @override
  String get checklistSend => 'Send';

  @override
  String get checklistAnswerAll =>
      'Answer all items without “(optional)” to send.';

  @override
  String get checklistOptional => '(optional)';

  @override
  String get checklistNumberHint => 'Number';

  @override
  String get checklistPhotoUnsupported =>
      'Photos cannot be added in this version.';

  @override
  String get checklistItemFails =>
      'This answer does not meet the expected value. It will be recorded.';

  @override
  String get checklistItemBlocks => 'With this answer the shift cannot start.';

  @override
  String get checklistFailedNote =>
      'Sent. Some answers did not meet the expected value; the office can see them.';

  @override
  String get checklistSent => 'Check sent.';

  @override
  String get answerYes => 'Yes';

  @override
  String get answerNo => 'No';

  @override
  String get shiftTitle => 'Shift';

  @override
  String get shiftRoleDriver => 'Driver';

  @override
  String get shiftRoleAssistant => 'Assistant';

  @override
  String shiftSince(String time) {
    return 'Since $time';
  }

  @override
  String get shiftTrackingOn => 'This phone sends the vehicle\'s position.';

  @override
  String get shiftTrackingFailed => 'Positions are not being sent.';

  @override
  String get shiftTrackedByOtherPhone =>
      'The driver\'s phone sends the position.';

  @override
  String get shiftNoTracking => 'This phone sends no positions.';

  @override
  String get beforeTripButton => 'Check before a trip';

  @override
  String get noBeforeTripChecklists =>
      'No checks before trips for this vehicle.';

  @override
  String get joinCodeButton => 'Code for assistants';

  @override
  String get joinCodeHint => 'An assistant scans it to join this shift.';

  @override
  String get joinCodeTitle => 'Join this shift';

  @override
  String get joinCodeBody =>
      'On the assistant\'s phone: Join a shift, then scan this code.';

  @override
  String get endShiftButton => 'End shift';

  @override
  String get leaveShiftButton => 'Leave shift';

  @override
  String get endShiftConfirmTitle => 'End the shift?';

  @override
  String get endShiftConfirmBody =>
      'The end-of-shift checks follow. Then this phone stops sending positions.';

  @override
  String get leaveShiftConfirmTitle => 'Leave the shift?';

  @override
  String get leaveShiftConfirmBody => 'The driver\'s shift continues.';

  @override
  String shiftEndedAutomatically(String vehicle, String time) {
    return 'Your shift on $vehicle ended automatically at $time.';
  }

  @override
  String shiftEndedTakeover(String vehicle, String time) {
    return 'Your shift on $vehicle was taken over at $time.';
  }

  @override
  String shiftEndedElsewhere(String vehicle, String time) {
    return 'Your shift on $vehicle was ended at $time.';
  }

  @override
  String get errNetwork =>
      'No connection to the server. Check the network and try again.';

  @override
  String get errInvalidCode =>
      'The code is wrong or has expired. Request a new one.';

  @override
  String get errRateLimited =>
      'Too many codes requested. Wait a minute and try again.';

  @override
  String get errSignedOut => 'You were signed out. Please sign in again.';

  @override
  String get errNotAllowed =>
      'You are not allowed to do this. Ask your manager.';

  @override
  String get errVehicleInactive => 'This vehicle is not in service.';

  @override
  String get errDeviceRefused =>
      'This phone cannot send positions for this operator. Ask your manager.';

  @override
  String get errShiftNotOpen => 'This shift has ended or cannot be joined.';

  @override
  String get errTryAgain =>
      'Something changed at the same time. Please try again.';

  @override
  String errServer(String detail) {
    return 'The server could not do this ($detail).';
  }

  @override
  String get endShiftConfirmBodyNoTracking => 'The end-of-shift checks follow.';
}
