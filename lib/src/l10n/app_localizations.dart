import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_de.dart';
import 'app_localizations_en.dart';
import 'app_localizations_ja.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('de'),
    Locale('en'),
    Locale('ja'),
  ];

  /// App name; not translated.
  ///
  /// In en, this message translates to:
  /// **'Buspilot'**
  String get appTitle;

  /// Text of the permanent Android notification while tracking runs.
  ///
  /// In en, this message translates to:
  /// **'Tracking is on'**
  String get notificationText;

  /// Name of the Android notification channel, shown in the phone's notification settings.
  ///
  /// In en, this message translates to:
  /// **'Location tracking'**
  String get notificationChannelName;

  /// No description provided for @openButton.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get openButton;

  /// No description provided for @saveButton.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get saveButton;

  /// No description provided for @cancelButton.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancelButton;

  /// No description provided for @refreshButton.
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get refreshButton;

  /// No description provided for @clearButton.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get clearButton;

  /// No description provided for @doneButton.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get doneButton;

  /// No description provided for @yes.
  ///
  /// In en, this message translates to:
  /// **'yes'**
  String get yes;

  /// No description provided for @no.
  ///
  /// In en, this message translates to:
  /// **'no'**
  String get no;

  /// No description provided for @bleDebugTitle.
  ///
  /// In en, this message translates to:
  /// **'BLE tags (debug)'**
  String get bleDebugTitle;

  /// No description provided for @deviceStatusTitle.
  ///
  /// In en, this message translates to:
  /// **'Device status'**
  String get deviceStatusTitle;

  /// No description provided for @settingsTitle.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settingsTitle;

  /// No description provided for @licencesTooltip.
  ///
  /// In en, this message translates to:
  /// **'Licences'**
  String get licencesTooltip;

  /// No description provided for @permissionsMissingTitle.
  ///
  /// In en, this message translates to:
  /// **'Permissions missing'**
  String get permissionsMissingTitle;

  /// No description provided for @permissionsMissingBody.
  ///
  /// In en, this message translates to:
  /// **'Tracking cannot run without them.'**
  String get permissionsMissingBody;

  /// No description provided for @fixButton.
  ///
  /// In en, this message translates to:
  /// **'Fix'**
  String get fixButton;

  /// No description provided for @settingsIncompleteTitle.
  ///
  /// In en, this message translates to:
  /// **'Settings incomplete'**
  String get settingsIncompleteTitle;

  /// No description provided for @settingsIncompleteBody.
  ///
  /// In en, this message translates to:
  /// **'Check the server URL and the IDs.'**
  String get settingsIncompleteBody;

  /// No description provided for @trackingOn.
  ///
  /// In en, this message translates to:
  /// **'Tracking is on'**
  String get trackingOn;

  /// No description provided for @trackingOff.
  ///
  /// In en, this message translates to:
  /// **'Tracking is off'**
  String get trackingOff;

  /// No description provided for @trackingOnBody.
  ///
  /// In en, this message translates to:
  /// **'Positions go to Traccar. GPS pauses while the bus is parked.'**
  String get trackingOnBody;

  /// No description provided for @trackingOffBody.
  ///
  /// In en, this message translates to:
  /// **'Positions are not sent.'**
  String get trackingOffBody;

  /// No description provided for @startTracking.
  ///
  /// In en, this message translates to:
  /// **'Start tracking'**
  String get startTracking;

  /// No description provided for @stopTracking.
  ///
  /// In en, this message translates to:
  /// **'Stop tracking'**
  String get stopTracking;

  /// No description provided for @companionTitle.
  ///
  /// In en, this message translates to:
  /// **'Tags and device health'**
  String get companionTitle;

  /// No description provided for @companionRunning.
  ///
  /// In en, this message translates to:
  /// **'Running in the background'**
  String get companionRunning;

  /// No description provided for @companionNotRunning.
  ///
  /// In en, this message translates to:
  /// **'Not running'**
  String get companionNotRunning;

  /// No description provided for @eventsTitle.
  ///
  /// In en, this message translates to:
  /// **'Events to the Buspilot engine'**
  String get eventsTitle;

  /// No description provided for @eventsCounts.
  ///
  /// In en, this message translates to:
  /// **'{waiting} waiting · {sent} sent'**
  String eventsCounts(int waiting, int sent);

  /// No description provided for @eventsLastSent.
  ///
  /// In en, this message translates to:
  /// **'last {time}'**
  String eventsLastSent(String time);

  /// No description provided for @eventsDropped.
  ///
  /// In en, this message translates to:
  /// **'{count} dropped (queue full)'**
  String eventsDropped(int count);

  /// No description provided for @eventsNoEngine.
  ///
  /// In en, this message translates to:
  /// **'No engine URL set: events stay on the phone.'**
  String get eventsNoEngine;

  /// No description provided for @eventsRetry.
  ///
  /// In en, this message translates to:
  /// **'retry {time}'**
  String eventsRetry(String time);

  /// No description provided for @tagsTitle.
  ///
  /// In en, this message translates to:
  /// **'Tags'**
  String get tagsTitle;

  /// No description provided for @tagsNotConfigured.
  ///
  /// In en, this message translates to:
  /// **'No tag IDs set: not scanning'**
  String get tagsNotConfigured;

  /// No description provided for @tagsOnBoard.
  ///
  /// In en, this message translates to:
  /// **'{count} on board'**
  String tagsOnBoard(int count);

  /// No description provided for @batteryTitle.
  ///
  /// In en, this message translates to:
  /// **'Battery'**
  String get batteryTitle;

  /// No description provided for @needsAttention.
  ///
  /// In en, this message translates to:
  /// **'Needs attention'**
  String get needsAttention;

  /// No description provided for @deviceIdLabel.
  ///
  /// In en, this message translates to:
  /// **'Device ID'**
  String get deviceIdLabel;

  /// No description provided for @lastUploadTitle.
  ///
  /// In en, this message translates to:
  /// **'Last position upload'**
  String get lastUploadTitle;

  /// No description provided for @lastUploadNone.
  ///
  /// In en, this message translates to:
  /// **'None in the log'**
  String get lastUploadNone;

  /// No description provided for @sdkLogTitle.
  ///
  /// In en, this message translates to:
  /// **'Traccar SDK log'**
  String get sdkLogTitle;

  /// No description provided for @sdkLogEntries.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 entry} other{{count} entries}}'**
  String sdkLogEntries(int count);

  /// No description provided for @tagScanStopped.
  ///
  /// In en, this message translates to:
  /// **'stopped'**
  String get tagScanStopped;

  /// No description provided for @tagScanScanning.
  ///
  /// In en, this message translates to:
  /// **'scanning'**
  String get tagScanScanning;

  /// No description provided for @tagScanWaitingForBluetooth.
  ///
  /// In en, this message translates to:
  /// **'waiting for Bluetooth'**
  String get tagScanWaitingForBluetooth;

  /// No description provided for @tagScanLocationOff.
  ///
  /// In en, this message translates to:
  /// **'location is off'**
  String get tagScanLocationOff;

  /// No description provided for @tagScanNoPermission.
  ///
  /// In en, this message translates to:
  /// **'Nearby devices permission missing'**
  String get tagScanNoPermission;

  /// No description provided for @tagScanNotConfigured.
  ///
  /// In en, this message translates to:
  /// **'no tag IDs set'**
  String get tagScanNotConfigured;

  /// No description provided for @tagScanBusy.
  ///
  /// In en, this message translates to:
  /// **'another scan is running'**
  String get tagScanBusy;

  /// No description provided for @tagScanError.
  ///
  /// In en, this message translates to:
  /// **'scan stopped, retrying'**
  String get tagScanError;

  /// No description provided for @warningShortBatteryHot.
  ///
  /// In en, this message translates to:
  /// **'battery hot'**
  String get warningShortBatteryHot;

  /// No description provided for @warningShortFullCharge.
  ///
  /// In en, this message translates to:
  /// **'at 100 % too long'**
  String get warningShortFullCharge;

  /// No description provided for @warningShortBatteryHealth.
  ///
  /// In en, this message translates to:
  /// **'battery health'**
  String get warningShortBatteryHealth;

  /// No description provided for @serverUrlLabel.
  ///
  /// In en, this message translates to:
  /// **'Server URL'**
  String get serverUrlLabel;

  /// No description provided for @serverUrlHelper.
  ///
  /// In en, this message translates to:
  /// **'Traccar OsmAnd endpoint'**
  String get serverUrlHelper;

  /// No description provided for @deviceIdHelper.
  ///
  /// In en, this message translates to:
  /// **'Register this ID in Traccar for this bus'**
  String get deviceIdHelper;

  /// No description provided for @newRandomId.
  ///
  /// In en, this message translates to:
  /// **'New random ID'**
  String get newRandomId;

  /// No description provided for @sectionPositions.
  ///
  /// In en, this message translates to:
  /// **'Positions'**
  String get sectionPositions;

  /// No description provided for @accuracyLabel.
  ///
  /// In en, this message translates to:
  /// **'Accuracy'**
  String get accuracyLabel;

  /// No description provided for @accuracyHelper.
  ///
  /// In en, this message translates to:
  /// **'High: GPS with the interval below (recommended). Highest: every GPS fix, about one per second.'**
  String get accuracyHelper;

  /// No description provided for @accuracyHighest.
  ///
  /// In en, this message translates to:
  /// **'Highest'**
  String get accuracyHighest;

  /// No description provided for @accuracyHigh.
  ///
  /// In en, this message translates to:
  /// **'High (GPS)'**
  String get accuracyHigh;

  /// No description provided for @accuracyMedium.
  ///
  /// In en, this message translates to:
  /// **'Medium (about 100 m)'**
  String get accuracyMedium;

  /// No description provided for @accuracyLow.
  ///
  /// In en, this message translates to:
  /// **'Low (about 1 km)'**
  String get accuracyLow;

  /// No description provided for @intervalLabel.
  ///
  /// In en, this message translates to:
  /// **'Interval (seconds)'**
  String get intervalLabel;

  /// No description provided for @intervalHelper.
  ///
  /// In en, this message translates to:
  /// **'Time between positions while driving'**
  String get intervalHelper;

  /// No description provided for @distanceLabel.
  ///
  /// In en, this message translates to:
  /// **'Distance (metres)'**
  String get distanceLabel;

  /// No description provided for @distanceHelper.
  ///
  /// In en, this message translates to:
  /// **'0 = use the interval (recommended). More than 0: send after moving this far instead; the interval is then ignored.'**
  String get distanceHelper;

  /// No description provided for @pauseGpsTitle.
  ///
  /// In en, this message translates to:
  /// **'Pause GPS while parked'**
  String get pauseGpsTitle;

  /// No description provided for @pauseGpsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Saves battery: GPS stops when the phone has been still for a while and starts again when the bus moves.'**
  String get pauseGpsSubtitle;

  /// No description provided for @parkedAfterLabel.
  ///
  /// In en, this message translates to:
  /// **'Parked after (seconds)'**
  String get parkedAfterLabel;

  /// No description provided for @parkedAfterHelper.
  ///
  /// In en, this message translates to:
  /// **'Longer than a stop at a bus stop or traffic light'**
  String get parkedAfterHelper;

  /// No description provided for @heartbeatLabel.
  ///
  /// In en, this message translates to:
  /// **'Position while parked every (seconds)'**
  String get heartbeatLabel;

  /// No description provided for @heartbeatHelper.
  ///
  /// In en, this message translates to:
  /// **'0 = none. Each one switches GPS on briefly.'**
  String get heartbeatHelper;

  /// No description provided for @sectionEngine.
  ///
  /// In en, this message translates to:
  /// **'Buspilot engine'**
  String get sectionEngine;

  /// No description provided for @engineUrlLabel.
  ///
  /// In en, this message translates to:
  /// **'Engine URL'**
  String get engineUrlLabel;

  /// No description provided for @engineUrlHelper.
  ///
  /// In en, this message translates to:
  /// **'Receives tag and device events. Empty: events are kept on the phone and sent once a URL is set.'**
  String get engineUrlHelper;

  /// No description provided for @vehicleTokenLabel.
  ///
  /// In en, this message translates to:
  /// **'Vehicle token'**
  String get vehicleTokenLabel;

  /// No description provided for @vehicleTokenHelper.
  ///
  /// In en, this message translates to:
  /// **'Issued by the operator for this bus'**
  String get vehicleTokenHelper;

  /// No description provided for @hideButton.
  ///
  /// In en, this message translates to:
  /// **'Hide'**
  String get hideButton;

  /// No description provided for @showButton.
  ///
  /// In en, this message translates to:
  /// **'Show'**
  String get showButton;

  /// No description provided for @iBeaconLabel.
  ///
  /// In en, this message translates to:
  /// **'iBeacon UUIDs'**
  String get iBeaconLabel;

  /// No description provided for @iBeaconHelper.
  ///
  /// In en, this message translates to:
  /// **'One per line. Only these tags are reported.'**
  String get iBeaconHelper;

  /// No description provided for @eddystoneLabel.
  ///
  /// In en, this message translates to:
  /// **'Eddystone namespaces'**
  String get eddystoneLabel;

  /// No description provided for @eddystoneHelper.
  ///
  /// In en, this message translates to:
  /// **'One per line, 20 hex digits. With no UUIDs and no namespaces, the phone does not scan for tags.'**
  String get eddystoneHelper;

  /// No description provided for @settingsPrivacyNote.
  ///
  /// In en, this message translates to:
  /// **'Stored only on this phone. The app sends the bus position, speed, direction and battery level to Traccar, and tag IDs and battery state to the Buspilot engine. No names or other personal data.'**
  String get settingsPrivacyNote;

  /// No description provided for @errServerUrlEmpty.
  ///
  /// In en, this message translates to:
  /// **'Enter the Traccar server URL.'**
  String get errServerUrlEmpty;

  /// No description provided for @errUrlNotFull.
  ///
  /// In en, this message translates to:
  /// **'Enter a full URL, for example {example}'**
  String errUrlNotFull(String example);

  /// No description provided for @errUrlHttp.
  ///
  /// In en, this message translates to:
  /// **'Use https://. Plain http:// is only allowed in debug builds.'**
  String get errUrlHttp;

  /// No description provided for @errUrlScheme.
  ///
  /// In en, this message translates to:
  /// **'The URL must start with https://'**
  String get errUrlScheme;

  /// No description provided for @errUrlUserInfo.
  ///
  /// In en, this message translates to:
  /// **'Do not put a user name or password in the URL.'**
  String get errUrlUserInfo;

  /// No description provided for @errUrlFragment.
  ///
  /// In en, this message translates to:
  /// **'Remove the # part from the URL.'**
  String get errUrlFragment;

  /// No description provided for @errUrlQuery.
  ///
  /// In en, this message translates to:
  /// **'Remove the ? part from the URL.'**
  String get errUrlQuery;

  /// No description provided for @errDeviceIdEmpty.
  ///
  /// In en, this message translates to:
  /// **'Enter a device ID.'**
  String get errDeviceIdEmpty;

  /// No description provided for @errMaxChars.
  ///
  /// In en, this message translates to:
  /// **'Use at most {max} characters.'**
  String errMaxChars(int max);

  /// No description provided for @errDeviceIdChars.
  ///
  /// In en, this message translates to:
  /// **'Use only letters, digits, dot, dash and underscore.'**
  String get errDeviceIdChars;

  /// No description provided for @errSecondsRange.
  ///
  /// In en, this message translates to:
  /// **'Enter {min} to {max} seconds.'**
  String errSecondsRange(int min, int max);

  /// No description provided for @errMetresRange.
  ///
  /// In en, this message translates to:
  /// **'Enter 0 to {max} metres.'**
  String errMetresRange(int max);

  /// No description provided for @errHeartbeatEmpty.
  ///
  /// In en, this message translates to:
  /// **'Enter a number of seconds (0 = off).'**
  String get errHeartbeatEmpty;

  /// No description provided for @errHeartbeatRange.
  ///
  /// In en, this message translates to:
  /// **'Enter 0 (off) or {min} to {max} seconds.'**
  String errHeartbeatRange(int min, int max);

  /// No description provided for @errTokenChars.
  ///
  /// In en, this message translates to:
  /// **'Use only letters, digits and symbols, without spaces.'**
  String get errTokenChars;

  /// No description provided for @errNotIBeacon.
  ///
  /// In en, this message translates to:
  /// **'Not an iBeacon UUID: {id}'**
  String errNotIBeacon(String id);

  /// No description provided for @errNotEddystone.
  ///
  /// In en, this message translates to:
  /// **'Not an Eddystone namespace (20 hex digits): {id}'**
  String errNotEddystone(String id);

  /// No description provided for @permissionsTitle.
  ///
  /// In en, this message translates to:
  /// **'Permissions'**
  String get permissionsTitle;

  /// No description provided for @permissionsIntro.
  ///
  /// In en, this message translates to:
  /// **'This phone sends the bus position to the Buspilot server, also with the screen off. Please allow the following. The app collects no personal data.'**
  String get permissionsIntro;

  /// No description provided for @allowButton.
  ///
  /// In en, this message translates to:
  /// **'Allow'**
  String get allowButton;

  /// No description provided for @openSettingsButton.
  ///
  /// In en, this message translates to:
  /// **'Open settings'**
  String get openSettingsButton;

  /// No description provided for @stepNotificationsTitle.
  ///
  /// In en, this message translates to:
  /// **'Notifications'**
  String get stepNotificationsTitle;

  /// No description provided for @stepNotificationsText.
  ///
  /// In en, this message translates to:
  /// **'A permanent notification shows that tracking is running.'**
  String get stepNotificationsText;

  /// No description provided for @stepLocationTitle.
  ///
  /// In en, this message translates to:
  /// **'Location'**
  String get stepLocationTitle;

  /// No description provided for @stepLocationText.
  ///
  /// In en, this message translates to:
  /// **'Needed to know where the bus is. Choose \"Precise\".'**
  String get stepLocationText;

  /// No description provided for @stepLocationDeniedText.
  ///
  /// In en, this message translates to:
  /// **'Location was denied. Open the app settings and allow precise location.'**
  String get stepLocationDeniedText;

  /// No description provided for @stepLocationAlwaysTitle.
  ///
  /// In en, this message translates to:
  /// **'Location all the time'**
  String get stepLocationAlwaysTitle;

  /// No description provided for @stepLocationAlwaysText.
  ///
  /// In en, this message translates to:
  /// **'Choose \"Allow all the time\", so tracking keeps running with the screen off and restarts after the phone reboots.'**
  String get stepLocationAlwaysText;

  /// No description provided for @stepLocationAlwaysSettingsHint.
  ///
  /// In en, this message translates to:
  /// **'In the app settings, open Permissions › Location.'**
  String get stepLocationAlwaysSettingsHint;

  /// No description provided for @stepActivityTitle.
  ///
  /// In en, this message translates to:
  /// **'Physical activity'**
  String get stepActivityTitle;

  /// No description provided for @stepActivityText.
  ///
  /// In en, this message translates to:
  /// **'Lets the phone notice when the bus is parked and switch GPS off to save battery.'**
  String get stepActivityText;

  /// No description provided for @stepLocationOnTitle.
  ///
  /// In en, this message translates to:
  /// **'Location switched on'**
  String get stepLocationOnTitle;

  /// No description provided for @stepLocationOnText.
  ///
  /// In en, this message translates to:
  /// **'Location must be on in the phone settings.'**
  String get stepLocationOnText;

  /// No description provided for @stepBatteryTitle.
  ///
  /// In en, this message translates to:
  /// **'No battery optimisation'**
  String get stepBatteryTitle;

  /// No description provided for @stepBatteryText.
  ///
  /// In en, this message translates to:
  /// **'Stops Android from pausing tracking to save power.'**
  String get stepBatteryText;

  /// No description provided for @stepNearbyTitle.
  ///
  /// In en, this message translates to:
  /// **'Nearby devices (recommended)'**
  String get stepNearbyTitle;

  /// No description provided for @stepNearbyText.
  ///
  /// In en, this message translates to:
  /// **'Needed to detect the Bluetooth tags on board. Not needed if this bus uses no tags.'**
  String get stepNearbyText;

  /// No description provided for @stepsNeeded.
  ///
  /// In en, this message translates to:
  /// **'Steps 1–6 needed'**
  String get stepsNeeded;

  /// No description provided for @leaveKioskTitle.
  ///
  /// In en, this message translates to:
  /// **'Leave kiosk mode?'**
  String get leaveKioskTitle;

  /// No description provided for @leaveKioskBody.
  ///
  /// In en, this message translates to:
  /// **'Other apps and the system settings become usable on this phone. Kiosk mode stays off after a restart until you start it again.'**
  String get leaveKioskBody;

  /// No description provided for @leaveKioskButton.
  ///
  /// In en, this message translates to:
  /// **'Leave kiosk mode'**
  String get leaveKioskButton;

  /// No description provided for @kioskProblem.
  ///
  /// In en, this message translates to:
  /// **'Kiosk mode: {detail}'**
  String kioskProblem(String detail);

  /// No description provided for @kioskAndroidOnly.
  ///
  /// In en, this message translates to:
  /// **'Kiosk mode is only available on Android.'**
  String get kioskAndroidOnly;

  /// No description provided for @settingsNotOpened.
  ///
  /// In en, this message translates to:
  /// **'Could not open the settings. Leave kiosk mode first.'**
  String get settingsNotOpened;

  /// No description provided for @noWarnings.
  ///
  /// In en, this message translates to:
  /// **'No warnings'**
  String get noWarnings;

  /// No description provided for @noReadingYet.
  ///
  /// In en, this message translates to:
  /// **'No reading yet'**
  String get noReadingYet;

  /// No description provided for @batteryLevel.
  ///
  /// In en, this message translates to:
  /// **'Level'**
  String get batteryLevel;

  /// No description provided for @batteryStatus.
  ///
  /// In en, this message translates to:
  /// **'Status'**
  String get batteryStatus;

  /// No description provided for @batteryPowerSource.
  ///
  /// In en, this message translates to:
  /// **'Power source'**
  String get batteryPowerSource;

  /// No description provided for @batteryTemperature.
  ///
  /// In en, this message translates to:
  /// **'Temperature'**
  String get batteryTemperature;

  /// No description provided for @batteryHealth.
  ///
  /// In en, this message translates to:
  /// **'Health'**
  String get batteryHealth;

  /// No description provided for @batteryVoltage.
  ///
  /// In en, this message translates to:
  /// **'Voltage'**
  String get batteryVoltage;

  /// No description provided for @batteryChargeCycles.
  ///
  /// In en, this message translates to:
  /// **'Charge cycles'**
  String get batteryChargeCycles;

  /// No description provided for @chargeStatusCharging.
  ///
  /// In en, this message translates to:
  /// **'charging'**
  String get chargeStatusCharging;

  /// No description provided for @chargeStatusDischarging.
  ///
  /// In en, this message translates to:
  /// **'discharging'**
  String get chargeStatusDischarging;

  /// No description provided for @chargeStatusFull.
  ///
  /// In en, this message translates to:
  /// **'full'**
  String get chargeStatusFull;

  /// No description provided for @chargeStatusNotCharging.
  ///
  /// In en, this message translates to:
  /// **'not charging'**
  String get chargeStatusNotCharging;

  /// No description provided for @unknownValue.
  ///
  /// In en, this message translates to:
  /// **'unknown'**
  String get unknownValue;

  /// No description provided for @powerSourceNone.
  ///
  /// In en, this message translates to:
  /// **'none'**
  String get powerSourceNone;

  /// No description provided for @powerSourceAc.
  ///
  /// In en, this message translates to:
  /// **'charger'**
  String get powerSourceAc;

  /// No description provided for @powerSourceUsb.
  ///
  /// In en, this message translates to:
  /// **'USB'**
  String get powerSourceUsb;

  /// No description provided for @powerSourceWireless.
  ///
  /// In en, this message translates to:
  /// **'wireless'**
  String get powerSourceWireless;

  /// No description provided for @powerSourceDock.
  ///
  /// In en, this message translates to:
  /// **'dock'**
  String get powerSourceDock;

  /// No description provided for @healthGood.
  ///
  /// In en, this message translates to:
  /// **'good'**
  String get healthGood;

  /// No description provided for @healthOverheat.
  ///
  /// In en, this message translates to:
  /// **'overheated'**
  String get healthOverheat;

  /// No description provided for @healthDead.
  ///
  /// In en, this message translates to:
  /// **'dead'**
  String get healthDead;

  /// No description provided for @healthOverVoltage.
  ///
  /// In en, this message translates to:
  /// **'over voltage'**
  String get healthOverVoltage;

  /// No description provided for @healthFailure.
  ///
  /// In en, this message translates to:
  /// **'failure'**
  String get healthFailure;

  /// No description provided for @healthCold.
  ///
  /// In en, this message translates to:
  /// **'cold'**
  String get healthCold;

  /// No description provided for @dedicatedPhoneTitle.
  ///
  /// In en, this message translates to:
  /// **'Dedicated phone'**
  String get dedicatedPhoneTitle;

  /// No description provided for @deviceOwnerLabel.
  ///
  /// In en, this message translates to:
  /// **'Device owner'**
  String get deviceOwnerLabel;

  /// No description provided for @kioskLabel.
  ///
  /// In en, this message translates to:
  /// **'Kiosk'**
  String get kioskLabel;

  /// No description provided for @kioskLocked.
  ///
  /// In en, this message translates to:
  /// **'locked (device owner)'**
  String get kioskLocked;

  /// No description provided for @kioskPinned.
  ///
  /// In en, this message translates to:
  /// **'screen pinned'**
  String get kioskPinned;

  /// No description provided for @kioskOff.
  ///
  /// In en, this message translates to:
  /// **'off'**
  String get kioskOff;

  /// No description provided for @batteryOptimisationLabel.
  ///
  /// In en, this message translates to:
  /// **'Battery optimisation'**
  String get batteryOptimisationLabel;

  /// No description provided for @batteryOptimisationDisabled.
  ///
  /// In en, this message translates to:
  /// **'disabled for this app'**
  String get batteryOptimisationDisabled;

  /// No description provided for @batteryOptimisationActive.
  ///
  /// In en, this message translates to:
  /// **'active'**
  String get batteryOptimisationActive;

  /// No description provided for @startKioskButton.
  ///
  /// In en, this message translates to:
  /// **'Start kiosk mode'**
  String get startKioskButton;

  /// No description provided for @longPressToLeaveKiosk.
  ///
  /// In en, this message translates to:
  /// **'Long-press to leave kiosk mode.'**
  String get longPressToLeaveKiosk;

  /// No description provided for @leaveKioskLongPressButton.
  ///
  /// In en, this message translates to:
  /// **'Leave kiosk mode (long-press)'**
  String get leaveKioskLongPressButton;

  /// No description provided for @batteryOptimisationSettingsButton.
  ///
  /// In en, this message translates to:
  /// **'Battery optimisation settings'**
  String get batteryOptimisationSettingsButton;

  /// No description provided for @warnBatteryHot.
  ///
  /// In en, this message translates to:
  /// **'Battery is {temperature} °C (limit {limit} °C). Keep the phone out of direct sun and away from heater vents.'**
  String warnBatteryHot(String temperature, String limit);

  /// No description provided for @warnFullCharge.
  ///
  /// In en, this message translates to:
  /// **'Battery has been at 100 % on power for {duration}. Turn on the charging limit, or power the phone only while the engine runs.'**
  String warnFullCharge(String duration);

  /// No description provided for @warnBatteryHealth.
  ///
  /// In en, this message translates to:
  /// **'Android reports battery health \"{health}\". Check the phone and plan to replace it.'**
  String warnBatteryHealth(String health);

  /// No description provided for @durationHoursMinutes.
  ///
  /// In en, this message translates to:
  /// **'{hours}h {minutes}min'**
  String durationHoursMinutes(int hours, int minutes);

  /// No description provided for @durationMinutes.
  ///
  /// In en, this message translates to:
  /// **'{minutes}min'**
  String durationMinutes(int minutes);

  /// No description provided for @errDeviceInfoAndroidOnly.
  ///
  /// In en, this message translates to:
  /// **'Device information is only available on Android.'**
  String get errDeviceInfoAndroidOnly;

  /// No description provided for @errDeviceStateRead.
  ///
  /// In en, this message translates to:
  /// **'Could not read device state: {detail}'**
  String errDeviceStateRead(String detail);

  /// No description provided for @bleScanButton.
  ///
  /// In en, this message translates to:
  /// **'Scan'**
  String get bleScanButton;

  /// No description provided for @bleStopButton.
  ///
  /// In en, this message translates to:
  /// **'Stop'**
  String get bleStopButton;

  /// No description provided for @bleState.
  ///
  /// In en, this message translates to:
  /// **'State: {state}'**
  String bleState(String state);

  /// No description provided for @blePresent.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 tag present} other{{count} tags present}}'**
  String blePresent(int count);

  /// No description provided for @bleTagSeen.
  ///
  /// In en, this message translates to:
  /// **'{address} · seen {seconds} s ago · {sightings} sightings'**
  String bleTagSeen(String address, int seconds, int sightings);

  /// No description provided for @bleEvents.
  ///
  /// In en, this message translates to:
  /// **'Events'**
  String get bleEvents;

  /// No description provided for @errSetupFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not set up tracking: {detail}'**
  String errSetupFailed(String detail);

  /// No description provided for @errCompleteSettings.
  ///
  /// In en, this message translates to:
  /// **'Complete the settings first.'**
  String get errCompleteSettings;

  /// No description provided for @errStartFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not start tracking: {detail}'**
  String errStartFailed(String detail);

  /// No description provided for @errCompanionFailed.
  ///
  /// In en, this message translates to:
  /// **'Positions are sent, but tags and device health are not: {detail}'**
  String errCompanionFailed(String detail);

  /// No description provided for @errStopFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not stop tracking: {detail}'**
  String errStopFailed(String detail);

  /// No description provided for @errApplyFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not apply the settings: {detail}'**
  String errApplyFailed(String detail);

  /// No description provided for @errServiceSettingsIncomplete.
  ///
  /// In en, this message translates to:
  /// **'Settings are incomplete. Open the app to fix them.'**
  String get errServiceSettingsIncomplete;

  /// No description provided for @errQueueOpen.
  ///
  /// In en, this message translates to:
  /// **'Could not open the event queue: {detail}'**
  String errQueueOpen(String detail);

  /// No description provided for @errEventStore.
  ///
  /// In en, this message translates to:
  /// **'Could not store an event: {detail}'**
  String errEventStore(String detail);

  /// No description provided for @errEngineTimeout.
  ///
  /// In en, this message translates to:
  /// **'No answer from the engine (timeout)'**
  String get errEngineTimeout;

  /// No description provided for @errNoConnection.
  ///
  /// In en, this message translates to:
  /// **'No connection: {detail}'**
  String errNoConnection(String detail);

  /// No description provided for @errTlsHandshake.
  ///
  /// In en, this message translates to:
  /// **'TLS handshake failed'**
  String get errTlsHandshake;

  /// No description provided for @errConnectionFailed.
  ///
  /// In en, this message translates to:
  /// **'Connection failed: {detail}'**
  String errConnectionFailed(String detail);

  /// No description provided for @errEngineUnauthorized.
  ///
  /// In en, this message translates to:
  /// **'Engine rejected the vehicle token (HTTP 401)'**
  String get errEngineUnauthorized;

  /// No description provided for @errEngineRejected.
  ///
  /// In en, this message translates to:
  /// **'The engine did not accept the events (HTTP {status})'**
  String errEngineRejected(int status);

  /// No description provided for @errEventsNotSent.
  ///
  /// In en, this message translates to:
  /// **'Events could not be sent: {detail}'**
  String errEventsNotSent(String detail);

  /// No description provided for @errQueueUpdate.
  ///
  /// In en, this message translates to:
  /// **'Could not update the event queue: {detail}'**
  String errQueueUpdate(String detail);
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['de', 'en', 'ja'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'de':
      return AppLocalizationsDe();
    case 'en':
      return AppLocalizationsEn();
    case 'ja':
      return AppLocalizationsJa();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
