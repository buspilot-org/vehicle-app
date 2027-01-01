// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'Buspilot Crew';

  @override
  String get notificationText => 'Tracking is on';

  @override
  String get notificationChannelName => 'Location tracking';

  @override
  String get loadingText => 'Loading…';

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
  String get bleDebugTitle => 'BLE tags (debug)';

  @override
  String get deviceStatusTitle => 'Device status';

  @override
  String get settingsTitle => 'Settings';

  @override
  String get settingsTheme => 'Screen colours';

  @override
  String get themeAuto => 'Auto';

  @override
  String get themeLight => 'Light';

  @override
  String get themeDark => 'Dark';

  @override
  String get settingsMapTheme => 'Map';

  @override
  String get mapThemeStandard => 'Standard';

  @override
  String get mapThemeGoldenHour => 'Golden hour';

  @override
  String get mapThemeQuiet => 'Quiet';

  @override
  String get mapThemeHint => 'Quiet: softer colours, no 3D buildings.';

  @override
  String get mapThemeCarHint =>
      'Also for the map on the car\'s screen (Android Auto).';

  @override
  String get themeAutoHint => 'Auto follows this device\'s setting';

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
  String get settingsIncompleteBody =>
      'Check the Buspilot address and the IDs.';

  @override
  String get trackingOn => 'Tracking is on';

  @override
  String get trackingOff => 'Tracking is off';

  @override
  String get trackingOnBody =>
      'Positions go to Buspilot. GPS pauses while the bus is parked.';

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
  String get eventsNoEngine => 'No engine URL set: events are not recorded.';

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
  String get sdkLogTitle => 'Position sending log';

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
  String get serverUrlLabel => 'Buspilot address';

  @override
  String get serverUrlHelper => 'Where this device sends the bus position';

  @override
  String get sectionSending => 'Sending positions';

  @override
  String get serverUrlOld =>
      'This looks like the previous address. Buspilot addresses end in /v1/positions.';

  @override
  String get deviceIdTooShort =>
      'This ID is too short for Buspilot. Make a new ID and enter it in Buspilot Office for this bus.';

  @override
  String get settingsUpdateTitle => 'Settings need an update';

  @override
  String get settingsUpdateBody =>
      'Please ask the office to check this device\'s settings. It keeps sharing the location as before.';

  @override
  String get setupOldAddress =>
      'Buspilot has a new address for bus positions. Driving works as before. When it suits you, ask the office for the new setup QR code.';

  @override
  String get deviceIdHelper => 'Enter the same ID in Office for this bus';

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
      'Saves battery: GPS stops when the device has been still for a while and starts again when the bus moves.';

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
      'Receives tag and device events. Empty: events are kept on the device and sent once a URL is set.';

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
      'One per line, 20 hex digits. With no UUIDs and no namespaces, the device does not scan for tags.';

  @override
  String get settingsPrivacyNote =>
      'Stored only on this device. The app sends the bus position, speed, direction and battery level, tag IDs and battery state to Buspilot. No names or other personal data.';

  @override
  String get errServerUrlEmpty => 'Enter the Buspilot address.';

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
      'This device sends the bus location to Buspilot, also when the screen is off: where the bus is, its speed and direction, and the device\'s battery level. Please allow the following.';

  @override
  String get allowButton => 'Allow';

  @override
  String get openSettingsButton => 'Open settings';

  @override
  String get stepNotificationsTitle => 'Notifications';

  @override
  String get stepNotificationsText =>
      'A notification stays on while the bus location is being shared.';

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
      'Choose \"Allow all the time\", so the location is shared with the screen off and again after the phone restarts.';

  @override
  String get stepLocationAlwaysSettingsHint =>
      'In the app settings, open Permissions › Location.';

  @override
  String get stepActivityTitle => 'Physical activity';

  @override
  String get stepActivityText =>
      'Lets the phone notice when the bus is parked and pause the location to save battery.';

  @override
  String get stepLocationOnTitle => 'Location switched on';

  @override
  String get stepLocationOnText => 'Location must be on in the phone settings.';

  @override
  String get stepBatteryTitle => 'No battery optimisation';

  @override
  String get stepBatteryText =>
      'Keeps the phone from pausing the location to save power.';

  @override
  String get stepNearbyTitle => 'Nearby devices (recommended)';

  @override
  String get stepNearbyText =>
      'Needed to detect the Bluetooth tags on board. Not needed if this bus uses no tags.';

  @override
  String get iphoneStepLocationOnText =>
      'Open Settings › Privacy & Security › Location Services and switch it on.';

  @override
  String get iphoneFixLocationWhy =>
      'Without location, riders cannot see where the bus is. Please allow it, with \"Precise\" on.';

  @override
  String get iphoneStepLocationText =>
      'Needed to know where the bus is. Choose \"Allow While Using App\" and keep \"Precise\" on.';

  @override
  String get iphoneStepAlwaysTitle => 'Location always (recommended)';

  @override
  String get iphoneStepAlwaysText =>
      'Helps to go on sharing the location if the app was closed by itself.';

  @override
  String get iphoneStepsNeeded => 'Steps 1 and 2 needed';

  @override
  String get stepsNeeded => 'Steps 1–6 needed';

  @override
  String get leaveKioskTitle => 'End “only Buspilot Crew”?';

  @override
  String get leaveKioskBody =>
      'Other apps and the phone settings can be used again. It stays off after a restart until it is started again.';

  @override
  String get leaveKioskButton => 'End';

  @override
  String kioskProblem(String detail) {
    return 'Could not change it: $detail';
  }

  @override
  String get kioskAndroidOnly => 'This works on Android phones only.';

  @override
  String get settingsNotOpened =>
      'Could not open the settings. Please try again, or ask the office.';

  @override
  String get tileLocation => 'Location';

  @override
  String get valueAllowed => 'Allowed';

  @override
  String get valueNotAllowed => 'Not allowed';

  @override
  String get valueOff => 'Off';

  @override
  String get tileConnection => 'Connection';

  @override
  String get valueOnline => 'Online';

  @override
  String get valueOffline => 'Offline';

  @override
  String get valueCharging => 'Charging';

  @override
  String get valueFull => 'Full';

  @override
  String get tileBackground => 'Screen off';

  @override
  String get valueRuns => 'Keeps running';

  @override
  String get valueRestricted => 'May stop';

  @override
  String get tileLastSent => 'Location last sent';

  @override
  String get valueNotSharing => 'Not sharing now';

  @override
  String get valueSendFailed => 'Last try didn\'t get through';

  @override
  String agoSeconds(int n) {
    return '$n s ago';
  }

  @override
  String agoMinutes(int n) {
    return '$n min ago';
  }

  @override
  String agoHours(int n) {
    return '$n h ago';
  }

  @override
  String atTime(String time) {
    return 'at $time';
  }

  @override
  String get tileWaiting => 'Waiting to send';

  @override
  String waitingCount(int n) {
    return '$n';
  }

  @override
  String get tileNeedsHelp => 'How to fix';

  @override
  String get tileDetails => 'Tap for details';

  @override
  String appVersionLine(String version) {
    return 'App version $version';
  }

  @override
  String get phoneCodeLabel => 'Device code for the office';

  @override
  String get copyTooltip => 'Copy';

  @override
  String get copiedMessage => 'Copied.';

  @override
  String get fixLocationWhy =>
      'Without location, riders cannot see where the bus is. Please allow it “all the time”.';

  @override
  String get fixLocationOffWhy =>
      'Location is switched off on this device. Please switch it on in the settings.';

  @override
  String get fixOfflineWhy =>
      'This device is not connected to the internet right now. Please check mobile data or Wi-Fi. The app sends again by itself once it is connected.';

  @override
  String get fixBackgroundWhy =>
      'To save battery, the phone may stop the app when the screen is off. Please let it keep running, so riders keep seeing the bus.';

  @override
  String get fixSendFailedWhy =>
      'The last location did not get through. When the device is online, the app tries again by itself.';

  @override
  String get allowRunningButton => 'Allow';

  @override
  String get oneBusActive => 'This phone shows only Buspilot Crew.';

  @override
  String get oneBusChange => 'Change';

  @override
  String get oneBusTitle => 'This phone for one bus';

  @override
  String get oneBusSubtitle =>
      'Show only Buspilot Crew on a phone that stays in the bus';

  @override
  String get oneBusIntro =>
      'For a phone that always stays in the same bus. The office sets this up once.';

  @override
  String get oneBusWhatApps =>
      'The phone shows only Buspilot Crew. Other apps and the phone settings cannot be opened.';

  @override
  String get oneBusWhatBootOwner =>
      'When the phone is switched on, Buspilot Crew starts by itself.';

  @override
  String get oneBusWhatBootPinned =>
      'Without the office\'s full setup, the app is only pinned to the screen: Android\'s own gesture can unpin it, and after switching the phone on, open Buspilot Crew yourself.';

  @override
  String get oneBusWhatLeave =>
      'To end it, come back here and press and hold the “End” button.';

  @override
  String get oneBusStart => 'Start';

  @override
  String get oneBusInactive =>
      'Not started. Other apps can be used on this phone.';

  @override
  String introStepOf(int n, int total) {
    return 'Step $n of $total';
  }

  @override
  String get introStart => 'Get started';

  @override
  String get introNext => 'Next';

  @override
  String get introLater => 'Later';

  @override
  String get introGo => 'Let\'s go';

  @override
  String get introWelcomeTitle => 'Welcome to Buspilot Crew';

  @override
  String get introWelcomeBody =>
      'While you drive, this app shows riders where the bus is, so they know when it comes. Only while you drive.';

  @override
  String get introPrivacyTitle => 'Your privacy';

  @override
  String get introPrivacyOnlyDrive =>
      'Your device shares the bus location only during today\'s drive.';

  @override
  String get introPrivacyNotHome => 'Never at home, and never after work.';

  @override
  String get introPrivacyNotYou => 'It follows the bus, not you as a person.';

  @override
  String get introConnectTitle => 'Connect this device to your office';

  @override
  String get introNoCode => 'I don\'t have a code';

  @override
  String get introNoCodeBody =>
      'Please ask your office to show you the code for setting up the app. In Buspilot Office it is under “Connect a phone”. You only scan it; there is nothing to type.';

  @override
  String introHello(String name) {
    return 'Welcome, $name';
  }

  @override
  String get introHelloNoName => 'Welcome';

  @override
  String get introLocationTitle => 'Location “all the time”';

  @override
  String get introLocationWhy =>
      'So that riders do not lose the bus when your screen is off. They see it only during the drive.';

  @override
  String get introLocationOnTitle => 'Switch location on';

  @override
  String get introLocationOnWhy =>
      'Location is switched off on this device. Riders can see the bus only when it is on.';

  @override
  String get introMotionTitle => 'Movement';

  @override
  String get introMotionWhy =>
      'The phone notices when the bus is parked and saves battery.';

  @override
  String get introNotificationsTitle => 'Notifications';

  @override
  String get introNotificationsWhy =>
      'Shows that the drive is on, and messages from the office.';

  @override
  String get introBackgroundTitle => 'Keep running with the screen off';

  @override
  String get introBackgroundWhy =>
      'So that saving battery does not stop the app during the drive.';

  @override
  String get introAllowed => 'Allowed. Thank you.';

  @override
  String get introPracticeTitle => 'Try it once';

  @override
  String get introPracticeBody =>
      'Before a drive, the app checks that your device is ready. It looks like this. Nothing goes to the office now.';

  @override
  String get introPracticeLater =>
      'When you start a drive, it also checks that the bus position arrives and that riders can see the bus.';

  @override
  String get introMorningTitle => 'How a drive goes';

  @override
  String get introMorningBody => 'Four steps. The app guides you each time.';

  @override
  String get introMorningOpen => 'Open Buspilot Crew.';

  @override
  String get introMorningStart => 'Press “Start the drive” on your bus.';

  @override
  String get introMorningCheck => 'Answer the check before you leave.';

  @override
  String get introMorningEnd => 'Drive. At the end, press “End the drive”.';

  @override
  String get howItWorksMenu => 'How it works';

  @override
  String get oneBusStartTitle => 'Show only Buspilot Crew on this phone?';

  @override
  String get oneBusStartBody =>
      'This changes the phone for everyone who uses it. You can end it again on this screen.';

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
  String get longPressToLeaveKiosk => 'Press and hold to end.';

  @override
  String get leaveKioskLongPressButton => 'End (press and hold)';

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
  String get setupTitle => 'Set up this device';

  @override
  String get startTitle => 'Sign in to start';

  @override
  String get startIntro =>
      'Sign in with the email address your office registered for you. We send you a code by email.';

  @override
  String get startSignInButton => 'Sign in with email';

  @override
  String get startSharedTitle => 'A device for several drivers';

  @override
  String get startSharedBody =>
      'A device that stays at the office for several drivers is set up with the QR code from your office. Open Buspilot Office on a computer, go to “Connect a phone”, and scan the QR code shown there.';

  @override
  String get pickOperatorTitle => 'Choose your operator';

  @override
  String get pickOperatorBody =>
      'Your account is registered with more than one operator. Choose the one to use on this device. You can change it later with “Set up again”.';

  @override
  String get noOperatorTitle => 'Not registered yet';

  @override
  String noOperatorBody(String email) {
    return '$email is not registered with an operator yet. Please ask your office to invite you to Buspilot.';
  }

  @override
  String get noOperatorBodyNoEmail =>
      'This account is not registered with an operator yet. Please ask your office to invite you to Buspilot.';

  @override
  String get setupIntro =>
      'Open Buspilot Office on a computer, go to “Connect a phone”, and scan the QR code shown there.';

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
      'The same values as in the setup code. Your office can tell you what to enter.';

  @override
  String get setupSupabaseUrl => 'Address for sign-in';

  @override
  String get setupSupabaseKey => 'Access code for devices';

  @override
  String get setupTraccarUrl => 'Address for the bus location';

  @override
  String get setupOperatorId => 'Operator number';

  @override
  String get setupDedicatedTitle => 'Device that stays in one bus';

  @override
  String get setupDedicatedBody =>
      'For a device that always stays in the same bus and shares its location without sign-in. You set it up with a code from your office.';

  @override
  String get setupDedicatedButton => 'Use without sign-in';

  @override
  String get setupConfirmTitle => 'Set up this device?';

  @override
  String setupConfirmBody(String operator) {
    return 'This device will be used for $operator.';
  }

  @override
  String get setupConfirmBodyNoName =>
      'This device will be set up for the operator in the code.';

  @override
  String setupConfirmAddresses(String hosts) {
    return 'This code connects to:\n$hosts\nIf you do not know this address, do not set up the device; check with your office.';
  }

  @override
  String get setupConfirmButton => 'Set up';

  @override
  String get phonePersonal => 'Personal device';

  @override
  String get phonePersonalBody => 'Stays signed in.';

  @override
  String get phoneShelf => 'Shared device';

  @override
  String get phoneShelfBody => 'Signs out at the end of each drive.';

  @override
  String get setupErrNotSetupCode =>
      'This is not the device setup code. Please scan the code from your office.';

  @override
  String get setupErrNewerVersion =>
      'This code needs a newer version of the app. Please update the app.';

  @override
  String get setupErrInvalid =>
      'Something is missing or not quite right. Please check it, or ask your office.';

  @override
  String get setupErrSecretKey =>
      'This code is not meant for devices. Please ask your office for the device setup code.';

  @override
  String get setupErrInsecure =>
      'This address cannot be used. Please ask your office for the device setup code.';

  @override
  String get setupErrOtherService =>
      'This code cannot be used with this app. It is for another service. Please ask your office for a new code.';

  @override
  String get setupErrOtherAddress =>
      'This address cannot be used with this app. Please check with your office.';

  @override
  String get setUpAgainMenu => 'Set up again';

  @override
  String get cameraPermissionDenied =>
      'Camera access is off. Allow it in the device\'s settings to scan the code.';

  @override
  String get cameraUnavailable =>
      'The camera cannot be used right now. You can enter the values by hand instead.';

  @override
  String get cameraBesideApp =>
      'The camera does not work while another app is open beside Crew. Show Crew on the whole screen to use it.';

  @override
  String get codePasteHint =>
      'This screen has no camera. Paste or type the code\'s text here.';

  @override
  String get codePasteLabel => 'Code';

  @override
  String get codePasteUse => 'Use this code';

  @override
  String get signInTitle => 'Sign in';

  @override
  String get signInIntro =>
      'Sign in with the email address your office registered for you. We send you a code by email. No password needed.';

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
  String get appReviewMenu => 'Sign in for app review';

  @override
  String get appReviewLink => 'For app store reviewers only (not for drivers)';

  @override
  String get appReviewIntro =>
      'Only for app store review, with the demo account from the review instructions. Everyone else signs in with the code sent by email.';

  @override
  String get appReviewRateLimited => 'Please wait a minute, then try again.';

  @override
  String get passwordLabel => 'Password';

  @override
  String get appReviewWrong =>
      'The email address or password is not right. Please check them and try again.';

  @override
  String get signOutMenu => 'Sign out';

  @override
  String get myNameMenu => 'Your name';

  @override
  String get nameAskTitle => 'Please enter your name';

  @override
  String get nameAskBody =>
      'The office sees it in the staff list and the shift log. You can change it later under “Your name” in the menu.';

  @override
  String get nameEditBody =>
      'The office sees it in the staff list and the shift log.';

  @override
  String get nameField => 'Name';

  @override
  String get nameHint => 'For example: Taro Yamada';

  @override
  String get nameLater => 'Later';

  @override
  String get nameTooLong => 'Please use at most 60 characters.';

  @override
  String get nameSaveFailed =>
      'Your name could not be saved. Please try again where the signal is better.';

  @override
  String get nameRefused =>
      'The name has characters that cannot be used. Please check it.';

  @override
  String get greetingMorning => 'Good morning';

  @override
  String get greetingDay => 'Hello';

  @override
  String get greetingEvening => 'Good evening';

  @override
  String greetingName(String greeting, String name) {
    return '$greeting, $name';
  }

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
    return 'Start the drive on $vehicle';
  }

  @override
  String get lastDriven => 'Last time';

  @override
  String get vehicleHasTracker => 'Has its own tracker';

  @override
  String get noVehicles =>
      'No vehicles are assigned to you yet. Your office can add them. You can still join a driver below.';

  @override
  String get joinTitle => 'Assistant';

  @override
  String get joinBody =>
      'Ride along with a driver as an assistant. This device does not share the location.';

  @override
  String get joinButton => 'Join a driver';

  @override
  String get joinScanTitle => 'Scan the driver\'s code';

  @override
  String get joinScanHint =>
      'On the driver\'s device, open “Add an assistant” and scan the code shown there.';

  @override
  String get joinNotJoinCode =>
      'This code doesn\'t work here. Ask the driver to open “Add an assistant”.';

  @override
  String get joinPickBody => 'Choose the bus you are riding on.';

  @override
  String joinDriver(String name) {
    return 'Driver: $name';
  }

  @override
  String get joinNone => 'There is no bus to join right now.';

  @override
  String get joinMissing =>
      'Your bus is not here? Pull down to update the list, or scan the code on the driver\'s device.';

  @override
  String joinConfirmTitle(String vehicle) {
    return 'Join $vehicle?';
  }

  @override
  String get joinConfirmBody =>
      'You ride along as an assistant. The driver stays the same and can see that you joined.';

  @override
  String get joinConfirmButton => 'Join';

  @override
  String get joinShiftEnded => 'This drive has ended.';

  @override
  String get joinNeedsCode =>
      'To join this bus, please scan the code on the driver\'s device.';

  @override
  String get permissionsNeededForShift =>
      'To start, please allow this device to use its location.';

  @override
  String get takeoverTitle => 'This vehicle is already on the road';

  @override
  String takeoverBody(String vehicle, String driver, String time) {
    return '$driver has been driving $vehicle since $time. Take over?';
  }

  @override
  String takeoverPhoneBody(String vehicle, String driver, String time) {
    return '$driver is still using this device for $vehicle, since $time. End that and start yours?';
  }

  @override
  String get takeoverButton => 'Take over';

  @override
  String get startBlockedTitle => 'Please contact the office';

  @override
  String get startBlockedBody =>
      'Thank you for doing the check. Before you start, the office will go through it with you. Please give them a call; they will tell you what happens next.';

  @override
  String get checklistTitle => 'Check';

  @override
  String get alcoholTitleBefore => 'Before driving';

  @override
  String get alcoholTitleAfter => 'After driving';

  @override
  String get checklistSend => 'Send';

  @override
  String get checklistAnswerAll =>
      'When every item without “(optional)” has an answer, you can send.';

  @override
  String get checklistOptional => '(optional)';

  @override
  String get checklistNumberHint => 'Number';

  @override
  String get checklistPhotoTake => 'Take a photo';

  @override
  String get checklistPhotoTakeMore => 'Take another photo';

  @override
  String get checklistPhotoNone => 'No photo this time';

  @override
  String get checklistPhotoRemove => 'Remove this photo';

  @override
  String get checklistPhotoSends =>
      'Photos are sent by themselves. Without signal they are sent later.';

  @override
  String get checklistPhotoNoCamera =>
      'This screen cannot take photos. You can send the check without one.';

  @override
  String get photosWaiting =>
      'The photos of your check are sent by themselves when there is signal. You don\'t need to do anything.';

  @override
  String get photoHint =>
      'Show the part you are checking. Please leave people\'s faces out where you can.';

  @override
  String get photoShutter => 'Take the photo';

  @override
  String get photoPreparing => 'Preparing the photo…';

  @override
  String get photoUse => 'Use this photo';

  @override
  String get photoAgain => 'Take it again';

  @override
  String get photoDenied =>
      'The app may not use the camera. You can allow it in the device\'s settings. You can also send the check without a photo.';

  @override
  String get photoUnavailable =>
      'The camera cannot be used right now. You can send the check without a photo.';

  @override
  String get photoSettings => 'Open the device\'s settings';

  @override
  String get photoBack => 'Back to the check';

  @override
  String photoNumber(int number) {
    return 'Photo $number';
  }

  @override
  String get checklistItemFails => 'Noted. The office will see this answer.';

  @override
  String get checklistItemBlocks =>
      'Noted. With this answer, the office will talk with you before you start.';

  @override
  String get checklistFailedNote =>
      'Sent. Some answers need a look from the office; they will contact you if needed.';

  @override
  String get checklistSent => 'Check sent.';

  @override
  String get answerYes => 'Yes';

  @override
  String get answerNo => 'No';

  @override
  String get shiftTitle => 'Today\'s drive';

  @override
  String get shiftRoleDriver => 'Driver';

  @override
  String get shiftRoleAssistant => 'Assistant';

  @override
  String shiftSince(String time) {
    return 'Since $time';
  }

  @override
  String get shiftTrackingOn => 'This device shares the bus location.';

  @override
  String get shiftTrackingRough =>
      'The bus location is only rough right now, so riders may not see the bus exactly where it is. The drive goes on as usual.';

  @override
  String get shiftTrackingFailed =>
      'The bus location is not shared yet. Tap “Fix” to allow it.';

  @override
  String get shiftTrackingCar => 'The bus location from the car is shared.';

  @override
  String get shiftTrackingCarSilent =>
      'The car is not sending its location right now. It is shared again as soon as the car sends it.';

  @override
  String get shiftTrackedByOtherPhone =>
      'The driver\'s device shares the bus location.';

  @override
  String get shiftNoTracking =>
      'This bus sends its location by itself. This device does not share it.';

  @override
  String get beforeTripButton => 'Check before a trip';

  @override
  String get noBeforeTripChecklists =>
      'No checks before trips for this vehicle.';

  @override
  String get joinCodeButton => 'Add an assistant';

  @override
  String get joinCodeHint => 'Show this code to your assistant.';

  @override
  String get joinCodeTitle => 'Add an assistant';

  @override
  String get joinCodeBody =>
      'Your assistant opens “Join a driver” in Buspilot Crew and scans this code. Their device doesn\'t share the bus location.';

  @override
  String get assistantsTitle => 'Assistants';

  @override
  String assistantsCount(int count) {
    return 'Assistants: $count';
  }

  @override
  String get assistantsSeparator => ', ';

  @override
  String get assistantsNone => 'No assistant is on this drive right now.';

  @override
  String get assistantRemove => 'Remove';

  @override
  String assistantRemoveTitle(String name) {
    return 'Remove $name from this drive?';
  }

  @override
  String get assistantRemoveBody =>
      'To join again, they need the code on your phone.';

  @override
  String shiftNoLongerOn(String vehicle) {
    return 'You are no longer on the drive of $vehicle.';
  }

  @override
  String get endShiftButton => 'End the drive';

  @override
  String get leaveShiftButton => 'Stop riding along';

  @override
  String get endShiftConfirmTitle => 'End the drive?';

  @override
  String get endShiftConfirmBody =>
      'The end-of-drive check comes next. Then this device stops sharing the location.';

  @override
  String get leaveShiftConfirmTitle => 'Stop riding along?';

  @override
  String get leaveShiftConfirmBody => 'The driver keeps going as before.';

  @override
  String shiftEndedAutomatically(String vehicle, String time) {
    return 'Your drive with $vehicle ended automatically at $time. This device no longer shares the location.';
  }

  @override
  String shiftEndedTakeover(String vehicle, String time) {
    return 'Your drive with $vehicle was taken over at $time. This device no longer shares the location.';
  }

  @override
  String shiftEndedElsewhere(String vehicle, String time) {
    return 'Your drive with $vehicle was ended at $time. This device no longer shares the location.';
  }

  @override
  String get errNetwork =>
      'No connection right now. Please check the device\'s signal and try again.';

  @override
  String get errInvalidCode =>
      'That code did not work. Please send a new code and try again.';

  @override
  String get errRateLimited =>
      'Please wait a minute, then send the code again.';

  @override
  String get captchaHint =>
      'Please tick the box so we know you are not a robot.';

  @override
  String get errCaptchaFailed =>
      'The check did not work. Please press the button again.';

  @override
  String get errCaptchaNotSetUp =>
      'You cannot sign in with this version of the app. Please update the app, or ask your office.';

  @override
  String get errCarScreenSignIn =>
      'Signing in with an email code does not work on this screen yet. Please ask your office.';

  @override
  String get errSignedOut => 'Please sign in again.';

  @override
  String get errNotAllowed =>
      'This is not set up for you yet. Please ask your office.';

  @override
  String get errVehicleInactive =>
      'This vehicle is not in use right now. Please pick another one or ask your office.';

  @override
  String get errDeviceRefused =>
      'This device cannot be used for this vehicle yet. Please ask your office.';

  @override
  String get joinCodeOld =>
      'This code can no longer be used. If you are still on the bus, please ask the driver to show the code again.';

  @override
  String get errTryAgain => 'Please try again.';

  @override
  String get errServer =>
      'That did not work this time. Please try again in a moment; if it happens again, contact your office.';

  @override
  String get errServerBusy =>
      'Buspilot can\'t be reached right now. Please try again in a moment.';

  @override
  String get errAnswerTooLong =>
      'One of your answers is too long. Please make it shorter, then press Send again.';

  @override
  String get errLimitToday =>
      'This cannot be saved today. Please tell your office.';

  @override
  String get errLimitReached =>
      'This cannot be saved. Please tell your office.';

  @override
  String get endShiftConfirmBodyNoTracking =>
      'The end-of-drive check comes next.';

  @override
  String get checklistWhileStopped =>
      'Please do this while the vehicle is stopped.';

  @override
  String get checklistChanged =>
      'The office has just changed this check. Please answer it again.';

  @override
  String get alcoholYes => 'Yes, that\'s right';

  @override
  String get alcoholNo => 'No, that\'s not right';

  @override
  String get alcoholAddReading => 'Add a detector reading (optional)';

  @override
  String get alcoholNotedTitle => 'Noted. Thank you.';

  @override
  String get alcoholNotedNo =>
      'The drive cannot start right now. Please contact the office; they will tell you what happens next.';

  @override
  String get alcoholNotedReading =>
      'The reading is above 0.00, so the drive cannot start right now. Please contact the office; they will tell you what happens next.';

  @override
  String get alcoholNotedFull =>
      'With these answers, the drive cannot start right now. Please contact the office; they will tell you what happens next.';

  @override
  String get alcoholAnswerAgain => 'If this was a mistake, answer again';

  @override
  String get alcoholRecordDriver => 'Driver';

  @override
  String get alcoholRecordVehicle => 'Vehicle';

  @override
  String get alcoholRecordTime => 'Date and time';

  @override
  String get checklistCheckNumber =>
      'Please check the number (for example 0.00).';

  @override
  String get alcoholNoConfirmSend => 'Send “No”';

  @override
  String get alcoholNoConfirmBody =>
      'This answer is kept in the record, and the office will look at it.';

  @override
  String get alcoholNoConfirmTitle => 'Send “No”?';

  @override
  String get alcoholPrefilled =>
      'Same as last time. Change it if it is different.';

  @override
  String get startBlockedAnswerAgain =>
      'If you answered “No” by mistake, answer again';

  @override
  String personName(String name) {
    return '$name';
  }

  @override
  String get setUpAgainConfirmTitle => 'Set up this device again?';

  @override
  String get setUpAgainConfirmBody =>
      'This device stops sharing the location until it is set up again.';

  @override
  String notStaffBodyNoName(String email) {
    return '$email is not set up for this operator yet. Please ask your office to invite you, or sign out and use another account.';
  }

  @override
  String get fixedErrShiftCode =>
      'This code is for devices where staff sign in. Scan the code of this bus instead.';

  @override
  String get fixedScanTitle => 'Code of the bus';

  @override
  String get fixedScanHint =>
      'Point the camera at the bus\'s code in Buspilot Office.';

  @override
  String get fixedShiftCodeTitle =>
      'This code is for devices where staff sign in';

  @override
  String get fixedShiftCodeBody =>
      'For a device that stays in one bus, open Vehicles in Buspilot Office and press the QR code button of that bus. Then scan the code that appears.';

  @override
  String get fixedShiftCodeUseSignIn => 'Use with sign-in instead';

  @override
  String get fixedTitle => 'Device that stays in one bus';

  @override
  String get fixedIntro =>
      'This device always stays in the same bus. It shares the bus location without anyone signing in.';

  @override
  String get fixedHowTo =>
      'At the office, open Buspilot Office on a computer, go to Vehicles and press the QR code button of this bus. Then scan the code that appears.';

  @override
  String get fixedScanButton => 'Scan the code from the office';

  @override
  String get fixedAdvancedTitle => 'Advanced (for the Buspilot team)';

  @override
  String get fixedAdvancedBody =>
      'Enter the address and the ID by hand in the settings. Only needed without a code.';

  @override
  String get fixedManualButton => 'Enter by hand';

  @override
  String get fixedDoneTitle => 'All set';

  @override
  String fixedDoneBody(String vehicle) {
    return 'This device is now set up for $vehicle.';
  }

  @override
  String get fixedDoneBodyNoName => 'This device is now set up for the bus.';

  @override
  String get fixedDoneNext =>
      'Leave it in the bus and press \"Start tracking\".';

  @override
  String fixedThisPhone(String vehicle) {
    return 'This is the device of $vehicle';
  }

  @override
  String get fixedMissingTitle => 'The bus settings are missing';

  @override
  String get fixedMissingBody => 'Scan the code from the office again.';

  @override
  String get fixedScanShort => 'Scan';

  @override
  String get fixedUpdateBody =>
      'Ask the office to show this bus\'s code, and scan it again. Until then the location is shared as before.';

  @override
  String get settingsFixFields =>
      'Some entries are missing or not right. They are marked in red.';

  @override
  String get settingsUnsavedTitle => 'Save the changes?';

  @override
  String get settingsUnsavedBody =>
      'You changed settings that are not saved yet.';

  @override
  String get settingsDiscardButton => 'Don\'t save';

  @override
  String get settingsScanAgain =>
      'Missing. Scan the code from the office again.';

  @override
  String get fixedDoneSending =>
      'The location is being shared with the new settings.';

  @override
  String get fixedScanAgainShort => 'Scan again';

  @override
  String get settingsSaveFailed =>
      'The settings could not be saved. Please try again.';

  @override
  String get checkTitle => 'Device check';

  @override
  String get checkLocation => 'Location';

  @override
  String get checkConnection => 'Connection';

  @override
  String get checkBattery => 'Battery';

  @override
  String get checkReceived => 'Buspilot receives your bus';

  @override
  String get checkTrip => 'Today\'s trip';

  @override
  String checkTripToday(String name) {
    return 'Today: $name';
  }

  @override
  String checkTripTodayAt(String name, String time) {
    return 'Today: $name, $time';
  }

  @override
  String get checkRiders => 'Riders can see your bus';

  @override
  String get checkFixLocation =>
      'Allow Buspilot to use your location all the time.';

  @override
  String get checkFixConnection =>
      'No connection. Move to a place with signal, or turn on mobile data.';

  @override
  String get checkFixBatteryLow => 'Charge the device.';

  @override
  String get checkFixBatteryBackground =>
      'Let Buspilot keep running when the screen is closed.';

  @override
  String get checkFixNotReceived =>
      'Your position does not arrive. Try again, or call the office.';

  @override
  String get checkFixBusPhone =>
      'The bus\'s position isn\'t arriving yet. Please tell the driver or the office.';

  @override
  String get checkFixNoTrip =>
      'No trip planned for this bus right now. Riders won\'t get alerts.';

  @override
  String get checkFixNoTripLeft =>
      'This bus\'s trips are done for today. Riders won\'t get alerts.';

  @override
  String get checkFixOtherVehicles =>
      'Today\'s trips are set for other buses. If that\'s not right, please tell the office.';

  @override
  String get checkFixRiders =>
      'Riders can\'t see this trip. Please tell the office.';

  @override
  String get checkOpenSettings => 'Open settings';

  @override
  String get checkAllow => 'Allow';

  @override
  String get checkAllSet => 'All set. Riders can see your bus.';

  @override
  String get checkAllSetShort => 'All set.';

  @override
  String checkThingsToFix(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count things to fix',
      one: 'One thing to fix',
    );
    return '$_temp0';
  }

  @override
  String get checkRunning => 'Checking…';

  @override
  String get checkOnTrip =>
      'The bus is on a trip. Check again when it has stopped.';

  @override
  String get checkDone => 'Done';

  @override
  String get checkAgain => 'Check again';

  @override
  String get checkStateOk => 'OK';

  @override
  String get checkStateWarn => 'Needs a look';

  @override
  String get checkRowTitle => 'Device check';

  @override
  String get checkRowOk => 'All set';

  @override
  String get checkRowWarn => 'Something to fix';

  @override
  String get checkRowHint =>
      'Location, connection and whether riders can see your bus';

  @override
  String get checkFixService =>
      'Buspilot can\'t check right now. Try again in a moment, or tell the office.';

  @override
  String get roadTitle => 'On the road';

  @override
  String get roadShiftDetails => 'Shift details';

  @override
  String get roadOpen => 'On-the-road screen';

  @override
  String get roadOpenHint => 'Next stop and the plan';

  @override
  String get roadNextStop => 'Next stop';

  @override
  String get roadNextStops => 'Next stops';

  @override
  String get roadAnyOrder => 'In any order';

  @override
  String get roadAnyOrderAhead => 'In any order';

  @override
  String get roadWait => 'Wait here';

  @override
  String get roadGo => 'Go when ready';

  @override
  String get roadLastStop => 'Last stop';

  @override
  String get roadToFirstStop => 'First stop';

  @override
  String roadStopsLeft(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count more stops',
      one: '1 more stop',
      zero: 'No more stops',
    );
    return '$_temp0';
  }

  @override
  String roadTo(String name) {
    return 'To $name';
  }

  @override
  String roadStopNumber(int number) {
    return 'Stop $number';
  }

  @override
  String get roadRiders => 'Riders can see your bus';

  @override
  String get roadPositionMissing =>
      'Your position is not arriving. Please tell the office when you stop.';

  @override
  String get roadOffRoute =>
      'Off the usual route. Riders see the last expected times.';

  @override
  String get roadOffline => 'No connection. The screen updates by itself.';

  @override
  String get shiftKeptOffline =>
      'No connection. Your shift as last loaded; the screen updates by itself.';

  @override
  String get checkInKeptOnly =>
      'No connection right now. This is what was last loaded on this device.';

  @override
  String get errStartNotSent =>
      'This works once the start of your drive has been sent. You can drive on as usual.';

  @override
  String get checkInKept =>
      'No connection right now. This is what was last loaded on this device. You can start driving as usual; it will be sent when there is signal.';

  @override
  String get checkInNotLoaded =>
      'No connection right now. Your buses are not on this device yet. They appear here once there is signal.';

  @override
  String get startNeedsSignal =>
      'No connection right now. The checks for this bus are not on this device yet. The drive can start once there is signal.';

  @override
  String get shiftStartWaiting =>
      'Your drive has started. It will be sent when there is signal.';

  @override
  String get shiftStartRefused =>
      'The office needs to look at the record of one of your drives. It is kept on this device. Please mention it to the office after the drive.';

  @override
  String get shiftStartUndelivered =>
      'A drive you started without signal could not be sent. Please tell the office.';

  @override
  String get shiftEndWaiting =>
      'Your drive has ended. It will be sent when there is signal.';

  @override
  String get shiftLeaveWaiting =>
      'You stopped riding along. It will be sent when there is signal.';

  @override
  String get endCheckUndelivered =>
      'One of your checks could not be sent. Please tell the office.';

  @override
  String get checklistFailedQueuedNote =>
      'Saved on this device. Some answers need a look from the office; they will see them once there is signal.';

  @override
  String positionsKept(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$n positions kept, sent when there is signal.',
      one: '1 position kept, sent when there is signal.',
    );
    return '$_temp0';
  }

  @override
  String get roadSignedOut =>
      'This screen is not updating right now. The drive and the bus location go on as usual.';

  @override
  String get shiftSignInLater =>
      'You were signed out. The drive and the bus location go on as usual. Please sign in after your drive.';

  @override
  String get shiftBusScreenLater =>
      'This screen lost its link to the office. The drive and the bus location go on as usual. Please tell the office after your drive.';

  @override
  String get signInStoppedTitle => 'Is the bus stopped?';

  @override
  String get signInStoppedBody =>
      'Please sign in only while the bus is stopped. After your drive is fine too.';

  @override
  String get errOtherPersonsShift =>
      'Someone else\'s drive is still open on this device. Go back to the drive and end it, then you can sign in.';

  @override
  String get signInBackToDrive => 'Back to the drive';

  @override
  String get signInDriveGoesOn =>
      'The drive and the bus location go on while you sign in.';

  @override
  String get signInEndWaits =>
      'The end of a drive is saved on this device. It goes to the office when the same person signs in.';

  @override
  String get roadOfflineFollowing =>
      'No connection. The next stop is shown from this device\'s location.';

  @override
  String roadOfflineKept(String time) {
    return 'No connection. Shown as of $time. The screen updates by itself.';
  }

  @override
  String roadStripLabel(int passed, int total) {
    return '$passed of $total stops done';
  }

  @override
  String roadStopsDone(int count) {
    return '$count done';
  }

  @override
  String roadMoreStops(int count) {
    return '…+$count';
  }

  @override
  String get roadDashLocationOk => 'Location: OK';

  @override
  String get roadDashLocationWaiting => 'Location: waiting';

  @override
  String get roadDashConnectionOk => 'Connection: OK';

  @override
  String get roadDashConnectionWaiting => 'Connection: waiting';

  @override
  String get roadDashRidersWaiting => 'Riders can\'t see the bus yet';

  @override
  String get roadDashOpenCheck => 'Open the device check';

  @override
  String get roadDashRidersUnknown => 'Riders: checking';

  @override
  String roadPlannedArrival(String time) {
    return 'planned $time';
  }

  @override
  String roadDeparts(String time) {
    return 'departs $time';
  }

  @override
  String get roadListDone => 'Left';

  @override
  String get roadListPassed => 'Passed without stopping';

  @override
  String get roadListHere => 'The bus is here';

  @override
  String get roadListOnTheWay => 'On the way';

  @override
  String roadListOnTheWayTo(String name) {
    return 'On the way to $name';
  }

  @override
  String get roadViewDriving => 'Next stop';

  @override
  String get roadViewStops => 'All stops';

  @override
  String get roadViewMap => 'Map';

  @override
  String get roadMapNone => 'No map for this trip.';

  @override
  String get roadMapHeadingUp => 'Direction of travel up';

  @override
  String get roadMapNorthUp => 'North up';

  @override
  String get roadMapOverview => '3D, wide';

  @override
  String get roadMapClose => '3D, close';

  @override
  String roadMapView(String view) {
    return 'Map view: $view. Tap for the next one.';
  }

  @override
  String otherBusTripsBody(String vehicle) {
    return 'Today\'s trips are on $vehicle. Drive $vehicle?';
  }

  @override
  String otherBusPlanBody(String vehicle) {
    return 'Today\'s plan is $vehicle. Drive $vehicle?';
  }

  @override
  String otherBusKeepNote(String vehicle) {
    return 'Using $vehicle today, for example as a spare bus? Then keep it; that\'s fine.';
  }

  @override
  String otherBusDrive(String vehicle) {
    return 'Drive $vehicle';
  }

  @override
  String otherBusKeep(String vehicle) {
    return 'Keep $vehicle';
  }

  @override
  String get changeBusButton => 'Change bus';

  @override
  String get changeBusHint => 'When you drive another bus';

  @override
  String get changeBusTitle => 'Change bus';

  @override
  String get changeBusBody =>
      'Choose the bus you drive now. The drive goes on, and your alcohol check still counts. If this bus has its own check, it comes next.';

  @override
  String get changeBusTodayTrips => 'Today\'s trips';

  @override
  String get changeBusNoOther => 'There is no other bus you can choose.';

  @override
  String changeBusDone(String vehicle) {
    return 'You are on $vehicle now.';
  }

  @override
  String get permissionsNeededForChange =>
      'To share this bus\'s location, the device needs the location permission. The drive goes on as it was.';

  @override
  String get changeBlockedBody =>
      'Thank you for doing the check. Before you change the bus, the office will go through it with you. Please give them a call; they will tell you what happens next.';

  @override
  String get updateRequiredTitle => 'Please update the app';

  @override
  String get updateRequiredBody =>
      'This version can no longer be used. Please update the app in the Play Store.';

  @override
  String get updateRequiredButton => 'Open the Play Store';

  @override
  String get updateRequiredHelp =>
      'If you cannot update, please ask your office.';

  @override
  String get updateStoreNotOpened =>
      'The Play Store did not open. Please open it from the home screen and search for Buspilot Crew.';

  @override
  String get updateAvailableBody =>
      'A new version of the app is available. You can update it when it is convenient.';

  @override
  String get updateAvailableButton => 'Update';

  @override
  String get whatsNewMenu => 'What\'s new';

  @override
  String get whatsNewNewer => 'A new version is available';

  @override
  String get whatsNewNotOpened =>
      'The page did not open. Please try again later.';

  @override
  String get bookingToday => 'Today\'s booking';

  @override
  String get bookingNoVehicleName => 'Vehicle';

  @override
  String get bookingKept =>
      'Last loaded on this device; it may have changed since.';

  @override
  String get bookingNotYourVehicle =>
      'This vehicle is not on your list yet, so the drive cannot start from here. Please tell your office, or pick another vehicle below.';

  @override
  String get bookingLogAdd => 'After the trip: add a record (optional)';

  @override
  String get bookingLogDone => 'Recorded after the trip';

  @override
  String get bookingLogEdit => 'Change record';

  @override
  String get bookingLogTitle => 'After the trip';

  @override
  String get bookingLogIntro =>
      'All of this is optional. Fill in only what you know.';

  @override
  String get bookingLogKm => 'Distance';

  @override
  String get bookingLogFuel => 'Fuel added';

  @override
  String get bookingLogNotes => 'Notes';

  @override
  String get bookingLogNotesExample => 'e.g. left mirror scratched';

  @override
  String get bookingLogSave => 'Save record';

  @override
  String get bookingLogSkip => 'Not now';

  @override
  String get bookingLogSaved => 'Record saved';

  @override
  String get bookingLogNumberInvalid =>
      'Please enter a number of 0 or more, with at most one decimal (distance up to 100,000 km, fuel up to 10,000 L).';

  @override
  String get bookingLogRefused =>
      'This booking cannot get a record yet (it has not started, or it was cancelled).';

  @override
  String get bookingLogNotAllowed =>
      'Only the booking\'s driver and staff who book vehicles can record it.';

  @override
  String get bookingLogNotesTooLong =>
      'The notes are too long. Please shorten them a little.';

  @override
  String get endTripButton => 'End this trip';

  @override
  String get endTripHintPlanned => 'Before departure: the trip won\'t run';

  @override
  String get endTripHintActive => 'The trip ends where the bus is now';

  @override
  String get endTripTitlePlanned => 'Cancel this trip?';

  @override
  String get endTripTitleActive => 'End this trip here?';

  @override
  String get endTripBody =>
      'Riders who follow this trip are told that the bus won\'t come.';

  @override
  String get endTripReason => 'Reason (optional)';

  @override
  String get endTripReasonBreakdown => 'Breakdown';

  @override
  String get endTripReasonAccident => 'Accident';

  @override
  String get endTripReasonRoadClosed => 'Road closed';

  @override
  String get endTripReasonOther => 'Other';

  @override
  String get endTripBack => 'Back';

  @override
  String get endTripConfirmPlanned => 'Cancel the trip';

  @override
  String get endTripConfirmActive => 'End here';

  @override
  String get endTripDoneCancelled =>
      'The trip won\'t run. Riders who follow it are told.';

  @override
  String get endTripDoneEnded =>
      'The trip ended here. Riders who follow it are told.';

  @override
  String get endTripDoneCompleted => 'The trip is complete.';

  @override
  String get endTripAlreadyEnded => 'This trip has already ended.';

  @override
  String get endTripNotAllowed =>
      'Only the office can end this trip. Please contact the office.';

  @override
  String get roadMenuWhenStopped => 'Available when the bus has stopped.';

  @override
  String get roadOpenMaps => 'Directions in Google Maps';

  @override
  String get roadMapsTitle => 'Open Google Maps?';

  @override
  String roadMapsBody(String destination) {
    return 'Google Maps shows the way to $destination. It does not know the route of this trip and may take other roads. The bus\'s position is sent as before. To come back, open Buspilot Crew again.\n\nGoogle Maps plans routes for cars. With a large bus, watch for height and width limits.';
  }

  @override
  String get roadMapsOpen => 'Open Google Maps';

  @override
  String get roadMapsFailed => 'Google Maps could not be opened.';

  @override
  String get roadMapsLastStop => 'the last stop';

  @override
  String get endTripChanged => 'The trip has changed. Please look again.';

  @override
  String get busScreenSetupSectionTitle => 'Screen that stays in one bus';

  @override
  String get busScreenSetupSectionBody =>
      'For a tablet or the car\'s own screen in one bus. Crew tap their name on it to start a shift, without signing in. You need a code from the bus in Buspilot Office.';

  @override
  String get busScreenSetupButton => 'Use as the bus screen';

  @override
  String get busScreenSetupTitle => 'Bus screen';

  @override
  String get busScreenSetupBody =>
      'Enter the code that Buspilot Office shows for this bus\'s screen. The code works once, for 30 minutes.';

  @override
  String get busScreenCodeLabel => 'Code';

  @override
  String get busScreenConnectButton => 'Connect';

  @override
  String get busScreenConnecting => 'Connecting…';

  @override
  String get busScreenCodeInvalid =>
      'This code does not work. Check it, or make a new code in Buspilot Office.';

  @override
  String get busScreenCodeOffline =>
      'No connection. Check the internet connection and try again.';

  @override
  String get busScreenCodeFailed =>
      'The screen could not be connected. Please make a new code in Buspilot Office and try again.';

  @override
  String get busScreenPickName => 'Tap your name to start.';

  @override
  String get busScreenNoName => 'No name';

  @override
  String get busScreenAssistantOwnPhone =>
      'You are on this shift as an assistant. Please use your own phone.';

  @override
  String busScreenPlanned(String start, String end) {
    return 'Planned $start–$end';
  }

  @override
  String get busScreenNoCrew =>
      'Nobody is on this bus\'s list today. Names appear here once the office adds drivers to this bus or plans today\'s shifts in Buspilot Office.';

  @override
  String get busScreenNotOnList =>
      'This name is not on today\'s list. Please tap your name again, or ask the office.';

  @override
  String busScreenShiftOpen(String name) {
    return '$name is on a shift with this bus.';
  }

  @override
  String get busScreenShiftOpenNoName => 'Someone is on a shift with this bus.';

  @override
  String get busScreenInactive =>
      'This bus is not in use in Buspilot Office. Shifts can start once the office puts it back in use.';

  @override
  String get busScreenDisconnected =>
      'This screen is no longer connected to the bus. To use it again, make a new code in Buspilot Office and set up again.';

  @override
  String get busScreenOtherPerson => 'Back to the names';

  @override
  String get settingsLockedNote =>
      'The office sets where this device sends positions, and its ID. Only the end of the ID is shown; the token is hidden.';

  @override
  String get settingsUnlockLongPress => 'Show and change (press and hold)';

  @override
  String get settingsUnlockHint => 'Press and hold to show them.';

  @override
  String get settingsUnlockTitle => 'Show the ID and the token?';

  @override
  String get settingsUnlockBody =>
      'With them, positions can be sent for this bus. Show them only when the office asks you to. After a change, positions may stop arriving.';

  @override
  String get settingsUnlockButton => 'Show';

  @override
  String get cardSignIn => 'Sign in with your staff card';

  @override
  String get emailSignIn => 'Sign in with email';

  @override
  String get cardScanHint =>
      'Hold the QR code on your card in front of the camera.';

  @override
  String get scanLightOn => 'Turn the light on';

  @override
  String get scanLightOff => 'Turn the light off';

  @override
  String get cardPin => 'Type your 4-digit PIN.';

  @override
  String get cardStartCode => 'Type the start code from your office.';

  @override
  String get cardNewPin => 'Choose a 4-digit PIN to use from now on.';

  @override
  String get cardNewPinAgain => 'Type the same PIN once more.';

  @override
  String get cardWorking => 'Checking…';

  @override
  String cardTyped(int typed, int length) {
    return '$typed of $length digits typed';
  }

  @override
  String get cardDeleteDigit => 'Delete one digit';

  @override
  String get cardNoSignal =>
      'You can sign in once there is signal. Please wait a moment.';

  @override
  String get cardNoSignalEnded =>
      'There was no signal. Where there is signal, please scan your card again.';

  @override
  String get cardNotACard =>
      'This doesn\'t look like a staff card. Please check the card and scan it again.';

  @override
  String get cardWrongPin => 'That PIN doesn\'t match. Please try again.';

  @override
  String cardWait(int minutes) {
    String _temp0 = intl.Intl.pluralLogic(
      minutes,
      locale: localeName,
      other: 'Please try again in about $minutes minutes.',
      one: 'Please try again in about a minute.',
    );
    return '$_temp0 If you are in a hurry, call your office.';
  }

  @override
  String get cardLocked =>
      'This card can\'t be used right now. Ask your office for a start code.';

  @override
  String get cardWrongStartCode =>
      'That start code doesn\'t match. Please try again.';

  @override
  String get cardStartCodeEnded =>
      'This start code no longer works. Ask your office for a new one.';

  @override
  String get cardPinTooEasy =>
      'Please choose another one. Numbers like 1111, 1234 or 4747 and years like 1985 can\'t be used.';

  @override
  String get cardPinsDiffer =>
      'The two PINs weren\'t the same. Please choose again.';

  @override
  String get cardNotValid => 'This card doesn\'t work. Please ask your office.';

  @override
  String get cardUseEmail =>
      'Your card can\'t be used right now. You can sign in with email.';

  @override
  String get cardBusy => 'It\'s busy right now. Please try again in a moment.';

  @override
  String get cardOnceMore =>
      'That didn\'t get through. Please type it once more.';

  @override
  String get cardPhoneNotRegistered =>
      'Cards don\'t work on this device. Please sign in with email.';

  @override
  String get changePinMenu => 'Change your PIN';

  @override
  String get pinChangeIntro =>
      'First scan your staff card. Then type the PIN you use now, and choose a new one.';

  @override
  String get pinChangeScan => 'Scan your card';

  @override
  String get pinChangeOld => 'Type the 4-digit PIN you use now.';

  @override
  String get pinChangeDone =>
      'Your PIN is changed. From now on, sign in with the new one. If you were signed in with your card on another device, you are signed out there.';

  @override
  String get pinChangeNoSignal =>
      'Your PIN can be changed once there is signal. Please wait a moment.';

  @override
  String get pinChangeUnknown =>
      'We can\'t tell whether your PIN was changed. Next time, type the new PIN first. If it doesn\'t match, type the old one.';

  @override
  String get pinChangeNoPinYet =>
      'This card has no PIN yet. Sign in with the card and the start code from your office first; you choose a PIN then.';

  @override
  String get pinChangePhoneNotRegistered =>
      'Cards don\'t work on this device. Please ask your office.';

  @override
  String get signedOutIdle => 'Signed out, because no drive had started.';

  @override
  String get sharedPhoneRegistering => 'Registering this device…';

  @override
  String sharedPhoneRegistered(String name) {
    return 'This device is registered as “$name”.';
  }

  @override
  String get sharedPhoneCodeEnded =>
      'This code no longer works. Please ask your office to show a new code, then scan it.';

  @override
  String get sharedPhoneNewCodeNeeded =>
      'To use staff cards on this device after that, you need a new QR code from your office.';

  @override
  String get personalPhoneConfirmTitle => 'Change to a personal device?';

  @override
  String get personalPhoneConfirmButton => 'Change';

  @override
  String get noticesTitle => 'Notices from the office';

  @override
  String get noticesHint => 'Read what the office wrote';

  @override
  String noticesNew(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'There are $count new notices from the office.',
      one: 'There is a new notice from the office.',
    );
    return '$_temp0';
  }

  @override
  String get noticesRead => 'Read';

  @override
  String get noticesEmpty => 'No notices right now.';

  @override
  String get noticesNotLoaded =>
      'Notices can\'t be shown right now. They appear once there is signal.';

  @override
  String get noticeNew => 'New';

  @override
  String get noticeForYou => 'For you';

  @override
  String get pushChannelName => 'Notices and shifts';

  @override
  String get myShiftsTitle => 'My shifts';

  @override
  String get myShiftsHint => 'Your planned shifts for the next two weeks';

  @override
  String get myShiftsChanged => 'Your planned shifts have changed.';

  @override
  String get myShiftsChangedShort => 'Something has changed';

  @override
  String myShiftsCount(int n) {
    return 'Changed shifts: $n. They are marked below.';
  }

  @override
  String get myShiftsNotNow =>
      'Your shifts can\'t be shown right now. Please open this page again later.';

  @override
  String get myShiftsShow => 'Show';

  @override
  String get myShiftsEmpty =>
      'No shifts are planned for you in the next two weeks.';

  @override
  String get myShiftsNotLoaded =>
      'Your shifts can\'t be shown right now. They appear once there is signal.';

  @override
  String get myShiftsMayBeOld =>
      'No connection right now. These are your shifts as last loaded.';

  @override
  String get myShiftsNoBus => 'Bus not chosen yet';

  @override
  String get myShiftNew => 'New';

  @override
  String get myShiftChanged => 'Changed';

  @override
  String get myShiftCancelled => 'Cancelled';

  @override
  String myShiftBefore(String what) {
    return 'Before: $what';
  }

  @override
  String get listComma => ', ';

  @override
  String get myShiftCancelledHint => 'This shift is no longer planned for you.';

  @override
  String get pushKindsTitle => 'Notifications on your device';

  @override
  String get pushKindReminder => 'Before a shift';

  @override
  String get pushKindPlan => 'When my shifts change';

  @override
  String get pushKindsHint =>
      'Notices from the office always come. This choice is yours, on every device you sign in on; the office does not see it.';

  @override
  String get noteTitle => 'Note to the office';

  @override
  String get noteRowHint => 'Write down what happened on this drive';

  @override
  String get noteWhoReads =>
      'Only the office and the crew of this drive can read it.';

  @override
  String get noteLabel => 'Note';

  @override
  String get noteHint => 'For example: a child was picked up at school today';

  @override
  String get noteSend => 'Send to the office';

  @override
  String get noteSent => 'The note is with the office.';

  @override
  String get noteWaits =>
      'Saved on this device. It is sent once there is signal.';

  @override
  String get noteWaitingTag => 'Not sent yet';

  @override
  String get noteWaitingLater =>
      'A note to the office is still on this device. It is sent once there is signal; there is nothing to do.';

  @override
  String get noteUndelivered =>
      'A note did not reach the office. If it matters, please contact the office.';

  @override
  String get notesOfShift => 'Notes of this drive';

  @override
  String get notesNotLoaded => 'Notes already sent can\'t be shown right now.';

  @override
  String get lateButton => 'Tell riders about a delay';

  @override
  String get lateHint => 'Riders who wait for this trip get a message';

  @override
  String get lateMinutes => 'About how late?';

  @override
  String lateMinutesChoice(int minutes) {
    return '$minutes min';
  }

  @override
  String get lateReason => 'Reason';

  @override
  String get lateReasonTraffic => 'Heavy traffic';

  @override
  String get lateReasonWeather => 'Weather';

  @override
  String get lateReasonManyRiders => 'Many riders';

  @override
  String get lateReasonOther => 'Don\'t say';

  @override
  String get latePreview => 'Riders read this';

  @override
  String get lateUndoHint => 'You can stop it for 20 seconds after sending.';

  @override
  String get lateSend => 'Send';

  @override
  String lateWaits(int minutes) {
    return 'Riders will be told in a moment: about $minutes min late.';
  }

  @override
  String lateOut(String time, int minutes) {
    return 'Riders were told at $time: about $minutes min late.';
  }

  @override
  String get lateUndo => 'Don\'t send';

  @override
  String get lateWithdraw => 'Take back';

  @override
  String get lateNotSent => 'It was not sent to riders.';

  @override
  String get lateWithdrawn => 'Riders no longer see the message.';

  @override
  String get lateSwitchedOff =>
      'Only the office writes to riders here. Please contact the office.';

  @override
  String get messagesStoppedBody =>
      'The app can\'t tell right now. Please read and write only while the bus is stopped.';

  @override
  String get messagesStoppedYes => 'It is stopped';

  @override
  String get lateNoAnswer =>
      'The message may not have gone out. You can send it again.';

  @override
  String get signInNoteWaits =>
      'A note to the office is saved on this device. It goes to the office when the same person signs in within 7 days.';

  @override
  String get recordRow => 'Record a route';

  @override
  String get recordRowHint => 'Drive once so that the line shows on the map';

  @override
  String get recordRowAfterTrip => 'You can start when this trip is over.';

  @override
  String get recordTitle => 'Record a route';

  @override
  String get recordListBody =>
      'These routes have no line on the map yet. Which one do you drive?';

  @override
  String get recordListEmpty =>
      'Every route has its line on the map. There is nothing to record.';

  @override
  String get recordInReview => 'Already driven. The office checks the line.';

  @override
  String recordFromTo(String first, String last) {
    return 'From $first to $last';
  }

  @override
  String recordStartsOn(String date) {
    return 'For the new timetable from $date. You can drive it before then.';
  }

  @override
  String get recordHow =>
      'Drive your usual way once, from the first stop to the last.';

  @override
  String get recordHowPace =>
      'Drive as you always do. You can stop and wait whenever you need to.';

  @override
  String get recordHowRiders => 'Riders don\'t see this drive.';

  @override
  String get recordHowSignal =>
      'Without signal, this device keeps the way and sends it later.';

  @override
  String get recordStart => 'Start recording';

  @override
  String get recordStartHint => 'Tap it before you leave the first stop.';

  @override
  String recordHeading(String route) {
    return 'Route recording: $route';
  }

  @override
  String get recordHeadingOnly => 'Route recording';

  @override
  String get recordPlanned =>
      'The office has planned a route recording for this bus.';

  @override
  String get recordPlannedOpen => 'See how it works';

  @override
  String get recordNoLonger =>
      'This route can\'t be recorded right now. Please ask the office.';

  @override
  String get recordNeedsSignal =>
      'Starting needs signal. Please try again where there is signal.';

  @override
  String get recordEnd => 'Finish the recording';

  @override
  String get recordEndHint => 'At the last stop, or whenever you want to stop';

  @override
  String get recordCancelHint => 'The recording has not begun yet';

  @override
  String get recordCancelRow => 'Record it another time';

  @override
  String get recordEndTitle => 'Finish the recording here?';

  @override
  String get recordEndBody =>
      'The office gets the way you drove up to here. You can record this route again at any time.';

  @override
  String get recordCancelTitle => 'Leave this recording for another time?';

  @override
  String get recordCancelBody => 'Nothing has been recorded yet.';

  @override
  String get recordCancelConfirm => 'Another time';

  @override
  String get recordCancelled =>
      'The recording is taken off. You can start it again at any time.';

  @override
  String get recordThanks => 'Thank you. The office checks the line now.';

  @override
  String get recordSendingTitle => 'The way is still being sent';

  @override
  String get recordSendingBody =>
      'If you finish now, a part may be missing. You can also leave it: the recording finishes by itself when the bus leaves the last stop.';

  @override
  String get recordSendingWait => 'Wait';

  @override
  String get recordSendingAnyway => 'Finish now';

  @override
  String get recordBeginsByItself =>
      'The recording begins by itself. If another trip is planned now, it begins after that trip.';

  @override
  String get testDrivesTitle => 'Test drives';

  @override
  String get testDrivesBody =>
      'Drive any way once and mark the stops. Then drive it again as a test, or let it play by itself. It stays on this phone: riders and the office don\'t see it.';

  @override
  String get testDriveRecord => 'Record a drive';

  @override
  String get testDriveBackToRecording => 'Back to the recording';

  @override
  String get testDrivesRecorded => 'Recorded drives';

  @override
  String testDriveOf(String date) {
    return 'Drive on $date';
  }

  @override
  String testDriveKm(String km) {
    return '$km km';
  }

  @override
  String testDriveStops(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count stops',
      one: '1 stop',
    );
    return '$_temp0';
  }

  @override
  String testDriveMinutes(int count) {
    return '$count min';
  }

  @override
  String get testDriveNeedsPosition =>
      'This needs the phone\'s location. Please allow it and switch it on.';

  @override
  String get testDriveRecording => 'Recording a drive';

  @override
  String get testDriveNoticeText => 'Your location stays on this phone.';

  @override
  String get testDriveFirstLast =>
      'The first and the last stop are added by themselves.';

  @override
  String get testDriveLocating =>
      'Looking for your location. It is quicker outdoors.';

  @override
  String get testDriveStopHere => 'Stop here';

  @override
  String get testDriveWhenStanding => 'When the bus has stopped';

  @override
  String get testDriveStopMarked => 'Stop added.';

  @override
  String get testDriveStopAlready => 'There is a stop here already.';

  @override
  String get testDriveFinish => 'Finish the recording';

  @override
  String get testDriveShortTitle => 'This drive is still very short';

  @override
  String get testDriveShortBody =>
      'A drive needs at least 200 m. If you finish now, it is not kept.';

  @override
  String get testDriveGoOn => 'Go on';

  @override
  String get testDriveShortEnd => 'Finish without keeping it';

  @override
  String get testDriveNotSaved =>
      'The phone could not save this. Please try again.';

  @override
  String get testDriveAgain => 'Drive it as a test';

  @override
  String get testDriveAgainHint => 'It begins when you leave the first stop.';

  @override
  String get testDrivePlay => 'Let it play';

  @override
  String get testDrivePlayHint => 'Without driving, to look at it or show it.';

  @override
  String get testDriveStopNames => 'Stops';

  @override
  String get testDriveRename => 'Name of this drive';

  @override
  String get testDriveDelete => 'Delete this drive';

  @override
  String get testDriveDeleteTitle => 'Delete this drive?';

  @override
  String get testDriveDeleteBody =>
      'It is only on this phone and can\'t be brought back.';

  @override
  String get testDriveOn => 'Test drive';

  @override
  String get testDriveOver => 'Test drive: last stop reached';

  @override
  String get testDriveEnd => 'End test';

  @override
  String get carLoading => 'Getting ready';

  @override
  String get carNoShift => 'No shift yet';

  @override
  String get carNoShiftHint => 'Once stopped, start it on the phone.';

  @override
  String get carSendsOnly => 'No trips here';

  @override
  String get carSendsOnlyHint => 'This phone only sends the bus\'s location.';

  @override
  String get carNoTrip => 'No trip right now';

  @override
  String get carNoTripHint => 'Your trip appears here when it is due.';

  @override
  String get carOffRoute => 'Off the usual route';

  @override
  String get carTurnLeft => 'Turn left';

  @override
  String get carTurnRight => 'Turn right';

  @override
  String get carTurnSharpLeft => 'Sharp left';

  @override
  String get carTurnSharpRight => 'Sharp right';

  @override
  String get carTurnAround => 'Turn around';

  @override
  String get carPaused => 'Guidance is paused';

  @override
  String get carGoOn => 'Continue';

  @override
  String get carAboutMap => 'About the map';

  @override
  String get carChannel => 'Trip on the car\'s screen';

  @override
  String get carWayBack => 'Way back';

  @override
  String get carBack => 'Back on the route';

  @override
  String get carBackHint => 'Tap to go on with Buspilot';

  @override
  String get carDemo => 'Demo drive';

  @override
  String get carDemoEnd => 'End demo';

  @override
  String get carDemoNotNow =>
      'The demo drive works only while no shift or test drive is on.';

  @override
  String get carDemoNotYet =>
      'Buspilot is getting ready. The demo drive starts right after.';
}
