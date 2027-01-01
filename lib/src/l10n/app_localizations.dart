import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;
import 'package:intl/intl.dart' as intl;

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
  /// GlobalMaterialLocalizations.delegates.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        ...GlobalMaterialLocalizations.delegates,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('ja'),
  ];

  /// App name: Buspilot Crew; in Japanese the brand's Japanese name バスパイロット plus クルー. Only here: Japanese sentences write the Latin Buspilot, Buspilot Crew or Buspilot Office, with no spaces around it.
  ///
  /// In en, this message translates to:
  /// **'Buspilot Crew'**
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

  /// Under the splash symbol when loading takes a while (after 1 s with motion off, else 3 s), and on the shift screen while it loads. Calm, no hurry.
  ///
  /// In en, this message translates to:
  /// **'Loading…'**
  String get loadingText;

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

  /// No description provided for @settingsTheme.
  ///
  /// In en, this message translates to:
  /// **'Screen colours'**
  String get settingsTheme;

  /// Theme choice: follow the phone (light or dark). Same three labels in every Buspilot app and site.
  ///
  /// In en, this message translates to:
  /// **'Auto'**
  String get themeAuto;

  /// No description provided for @themeLight.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get themeLight;

  /// No description provided for @themeDark.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get themeDark;

  /// No description provided for @settingsMapTheme.
  ///
  /// In en, this message translates to:
  /// **'Map'**
  String get settingsMapTheme;

  /// No description provided for @mapThemeStandard.
  ///
  /// In en, this message translates to:
  /// **'Standard'**
  String get mapThemeStandard;

  /// No description provided for @mapThemeGoldenHour.
  ///
  /// In en, this message translates to:
  /// **'Golden hour'**
  String get mapThemeGoldenHour;

  /// No description provided for @mapThemeQuiet.
  ///
  /// In en, this message translates to:
  /// **'Quiet'**
  String get mapThemeQuiet;

  /// No description provided for @mapThemeHint.
  ///
  /// In en, this message translates to:
  /// **'Quiet: softer colours, no 3D buildings.'**
  String get mapThemeHint;

  /// No description provided for @mapThemeCarHint.
  ///
  /// In en, this message translates to:
  /// **'Also for the map on the car\'s screen (Android Auto).'**
  String get mapThemeCarHint;

  /// No description provided for @themeAutoHint.
  ///
  /// In en, this message translates to:
  /// **'Auto follows this device\'s setting'**
  String get themeAutoHint;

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
  /// **'Check the Buspilot address and the IDs.'**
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
  /// **'Positions go to Buspilot. GPS pauses while the bus is parked.'**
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
  /// **'No engine URL set: events are not recorded.'**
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
  /// **'Position sending log'**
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
  /// **'Buspilot address'**
  String get serverUrlLabel;

  /// No description provided for @serverUrlHelper.
  ///
  /// In en, this message translates to:
  /// **'Where this device sends the bus position'**
  String get serverUrlHelper;

  /// No description provided for @sectionSending.
  ///
  /// In en, this message translates to:
  /// **'Sending positions'**
  String get sectionSending;

  /// No description provided for @serverUrlOld.
  ///
  /// In en, this message translates to:
  /// **'This looks like the previous address. Buspilot addresses end in /v1/positions.'**
  String get serverUrlOld;

  /// No description provided for @deviceIdTooShort.
  ///
  /// In en, this message translates to:
  /// **'This ID is too short for Buspilot. Make a new ID and enter it in Buspilot Office for this bus.'**
  String get deviceIdTooShort;

  /// No description provided for @settingsUpdateTitle.
  ///
  /// In en, this message translates to:
  /// **'Settings need an update'**
  String get settingsUpdateTitle;

  /// No description provided for @settingsUpdateBody.
  ///
  /// In en, this message translates to:
  /// **'Please ask the office to check this device\'s settings. It keeps sharing the location as before.'**
  String get settingsUpdateBody;

  /// No description provided for @setupOldAddress.
  ///
  /// In en, this message translates to:
  /// **'Buspilot has a new address for bus positions. Driving works as before. When it suits you, ask the office for the new setup QR code.'**
  String get setupOldAddress;

  /// No description provided for @deviceIdHelper.
  ///
  /// In en, this message translates to:
  /// **'Enter the same ID in Office for this bus'**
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
  /// **'Saves battery: GPS stops when the device has been still for a while and starts again when the bus moves.'**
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
  /// **'Receives tag and device events. Empty: events are kept on the device and sent once a URL is set.'**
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
  /// **'One per line, 20 hex digits. With no UUIDs and no namespaces, the device does not scan for tags.'**
  String get eddystoneHelper;

  /// No description provided for @settingsPrivacyNote.
  ///
  /// In en, this message translates to:
  /// **'Stored only on this device. The app sends the bus position, speed, direction and battery level, tag IDs and battery state to Buspilot. No names or other personal data.'**
  String get settingsPrivacyNote;

  /// No description provided for @errServerUrlEmpty.
  ///
  /// In en, this message translates to:
  /// **'Enter the Buspilot address.'**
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
  /// **'This device sends the bus location to Buspilot, also when the screen is off: where the bus is, its speed and direction, and the device\'s battery level. Please allow the following.'**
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
  /// **'A notification stays on while the bus location is being shared.'**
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
  /// **'Choose \"Allow all the time\", so the location is shared with the screen off and again after the phone restarts.'**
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
  /// **'Lets the phone notice when the bus is parked and pause the location to save battery.'**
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
  /// **'Keeps the phone from pausing the location to save power.'**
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

  /// No description provided for @iphoneStepLocationOnText.
  ///
  /// In en, this message translates to:
  /// **'Open Settings › Privacy & Security › Location Services and switch it on.'**
  String get iphoneStepLocationOnText;

  /// No description provided for @iphoneFixLocationWhy.
  ///
  /// In en, this message translates to:
  /// **'Without location, riders cannot see where the bus is. Please allow it, with \"Precise\" on.'**
  String get iphoneFixLocationWhy;

  /// No description provided for @iphoneStepLocationText.
  ///
  /// In en, this message translates to:
  /// **'Needed to know where the bus is. Choose \"Allow While Using App\" and keep \"Precise\" on.'**
  String get iphoneStepLocationText;

  /// No description provided for @iphoneStepAlwaysTitle.
  ///
  /// In en, this message translates to:
  /// **'Location always (recommended)'**
  String get iphoneStepAlwaysTitle;

  /// No description provided for @iphoneStepAlwaysText.
  ///
  /// In en, this message translates to:
  /// **'Helps to go on sharing the location if the app was closed by itself.'**
  String get iphoneStepAlwaysText;

  /// No description provided for @iphoneStepsNeeded.
  ///
  /// In en, this message translates to:
  /// **'Steps 1 and 2 needed'**
  String get iphoneStepsNeeded;

  /// No description provided for @stepsNeeded.
  ///
  /// In en, this message translates to:
  /// **'Steps 1–6 needed'**
  String get stepsNeeded;

  /// No description provided for @leaveKioskTitle.
  ///
  /// In en, this message translates to:
  /// **'End “only Buspilot Crew”?'**
  String get leaveKioskTitle;

  /// No description provided for @leaveKioskBody.
  ///
  /// In en, this message translates to:
  /// **'Other apps and the phone settings can be used again. It stays off after a restart until it is started again.'**
  String get leaveKioskBody;

  /// No description provided for @leaveKioskButton.
  ///
  /// In en, this message translates to:
  /// **'End'**
  String get leaveKioskButton;

  /// No description provided for @kioskProblem.
  ///
  /// In en, this message translates to:
  /// **'Could not change it: {detail}'**
  String kioskProblem(String detail);

  /// No description provided for @kioskAndroidOnly.
  ///
  /// In en, this message translates to:
  /// **'This works on Android phones only.'**
  String get kioskAndroidOnly;

  /// No description provided for @settingsNotOpened.
  ///
  /// In en, this message translates to:
  /// **'Could not open the settings. Please try again, or ask the office.'**
  String get settingsNotOpened;

  /// No description provided for @tileLocation.
  ///
  /// In en, this message translates to:
  /// **'Location'**
  String get tileLocation;

  /// No description provided for @valueAllowed.
  ///
  /// In en, this message translates to:
  /// **'Allowed'**
  String get valueAllowed;

  /// No description provided for @valueNotAllowed.
  ///
  /// In en, this message translates to:
  /// **'Not allowed'**
  String get valueNotAllowed;

  /// No description provided for @valueOff.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get valueOff;

  /// No description provided for @tileConnection.
  ///
  /// In en, this message translates to:
  /// **'Connection'**
  String get tileConnection;

  /// No description provided for @valueOnline.
  ///
  /// In en, this message translates to:
  /// **'Online'**
  String get valueOnline;

  /// No description provided for @valueOffline.
  ///
  /// In en, this message translates to:
  /// **'Offline'**
  String get valueOffline;

  /// No description provided for @valueCharging.
  ///
  /// In en, this message translates to:
  /// **'Charging'**
  String get valueCharging;

  /// No description provided for @valueFull.
  ///
  /// In en, this message translates to:
  /// **'Full'**
  String get valueFull;

  /// No description provided for @tileBackground.
  ///
  /// In en, this message translates to:
  /// **'Screen off'**
  String get tileBackground;

  /// No description provided for @valueRuns.
  ///
  /// In en, this message translates to:
  /// **'Keeps running'**
  String get valueRuns;

  /// No description provided for @valueRestricted.
  ///
  /// In en, this message translates to:
  /// **'May stop'**
  String get valueRestricted;

  /// No description provided for @tileLastSent.
  ///
  /// In en, this message translates to:
  /// **'Location last sent'**
  String get tileLastSent;

  /// No description provided for @valueNotSharing.
  ///
  /// In en, this message translates to:
  /// **'Not sharing now'**
  String get valueNotSharing;

  /// No description provided for @valueSendFailed.
  ///
  /// In en, this message translates to:
  /// **'Last try didn\'t get through'**
  String get valueSendFailed;

  /// No description provided for @agoSeconds.
  ///
  /// In en, this message translates to:
  /// **'{n} s ago'**
  String agoSeconds(int n);

  /// No description provided for @agoMinutes.
  ///
  /// In en, this message translates to:
  /// **'{n} min ago'**
  String agoMinutes(int n);

  /// No description provided for @agoHours.
  ///
  /// In en, this message translates to:
  /// **'{n} h ago'**
  String agoHours(int n);

  /// No description provided for @atTime.
  ///
  /// In en, this message translates to:
  /// **'at {time}'**
  String atTime(String time);

  /// No description provided for @tileWaiting.
  ///
  /// In en, this message translates to:
  /// **'Waiting to send'**
  String get tileWaiting;

  /// No description provided for @waitingCount.
  ///
  /// In en, this message translates to:
  /// **'{n}'**
  String waitingCount(int n);

  /// No description provided for @tileNeedsHelp.
  ///
  /// In en, this message translates to:
  /// **'How to fix'**
  String get tileNeedsHelp;

  /// No description provided for @tileDetails.
  ///
  /// In en, this message translates to:
  /// **'Tap for details'**
  String get tileDetails;

  /// No description provided for @appVersionLine.
  ///
  /// In en, this message translates to:
  /// **'App version {version}'**
  String appVersionLine(String version);

  /// No description provided for @phoneCodeLabel.
  ///
  /// In en, this message translates to:
  /// **'Device code for the office'**
  String get phoneCodeLabel;

  /// No description provided for @copyTooltip.
  ///
  /// In en, this message translates to:
  /// **'Copy'**
  String get copyTooltip;

  /// No description provided for @copiedMessage.
  ///
  /// In en, this message translates to:
  /// **'Copied.'**
  String get copiedMessage;

  /// No description provided for @fixLocationWhy.
  ///
  /// In en, this message translates to:
  /// **'Without location, riders cannot see where the bus is. Please allow it “all the time”.'**
  String get fixLocationWhy;

  /// No description provided for @fixLocationOffWhy.
  ///
  /// In en, this message translates to:
  /// **'Location is switched off on this device. Please switch it on in the settings.'**
  String get fixLocationOffWhy;

  /// No description provided for @fixOfflineWhy.
  ///
  /// In en, this message translates to:
  /// **'This device is not connected to the internet right now. Please check mobile data or Wi-Fi. The app sends again by itself once it is connected.'**
  String get fixOfflineWhy;

  /// No description provided for @fixBackgroundWhy.
  ///
  /// In en, this message translates to:
  /// **'To save battery, the phone may stop the app when the screen is off. Please let it keep running, so riders keep seeing the bus.'**
  String get fixBackgroundWhy;

  /// No description provided for @fixSendFailedWhy.
  ///
  /// In en, this message translates to:
  /// **'The last location did not get through. When the device is online, the app tries again by itself.'**
  String get fixSendFailedWhy;

  /// No description provided for @allowRunningButton.
  ///
  /// In en, this message translates to:
  /// **'Allow'**
  String get allowRunningButton;

  /// No description provided for @oneBusActive.
  ///
  /// In en, this message translates to:
  /// **'This phone shows only Buspilot Crew.'**
  String get oneBusActive;

  /// No description provided for @oneBusChange.
  ///
  /// In en, this message translates to:
  /// **'Change'**
  String get oneBusChange;

  /// No description provided for @oneBusTitle.
  ///
  /// In en, this message translates to:
  /// **'This phone for one bus'**
  String get oneBusTitle;

  /// No description provided for @oneBusSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Show only Buspilot Crew on a phone that stays in the bus'**
  String get oneBusSubtitle;

  /// No description provided for @oneBusIntro.
  ///
  /// In en, this message translates to:
  /// **'For a phone that always stays in the same bus. The office sets this up once.'**
  String get oneBusIntro;

  /// No description provided for @oneBusWhatApps.
  ///
  /// In en, this message translates to:
  /// **'The phone shows only Buspilot Crew. Other apps and the phone settings cannot be opened.'**
  String get oneBusWhatApps;

  /// No description provided for @oneBusWhatBootOwner.
  ///
  /// In en, this message translates to:
  /// **'When the phone is switched on, Buspilot Crew starts by itself.'**
  String get oneBusWhatBootOwner;

  /// No description provided for @oneBusWhatBootPinned.
  ///
  /// In en, this message translates to:
  /// **'Without the office\'s full setup, the app is only pinned to the screen: Android\'s own gesture can unpin it, and after switching the phone on, open Buspilot Crew yourself.'**
  String get oneBusWhatBootPinned;

  /// No description provided for @oneBusWhatLeave.
  ///
  /// In en, this message translates to:
  /// **'To end it, come back here and press and hold the “End” button.'**
  String get oneBusWhatLeave;

  /// No description provided for @oneBusStart.
  ///
  /// In en, this message translates to:
  /// **'Start'**
  String get oneBusStart;

  /// No description provided for @oneBusInactive.
  ///
  /// In en, this message translates to:
  /// **'Not started. Other apps can be used on this phone.'**
  String get oneBusInactive;

  /// No description provided for @introStepOf.
  ///
  /// In en, this message translates to:
  /// **'Step {n} of {total}'**
  String introStepOf(int n, int total);

  /// No description provided for @introStart.
  ///
  /// In en, this message translates to:
  /// **'Get started'**
  String get introStart;

  /// No description provided for @introNext.
  ///
  /// In en, this message translates to:
  /// **'Next'**
  String get introNext;

  /// No description provided for @introLater.
  ///
  /// In en, this message translates to:
  /// **'Later'**
  String get introLater;

  /// No description provided for @introGo.
  ///
  /// In en, this message translates to:
  /// **'Let\'s go'**
  String get introGo;

  /// No description provided for @introWelcomeTitle.
  ///
  /// In en, this message translates to:
  /// **'Welcome to Buspilot Crew'**
  String get introWelcomeTitle;

  /// No description provided for @introWelcomeBody.
  ///
  /// In en, this message translates to:
  /// **'While you drive, this app shows riders where the bus is, so they know when it comes. Only while you drive.'**
  String get introWelcomeBody;

  /// No description provided for @introPrivacyTitle.
  ///
  /// In en, this message translates to:
  /// **'Your privacy'**
  String get introPrivacyTitle;

  /// No description provided for @introPrivacyOnlyDrive.
  ///
  /// In en, this message translates to:
  /// **'Your device shares the bus location only during today\'s drive.'**
  String get introPrivacyOnlyDrive;

  /// No description provided for @introPrivacyNotHome.
  ///
  /// In en, this message translates to:
  /// **'Never at home, and never after work.'**
  String get introPrivacyNotHome;

  /// No description provided for @introPrivacyNotYou.
  ///
  /// In en, this message translates to:
  /// **'It follows the bus, not you as a person.'**
  String get introPrivacyNotYou;

  /// No description provided for @introConnectTitle.
  ///
  /// In en, this message translates to:
  /// **'Connect this device to your office'**
  String get introConnectTitle;

  /// No description provided for @introNoCode.
  ///
  /// In en, this message translates to:
  /// **'I don\'t have a code'**
  String get introNoCode;

  /// No description provided for @introNoCodeBody.
  ///
  /// In en, this message translates to:
  /// **'Please ask your office to show you the code for setting up the app. In Buspilot Office it is under “Connect a phone”. You only scan it; there is nothing to type.'**
  String get introNoCodeBody;

  /// No description provided for @introHello.
  ///
  /// In en, this message translates to:
  /// **'Welcome, {name}'**
  String introHello(String name);

  /// No description provided for @introHelloNoName.
  ///
  /// In en, this message translates to:
  /// **'Welcome'**
  String get introHelloNoName;

  /// No description provided for @introLocationTitle.
  ///
  /// In en, this message translates to:
  /// **'Location “all the time”'**
  String get introLocationTitle;

  /// No description provided for @introLocationWhy.
  ///
  /// In en, this message translates to:
  /// **'So that riders do not lose the bus when your screen is off. They see it only during the drive.'**
  String get introLocationWhy;

  /// No description provided for @introLocationOnTitle.
  ///
  /// In en, this message translates to:
  /// **'Switch location on'**
  String get introLocationOnTitle;

  /// No description provided for @introLocationOnWhy.
  ///
  /// In en, this message translates to:
  /// **'Location is switched off on this device. Riders can see the bus only when it is on.'**
  String get introLocationOnWhy;

  /// No description provided for @introMotionTitle.
  ///
  /// In en, this message translates to:
  /// **'Movement'**
  String get introMotionTitle;

  /// No description provided for @introMotionWhy.
  ///
  /// In en, this message translates to:
  /// **'The phone notices when the bus is parked and saves battery.'**
  String get introMotionWhy;

  /// No description provided for @introNotificationsTitle.
  ///
  /// In en, this message translates to:
  /// **'Notifications'**
  String get introNotificationsTitle;

  /// No description provided for @introNotificationsWhy.
  ///
  /// In en, this message translates to:
  /// **'Shows that the drive is on, and messages from the office.'**
  String get introNotificationsWhy;

  /// No description provided for @introBackgroundTitle.
  ///
  /// In en, this message translates to:
  /// **'Keep running with the screen off'**
  String get introBackgroundTitle;

  /// No description provided for @introBackgroundWhy.
  ///
  /// In en, this message translates to:
  /// **'So that saving battery does not stop the app during the drive.'**
  String get introBackgroundWhy;

  /// No description provided for @introAllowed.
  ///
  /// In en, this message translates to:
  /// **'Allowed. Thank you.'**
  String get introAllowed;

  /// No description provided for @introPracticeTitle.
  ///
  /// In en, this message translates to:
  /// **'Try it once'**
  String get introPracticeTitle;

  /// No description provided for @introPracticeBody.
  ///
  /// In en, this message translates to:
  /// **'Before a drive, the app checks that your device is ready. It looks like this. Nothing goes to the office now.'**
  String get introPracticeBody;

  /// No description provided for @introPracticeLater.
  ///
  /// In en, this message translates to:
  /// **'When you start a drive, it also checks that the bus position arrives and that riders can see the bus.'**
  String get introPracticeLater;

  /// No description provided for @introMorningTitle.
  ///
  /// In en, this message translates to:
  /// **'How a drive goes'**
  String get introMorningTitle;

  /// No description provided for @introMorningBody.
  ///
  /// In en, this message translates to:
  /// **'Four steps. The app guides you each time.'**
  String get introMorningBody;

  /// No description provided for @introMorningOpen.
  ///
  /// In en, this message translates to:
  /// **'Open Buspilot Crew.'**
  String get introMorningOpen;

  /// No description provided for @introMorningStart.
  ///
  /// In en, this message translates to:
  /// **'Press “Start the drive” on your bus.'**
  String get introMorningStart;

  /// No description provided for @introMorningCheck.
  ///
  /// In en, this message translates to:
  /// **'Answer the check before you leave.'**
  String get introMorningCheck;

  /// No description provided for @introMorningEnd.
  ///
  /// In en, this message translates to:
  /// **'Drive. At the end, press “End the drive”.'**
  String get introMorningEnd;

  /// No description provided for @howItWorksMenu.
  ///
  /// In en, this message translates to:
  /// **'How it works'**
  String get howItWorksMenu;

  /// No description provided for @oneBusStartTitle.
  ///
  /// In en, this message translates to:
  /// **'Show only Buspilot Crew on this phone?'**
  String get oneBusStartTitle;

  /// No description provided for @oneBusStartBody.
  ///
  /// In en, this message translates to:
  /// **'This changes the phone for everyone who uses it. You can end it again on this screen.'**
  String get oneBusStartBody;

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

  /// No description provided for @longPressToLeaveKiosk.
  ///
  /// In en, this message translates to:
  /// **'Press and hold to end.'**
  String get longPressToLeaveKiosk;

  /// No description provided for @leaveKioskLongPressButton.
  ///
  /// In en, this message translates to:
  /// **'End (press and hold)'**
  String get leaveKioskLongPressButton;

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

  /// No description provided for @okButton.
  ///
  /// In en, this message translates to:
  /// **'OK'**
  String get okButton;

  /// No description provided for @closeButton.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get closeButton;

  /// No description provided for @retryButton.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get retryButton;

  /// No description provided for @menuTooltip.
  ///
  /// In en, this message translates to:
  /// **'Menu'**
  String get menuTooltip;

  /// No description provided for @sending.
  ///
  /// In en, this message translates to:
  /// **'Sending…'**
  String get sending;

  /// Used in the takeover question when the other driver has no display name.
  ///
  /// In en, this message translates to:
  /// **'another driver'**
  String get someone;

  /// No description provided for @setupTitle.
  ///
  /// In en, this message translates to:
  /// **'Set up this device'**
  String get setupTitle;

  /// No description provided for @startTitle.
  ///
  /// In en, this message translates to:
  /// **'Sign in to start'**
  String get startTitle;

  /// No description provided for @startIntro.
  ///
  /// In en, this message translates to:
  /// **'Sign in with the email address your office registered for you. We send you a code by email.'**
  String get startIntro;

  /// No description provided for @startSignInButton.
  ///
  /// In en, this message translates to:
  /// **'Sign in with email'**
  String get startSignInButton;

  /// No description provided for @startSharedTitle.
  ///
  /// In en, this message translates to:
  /// **'A device for several drivers'**
  String get startSharedTitle;

  /// No description provided for @startSharedBody.
  ///
  /// In en, this message translates to:
  /// **'A device that stays at the office for several drivers is set up with the QR code from your office. Open Buspilot Office on a computer, go to “Connect a phone”, and scan the QR code shown there.'**
  String get startSharedBody;

  /// No description provided for @pickOperatorTitle.
  ///
  /// In en, this message translates to:
  /// **'Choose your operator'**
  String get pickOperatorTitle;

  /// No description provided for @pickOperatorBody.
  ///
  /// In en, this message translates to:
  /// **'Your account is registered with more than one operator. Choose the one to use on this device. You can change it later with “Set up again”.'**
  String get pickOperatorBody;

  /// No description provided for @noOperatorTitle.
  ///
  /// In en, this message translates to:
  /// **'Not registered yet'**
  String get noOperatorTitle;

  /// No description provided for @noOperatorBody.
  ///
  /// In en, this message translates to:
  /// **'{email} is not registered with an operator yet. Please ask your office to invite you to Buspilot.'**
  String noOperatorBody(String email);

  /// No description provided for @noOperatorBodyNoEmail.
  ///
  /// In en, this message translates to:
  /// **'This account is not registered with an operator yet. Please ask your office to invite you to Buspilot.'**
  String get noOperatorBodyNoEmail;

  /// No description provided for @setupIntro.
  ///
  /// In en, this message translates to:
  /// **'Open Buspilot Office on a computer, go to “Connect a phone”, and scan the QR code shown there.'**
  String get setupIntro;

  /// No description provided for @setupScanButton.
  ///
  /// In en, this message translates to:
  /// **'Scan QR code'**
  String get setupScanButton;

  /// No description provided for @setupScanTitle.
  ///
  /// In en, this message translates to:
  /// **'Setup code'**
  String get setupScanTitle;

  /// No description provided for @setupScanHint.
  ///
  /// In en, this message translates to:
  /// **'Point the camera at the QR code from Buspilot Office.'**
  String get setupScanHint;

  /// No description provided for @setupManualButton.
  ///
  /// In en, this message translates to:
  /// **'Enter by hand'**
  String get setupManualButton;

  /// No description provided for @setupManualTitle.
  ///
  /// In en, this message translates to:
  /// **'Set up by hand'**
  String get setupManualTitle;

  /// No description provided for @setupManualIntro.
  ///
  /// In en, this message translates to:
  /// **'The same values as in the setup code. Your office can tell you what to enter.'**
  String get setupManualIntro;

  /// The Supabase project URL.
  ///
  /// In en, this message translates to:
  /// **'Address for sign-in'**
  String get setupSupabaseUrl;

  /// The Supabase publishable key (not secret).
  ///
  /// In en, this message translates to:
  /// **'Access code for devices'**
  String get setupSupabaseKey;

  /// Where the phone sends its positions (the engine), not the sign-in address.
  ///
  /// In en, this message translates to:
  /// **'Address for the bus location'**
  String get setupTraccarUrl;

  /// No description provided for @setupOperatorId.
  ///
  /// In en, this message translates to:
  /// **'Operator number'**
  String get setupOperatorId;

  /// No description provided for @setupDedicatedTitle.
  ///
  /// In en, this message translates to:
  /// **'Device that stays in one bus'**
  String get setupDedicatedTitle;

  /// No description provided for @setupDedicatedBody.
  ///
  /// In en, this message translates to:
  /// **'For a device that always stays in the same bus and shares its location without sign-in. You set it up with a code from your office.'**
  String get setupDedicatedBody;

  /// No description provided for @setupDedicatedButton.
  ///
  /// In en, this message translates to:
  /// **'Use without sign-in'**
  String get setupDedicatedButton;

  /// No description provided for @setupConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Set up this device?'**
  String get setupConfirmTitle;

  /// No description provided for @setupConfirmBody.
  ///
  /// In en, this message translates to:
  /// **'This device will be used for {operator}.'**
  String setupConfirmBody(String operator);

  /// No description provided for @setupConfirmBodyNoName.
  ///
  /// In en, this message translates to:
  /// **'This device will be set up for the operator in the code.'**
  String get setupConfirmBodyNoName;

  /// No description provided for @setupConfirmAddresses.
  ///
  /// In en, this message translates to:
  /// **'This code connects to:\n{hosts}\nIf you do not know this address, do not set up the device; check with your office.'**
  String setupConfirmAddresses(String hosts);

  /// No description provided for @setupConfirmButton.
  ///
  /// In en, this message translates to:
  /// **'Set up'**
  String get setupConfirmButton;

  /// No description provided for @phonePersonal.
  ///
  /// In en, this message translates to:
  /// **'Personal device'**
  String get phonePersonal;

  /// No description provided for @phonePersonalBody.
  ///
  /// In en, this message translates to:
  /// **'Stays signed in.'**
  String get phonePersonalBody;

  /// A phone kept in the depot that any driver picks up.
  ///
  /// In en, this message translates to:
  /// **'Shared device'**
  String get phoneShelf;

  /// No description provided for @phoneShelfBody.
  ///
  /// In en, this message translates to:
  /// **'Signs out at the end of each drive.'**
  String get phoneShelfBody;

  /// No description provided for @setupErrNotSetupCode.
  ///
  /// In en, this message translates to:
  /// **'This is not the device setup code. Please scan the code from your office.'**
  String get setupErrNotSetupCode;

  /// No description provided for @setupErrNewerVersion.
  ///
  /// In en, this message translates to:
  /// **'This code needs a newer version of the app. Please update the app.'**
  String get setupErrNewerVersion;

  /// No description provided for @setupErrInvalid.
  ///
  /// In en, this message translates to:
  /// **'Something is missing or not quite right. Please check it, or ask your office.'**
  String get setupErrInvalid;

  /// No description provided for @setupErrSecretKey.
  ///
  /// In en, this message translates to:
  /// **'This code is not meant for devices. Please ask your office for the device setup code.'**
  String get setupErrSecretKey;

  /// No description provided for @setupErrInsecure.
  ///
  /// In en, this message translates to:
  /// **'This address cannot be used. Please ask your office for the device setup code.'**
  String get setupErrInsecure;

  /// No description provided for @setupErrOtherService.
  ///
  /// In en, this message translates to:
  /// **'This code cannot be used with this app. It is for another service. Please ask your office for a new code.'**
  String get setupErrOtherService;

  /// No description provided for @setupErrOtherAddress.
  ///
  /// In en, this message translates to:
  /// **'This address cannot be used with this app. Please check with your office.'**
  String get setupErrOtherAddress;

  /// No description provided for @setUpAgainMenu.
  ///
  /// In en, this message translates to:
  /// **'Set up again'**
  String get setUpAgainMenu;

  /// No description provided for @cameraPermissionDenied.
  ///
  /// In en, this message translates to:
  /// **'Camera access is off. Allow it in the device\'s settings to scan the code.'**
  String get cameraPermissionDenied;

  /// No description provided for @cameraUnavailable.
  ///
  /// In en, this message translates to:
  /// **'The camera cannot be used right now. You can enter the values by hand instead.'**
  String get cameraUnavailable;

  /// No description provided for @cameraBesideApp.
  ///
  /// In en, this message translates to:
  /// **'The camera does not work while another app is open beside Crew. Show Crew on the whole screen to use it.'**
  String get cameraBesideApp;

  /// No description provided for @codePasteHint.
  ///
  /// In en, this message translates to:
  /// **'This screen has no camera. Paste or type the code\'s text here.'**
  String get codePasteHint;

  /// No description provided for @codePasteLabel.
  ///
  /// In en, this message translates to:
  /// **'Code'**
  String get codePasteLabel;

  /// No description provided for @codePasteUse.
  ///
  /// In en, this message translates to:
  /// **'Use this code'**
  String get codePasteUse;

  /// No description provided for @signInTitle.
  ///
  /// In en, this message translates to:
  /// **'Sign in'**
  String get signInTitle;

  /// No description provided for @signInIntro.
  ///
  /// In en, this message translates to:
  /// **'Sign in with the email address your office registered for you. We send you a code by email. No password needed.'**
  String get signInIntro;

  /// No description provided for @signInCodeIntro.
  ///
  /// In en, this message translates to:
  /// **'If {email} has a Buspilot account, a code is on its way. Enter it here.'**
  String signInCodeIntro(String email);

  /// No description provided for @emailLabel.
  ///
  /// In en, this message translates to:
  /// **'Email address'**
  String get emailLabel;

  /// No description provided for @sendCodeButton.
  ///
  /// In en, this message translates to:
  /// **'Send code'**
  String get sendCodeButton;

  /// No description provided for @codeLabel.
  ///
  /// In en, this message translates to:
  /// **'Code from the email'**
  String get codeLabel;

  /// No description provided for @signInButton.
  ///
  /// In en, this message translates to:
  /// **'Sign in'**
  String get signInButton;

  /// No description provided for @otherEmailButton.
  ///
  /// In en, this message translates to:
  /// **'Use another email address'**
  String get otherEmailButton;

  /// No description provided for @appReviewMenu.
  ///
  /// In en, this message translates to:
  /// **'Sign in for app review'**
  String get appReviewMenu;

  /// No description provided for @appReviewLink.
  ///
  /// In en, this message translates to:
  /// **'For app store reviewers only (not for drivers)'**
  String get appReviewLink;

  /// No description provided for @appReviewIntro.
  ///
  /// In en, this message translates to:
  /// **'Only for app store review, with the demo account from the review instructions. Everyone else signs in with the code sent by email.'**
  String get appReviewIntro;

  /// No description provided for @appReviewRateLimited.
  ///
  /// In en, this message translates to:
  /// **'Please wait a minute, then try again.'**
  String get appReviewRateLimited;

  /// No description provided for @passwordLabel.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get passwordLabel;

  /// No description provided for @appReviewWrong.
  ///
  /// In en, this message translates to:
  /// **'The email address or password is not right. Please check them and try again.'**
  String get appReviewWrong;

  /// No description provided for @signOutMenu.
  ///
  /// In en, this message translates to:
  /// **'Sign out'**
  String get signOutMenu;

  /// No description provided for @myNameMenu.
  ///
  /// In en, this message translates to:
  /// **'Your name'**
  String get myNameMenu;

  /// No description provided for @nameAskTitle.
  ///
  /// In en, this message translates to:
  /// **'Please enter your name'**
  String get nameAskTitle;

  /// No description provided for @nameAskBody.
  ///
  /// In en, this message translates to:
  /// **'The office sees it in the staff list and the shift log. You can change it later under “Your name” in the menu.'**
  String get nameAskBody;

  /// No description provided for @nameEditBody.
  ///
  /// In en, this message translates to:
  /// **'The office sees it in the staff list and the shift log.'**
  String get nameEditBody;

  /// No description provided for @nameField.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get nameField;

  /// No description provided for @nameHint.
  ///
  /// In en, this message translates to:
  /// **'For example: Taro Yamada'**
  String get nameHint;

  /// No description provided for @nameLater.
  ///
  /// In en, this message translates to:
  /// **'Later'**
  String get nameLater;

  /// No description provided for @nameTooLong.
  ///
  /// In en, this message translates to:
  /// **'Please use at most 60 characters.'**
  String get nameTooLong;

  /// No description provided for @nameSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Your name could not be saved. Please try again where the signal is better.'**
  String get nameSaveFailed;

  /// No description provided for @nameRefused.
  ///
  /// In en, this message translates to:
  /// **'The name has characters that cannot be used. Please check it.'**
  String get nameRefused;

  /// From 4:00 to 10:59; greetingDay until 16:59, then greetingEvening.
  ///
  /// In en, this message translates to:
  /// **'Good morning'**
  String get greetingMorning;

  /// No description provided for @greetingDay.
  ///
  /// In en, this message translates to:
  /// **'Hello'**
  String get greetingDay;

  /// No description provided for @greetingEvening.
  ///
  /// In en, this message translates to:
  /// **'Good evening'**
  String get greetingEvening;

  /// No description provided for @greetingName.
  ///
  /// In en, this message translates to:
  /// **'{greeting}, {name}'**
  String greetingName(String greeting, String name);

  /// No description provided for @todayPlan.
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get todayPlan;

  /// No description provided for @planNoVehicle.
  ///
  /// In en, this message translates to:
  /// **'No vehicle planned yet. Pick one below.'**
  String get planNoVehicle;

  /// No description provided for @pickVehicle.
  ///
  /// In en, this message translates to:
  /// **'Pick a vehicle'**
  String get pickVehicle;

  /// No description provided for @otherVehicle.
  ///
  /// In en, this message translates to:
  /// **'Another vehicle'**
  String get otherVehicle;

  /// No description provided for @startShiftOn.
  ///
  /// In en, this message translates to:
  /// **'Start the drive on {vehicle}'**
  String startShiftOn(String vehicle);

  /// No description provided for @lastDriven.
  ///
  /// In en, this message translates to:
  /// **'Last time'**
  String get lastDriven;

  /// No description provided for @vehicleHasTracker.
  ///
  /// In en, this message translates to:
  /// **'Has its own tracker'**
  String get vehicleHasTracker;

  /// No description provided for @noVehicles.
  ///
  /// In en, this message translates to:
  /// **'No vehicles are assigned to you yet. Your office can add them. You can still join a driver below.'**
  String get noVehicles;

  /// No description provided for @joinTitle.
  ///
  /// In en, this message translates to:
  /// **'Assistant'**
  String get joinTitle;

  /// No description provided for @joinBody.
  ///
  /// In en, this message translates to:
  /// **'Ride along with a driver as an assistant. This device does not share the location.'**
  String get joinBody;

  /// No description provided for @joinButton.
  ///
  /// In en, this message translates to:
  /// **'Join a driver'**
  String get joinButton;

  /// No description provided for @joinScanTitle.
  ///
  /// In en, this message translates to:
  /// **'Scan the driver\'s code'**
  String get joinScanTitle;

  /// No description provided for @joinScanHint.
  ///
  /// In en, this message translates to:
  /// **'On the driver\'s device, open “Add an assistant” and scan the code shown there.'**
  String get joinScanHint;

  /// No description provided for @joinNotJoinCode.
  ///
  /// In en, this message translates to:
  /// **'This code doesn\'t work here. Ask the driver to open “Add an assistant”.'**
  String get joinNotJoinCode;

  /// No description provided for @joinPickBody.
  ///
  /// In en, this message translates to:
  /// **'Choose the bus you are riding on.'**
  String get joinPickBody;

  /// No description provided for @joinDriver.
  ///
  /// In en, this message translates to:
  /// **'Driver: {name}'**
  String joinDriver(String name);

  /// No description provided for @joinNone.
  ///
  /// In en, this message translates to:
  /// **'There is no bus to join right now.'**
  String get joinNone;

  /// No description provided for @joinMissing.
  ///
  /// In en, this message translates to:
  /// **'Your bus is not here? Pull down to update the list, or scan the code on the driver\'s device.'**
  String get joinMissing;

  /// No description provided for @joinConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Join {vehicle}?'**
  String joinConfirmTitle(String vehicle);

  /// No description provided for @joinConfirmBody.
  ///
  /// In en, this message translates to:
  /// **'You ride along as an assistant. The driver stays the same and can see that you joined.'**
  String get joinConfirmBody;

  /// No description provided for @joinConfirmButton.
  ///
  /// In en, this message translates to:
  /// **'Join'**
  String get joinConfirmButton;

  /// No description provided for @joinShiftEnded.
  ///
  /// In en, this message translates to:
  /// **'This drive has ended.'**
  String get joinShiftEnded;

  /// No description provided for @joinNeedsCode.
  ///
  /// In en, this message translates to:
  /// **'To join this bus, please scan the code on the driver\'s device.'**
  String get joinNeedsCode;

  /// No description provided for @permissionsNeededForShift.
  ///
  /// In en, this message translates to:
  /// **'To start, please allow this device to use its location.'**
  String get permissionsNeededForShift;

  /// No description provided for @takeoverTitle.
  ///
  /// In en, this message translates to:
  /// **'This vehicle is already on the road'**
  String get takeoverTitle;

  /// No description provided for @takeoverBody.
  ///
  /// In en, this message translates to:
  /// **'{driver} has been driving {vehicle} since {time}. Take over?'**
  String takeoverBody(String vehicle, String driver, String time);

  /// No description provided for @takeoverPhoneBody.
  ///
  /// In en, this message translates to:
  /// **'{driver} is still using this device for {vehicle}, since {time}. End that and start yours?'**
  String takeoverPhoneBody(String vehicle, String driver, String time);

  /// No description provided for @takeoverButton.
  ///
  /// In en, this message translates to:
  /// **'Take over'**
  String get takeoverButton;

  /// No description provided for @startBlockedTitle.
  ///
  /// In en, this message translates to:
  /// **'Please contact the office'**
  String get startBlockedTitle;

  /// No description provided for @startBlockedBody.
  ///
  /// In en, this message translates to:
  /// **'Thank you for doing the check. Before you start, the office will go through it with you. Please give them a call; they will tell you what happens next.'**
  String get startBlockedBody;

  /// No description provided for @checklistTitle.
  ///
  /// In en, this message translates to:
  /// **'Check'**
  String get checklistTitle;

  /// App bar title of the alcohol check before the drive; short, so it is not cut off.
  ///
  /// In en, this message translates to:
  /// **'Before driving'**
  String get alcoholTitleBefore;

  /// App bar title of the alcohol check after the drive.
  ///
  /// In en, this message translates to:
  /// **'After driving'**
  String get alcoholTitleAfter;

  /// No description provided for @checklistSend.
  ///
  /// In en, this message translates to:
  /// **'Send'**
  String get checklistSend;

  /// No description provided for @checklistAnswerAll.
  ///
  /// In en, this message translates to:
  /// **'When every item without “(optional)” has an answer, you can send.'**
  String get checklistAnswerAll;

  /// No description provided for @checklistOptional.
  ///
  /// In en, this message translates to:
  /// **'(optional)'**
  String get checklistOptional;

  /// No description provided for @checklistNumberHint.
  ///
  /// In en, this message translates to:
  /// **'Number'**
  String get checklistNumberHint;

  /// No description provided for @checklistPhotoTake.
  ///
  /// In en, this message translates to:
  /// **'Take a photo'**
  String get checklistPhotoTake;

  /// No description provided for @checklistPhotoTakeMore.
  ///
  /// In en, this message translates to:
  /// **'Take another photo'**
  String get checklistPhotoTakeMore;

  /// No description provided for @checklistPhotoNone.
  ///
  /// In en, this message translates to:
  /// **'No photo this time'**
  String get checklistPhotoNone;

  /// No description provided for @checklistPhotoRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove this photo'**
  String get checklistPhotoRemove;

  /// No description provided for @checklistPhotoSends.
  ///
  /// In en, this message translates to:
  /// **'Photos are sent by themselves. Without signal they are sent later.'**
  String get checklistPhotoSends;

  /// No description provided for @checklistPhotoNoCamera.
  ///
  /// In en, this message translates to:
  /// **'This screen cannot take photos. You can send the check without one.'**
  String get checklistPhotoNoCamera;

  /// No description provided for @photosWaiting.
  ///
  /// In en, this message translates to:
  /// **'The photos of your check are sent by themselves when there is signal. You don\'t need to do anything.'**
  String get photosWaiting;

  /// No description provided for @photoHint.
  ///
  /// In en, this message translates to:
  /// **'Show the part you are checking. Please leave people\'s faces out where you can.'**
  String get photoHint;

  /// No description provided for @photoShutter.
  ///
  /// In en, this message translates to:
  /// **'Take the photo'**
  String get photoShutter;

  /// No description provided for @photoPreparing.
  ///
  /// In en, this message translates to:
  /// **'Preparing the photo…'**
  String get photoPreparing;

  /// No description provided for @photoUse.
  ///
  /// In en, this message translates to:
  /// **'Use this photo'**
  String get photoUse;

  /// No description provided for @photoAgain.
  ///
  /// In en, this message translates to:
  /// **'Take it again'**
  String get photoAgain;

  /// No description provided for @photoDenied.
  ///
  /// In en, this message translates to:
  /// **'The app may not use the camera. You can allow it in the device\'s settings. You can also send the check without a photo.'**
  String get photoDenied;

  /// No description provided for @photoUnavailable.
  ///
  /// In en, this message translates to:
  /// **'The camera cannot be used right now. You can send the check without a photo.'**
  String get photoUnavailable;

  /// No description provided for @photoSettings.
  ///
  /// In en, this message translates to:
  /// **'Open the device\'s settings'**
  String get photoSettings;

  /// No description provided for @photoBack.
  ///
  /// In en, this message translates to:
  /// **'Back to the check'**
  String get photoBack;

  /// No description provided for @photoNumber.
  ///
  /// In en, this message translates to:
  /// **'Photo {number}'**
  String photoNumber(int number);

  /// No description provided for @checklistItemFails.
  ///
  /// In en, this message translates to:
  /// **'Noted. The office will see this answer.'**
  String get checklistItemFails;

  /// No description provided for @checklistItemBlocks.
  ///
  /// In en, this message translates to:
  /// **'Noted. With this answer, the office will talk with you before you start.'**
  String get checklistItemBlocks;

  /// No description provided for @checklistFailedNote.
  ///
  /// In en, this message translates to:
  /// **'Sent. Some answers need a look from the office; they will contact you if needed.'**
  String get checklistFailedNote;

  /// No description provided for @checklistSent.
  ///
  /// In en, this message translates to:
  /// **'Check sent.'**
  String get checklistSent;

  /// No description provided for @answerYes.
  ///
  /// In en, this message translates to:
  /// **'Yes'**
  String get answerYes;

  /// No description provided for @answerNo.
  ///
  /// In en, this message translates to:
  /// **'No'**
  String get answerNo;

  /// No description provided for @shiftTitle.
  ///
  /// In en, this message translates to:
  /// **'Today\'s drive'**
  String get shiftTitle;

  /// No description provided for @shiftRoleDriver.
  ///
  /// In en, this message translates to:
  /// **'Driver'**
  String get shiftRoleDriver;

  /// No description provided for @shiftRoleAssistant.
  ///
  /// In en, this message translates to:
  /// **'Assistant'**
  String get shiftRoleAssistant;

  /// No description provided for @shiftSince.
  ///
  /// In en, this message translates to:
  /// **'Since {time}'**
  String shiftSince(String time);

  /// No description provided for @shiftTrackingOn.
  ///
  /// In en, this message translates to:
  /// **'This device shares the bus location.'**
  String get shiftTrackingOn;

  /// No description provided for @shiftTrackingRough.
  ///
  /// In en, this message translates to:
  /// **'The bus location is only rough right now, so riders may not see the bus exactly where it is. The drive goes on as usual.'**
  String get shiftTrackingRough;

  /// No description provided for @shiftTrackingFailed.
  ///
  /// In en, this message translates to:
  /// **'The bus location is not shared yet. Tap “Fix” to allow it.'**
  String get shiftTrackingFailed;

  /// No description provided for @shiftTrackingCar.
  ///
  /// In en, this message translates to:
  /// **'The bus location from the car is shared.'**
  String get shiftTrackingCar;

  /// No description provided for @shiftTrackingCarSilent.
  ///
  /// In en, this message translates to:
  /// **'The car is not sending its location right now. It is shared again as soon as the car sends it.'**
  String get shiftTrackingCarSilent;

  /// No description provided for @shiftTrackedByOtherPhone.
  ///
  /// In en, this message translates to:
  /// **'The driver\'s device shares the bus location.'**
  String get shiftTrackedByOtherPhone;

  /// No description provided for @shiftNoTracking.
  ///
  /// In en, this message translates to:
  /// **'This bus sends its location by itself. This device does not share it.'**
  String get shiftNoTracking;

  /// No description provided for @beforeTripButton.
  ///
  /// In en, this message translates to:
  /// **'Check before a trip'**
  String get beforeTripButton;

  /// No description provided for @noBeforeTripChecklists.
  ///
  /// In en, this message translates to:
  /// **'No checks before trips for this vehicle.'**
  String get noBeforeTripChecklists;

  /// No description provided for @joinCodeButton.
  ///
  /// In en, this message translates to:
  /// **'Add an assistant'**
  String get joinCodeButton;

  /// No description provided for @joinCodeHint.
  ///
  /// In en, this message translates to:
  /// **'Show this code to your assistant.'**
  String get joinCodeHint;

  /// No description provided for @joinCodeTitle.
  ///
  /// In en, this message translates to:
  /// **'Add an assistant'**
  String get joinCodeTitle;

  /// No description provided for @joinCodeBody.
  ///
  /// In en, this message translates to:
  /// **'Your assistant opens “Join a driver” in Buspilot Crew and scans this code. Their device doesn\'t share the bus location.'**
  String get joinCodeBody;

  /// No description provided for @assistantsTitle.
  ///
  /// In en, this message translates to:
  /// **'Assistants'**
  String get assistantsTitle;

  /// No description provided for @assistantsCount.
  ///
  /// In en, this message translates to:
  /// **'Assistants: {count}'**
  String assistantsCount(int count);

  /// No description provided for @assistantsSeparator.
  ///
  /// In en, this message translates to:
  /// **', '**
  String get assistantsSeparator;

  /// No description provided for @assistantsNone.
  ///
  /// In en, this message translates to:
  /// **'No assistant is on this drive right now.'**
  String get assistantsNone;

  /// No description provided for @assistantRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get assistantRemove;

  /// No description provided for @assistantRemoveTitle.
  ///
  /// In en, this message translates to:
  /// **'Remove {name} from this drive?'**
  String assistantRemoveTitle(String name);

  /// No description provided for @assistantRemoveBody.
  ///
  /// In en, this message translates to:
  /// **'To join again, they need the code on your phone.'**
  String get assistantRemoveBody;

  /// No description provided for @shiftNoLongerOn.
  ///
  /// In en, this message translates to:
  /// **'You are no longer on the drive of {vehicle}.'**
  String shiftNoLongerOn(String vehicle);

  /// No description provided for @endShiftButton.
  ///
  /// In en, this message translates to:
  /// **'End the drive'**
  String get endShiftButton;

  /// No description provided for @leaveShiftButton.
  ///
  /// In en, this message translates to:
  /// **'Stop riding along'**
  String get leaveShiftButton;

  /// No description provided for @endShiftConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'End the drive?'**
  String get endShiftConfirmTitle;

  /// No description provided for @endShiftConfirmBody.
  ///
  /// In en, this message translates to:
  /// **'The end-of-drive check comes next. Then this device stops sharing the location.'**
  String get endShiftConfirmBody;

  /// No description provided for @leaveShiftConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Stop riding along?'**
  String get leaveShiftConfirmTitle;

  /// No description provided for @leaveShiftConfirmBody.
  ///
  /// In en, this message translates to:
  /// **'The driver keeps going as before.'**
  String get leaveShiftConfirmBody;

  /// No description provided for @shiftEndedAutomatically.
  ///
  /// In en, this message translates to:
  /// **'Your drive with {vehicle} ended automatically at {time}. This device no longer shares the location.'**
  String shiftEndedAutomatically(String vehicle, String time);

  /// No description provided for @shiftEndedTakeover.
  ///
  /// In en, this message translates to:
  /// **'Your drive with {vehicle} was taken over at {time}. This device no longer shares the location.'**
  String shiftEndedTakeover(String vehicle, String time);

  /// No description provided for @shiftEndedElsewhere.
  ///
  /// In en, this message translates to:
  /// **'Your drive with {vehicle} was ended at {time}. This device no longer shares the location.'**
  String shiftEndedElsewhere(String vehicle, String time);

  /// No description provided for @errNetwork.
  ///
  /// In en, this message translates to:
  /// **'No connection right now. Please check the device\'s signal and try again.'**
  String get errNetwork;

  /// No description provided for @errInvalidCode.
  ///
  /// In en, this message translates to:
  /// **'That code did not work. Please send a new code and try again.'**
  String get errInvalidCode;

  /// No description provided for @errRateLimited.
  ///
  /// In en, this message translates to:
  /// **'Please wait a minute, then send the code again.'**
  String get errRateLimited;

  /// No description provided for @captchaHint.
  ///
  /// In en, this message translates to:
  /// **'Please tick the box so we know you are not a robot.'**
  String get captchaHint;

  /// No description provided for @errCaptchaFailed.
  ///
  /// In en, this message translates to:
  /// **'The check did not work. Please press the button again.'**
  String get errCaptchaFailed;

  /// No description provided for @errCaptchaNotSetUp.
  ///
  /// In en, this message translates to:
  /// **'You cannot sign in with this version of the app. Please update the app, or ask your office.'**
  String get errCaptchaNotSetUp;

  /// No description provided for @errCarScreenSignIn.
  ///
  /// In en, this message translates to:
  /// **'Signing in with an email code does not work on this screen yet. Please ask your office.'**
  String get errCarScreenSignIn;

  /// No description provided for @errSignedOut.
  ///
  /// In en, this message translates to:
  /// **'Please sign in again.'**
  String get errSignedOut;

  /// No description provided for @errNotAllowed.
  ///
  /// In en, this message translates to:
  /// **'This is not set up for you yet. Please ask your office.'**
  String get errNotAllowed;

  /// No description provided for @errVehicleInactive.
  ///
  /// In en, this message translates to:
  /// **'This vehicle is not in use right now. Please pick another one or ask your office.'**
  String get errVehicleInactive;

  /// No description provided for @errDeviceRefused.
  ///
  /// In en, this message translates to:
  /// **'This device cannot be used for this vehicle yet. Please ask your office.'**
  String get errDeviceRefused;

  /// No description provided for @joinCodeOld.
  ///
  /// In en, this message translates to:
  /// **'This code can no longer be used. If you are still on the bus, please ask the driver to show the code again.'**
  String get joinCodeOld;

  /// No description provided for @errTryAgain.
  ///
  /// In en, this message translates to:
  /// **'Please try again.'**
  String get errTryAgain;

  /// No description provided for @errServer.
  ///
  /// In en, this message translates to:
  /// **'That did not work this time. Please try again in a moment; if it happens again, contact your office.'**
  String get errServer;

  /// No description provided for @errServerBusy.
  ///
  /// In en, this message translates to:
  /// **'Buspilot can\'t be reached right now. Please try again in a moment.'**
  String get errServerBusy;

  /// No description provided for @errAnswerTooLong.
  ///
  /// In en, this message translates to:
  /// **'One of your answers is too long. Please make it shorter, then press Send again.'**
  String get errAnswerTooLong;

  /// No description provided for @errLimitToday.
  ///
  /// In en, this message translates to:
  /// **'This cannot be saved today. Please tell your office.'**
  String get errLimitToday;

  /// No description provided for @errLimitReached.
  ///
  /// In en, this message translates to:
  /// **'This cannot be saved. Please tell your office.'**
  String get errLimitReached;

  /// No description provided for @endShiftConfirmBodyNoTracking.
  ///
  /// In en, this message translates to:
  /// **'The end-of-drive check comes next.'**
  String get endShiftConfirmBodyNoTracking;

  /// No description provided for @checklistWhileStopped.
  ///
  /// In en, this message translates to:
  /// **'Please do this while the vehicle is stopped.'**
  String get checklistWhileStopped;

  /// No description provided for @checklistChanged.
  ///
  /// In en, this message translates to:
  /// **'The office has just changed this check. Please answer it again.'**
  String get checklistChanged;

  /// No description provided for @alcoholYes.
  ///
  /// In en, this message translates to:
  /// **'Yes, that\'s right'**
  String get alcoholYes;

  /// No description provided for @alcoholNo.
  ///
  /// In en, this message translates to:
  /// **'No, that\'s not right'**
  String get alcoholNo;

  /// No description provided for @alcoholAddReading.
  ///
  /// In en, this message translates to:
  /// **'Add a detector reading (optional)'**
  String get alcoholAddReading;

  /// No description provided for @alcoholNotedTitle.
  ///
  /// In en, this message translates to:
  /// **'Noted. Thank you.'**
  String get alcoholNotedTitle;

  /// No description provided for @alcoholNotedNo.
  ///
  /// In en, this message translates to:
  /// **'The drive cannot start right now. Please contact the office; they will tell you what happens next.'**
  String get alcoholNotedNo;

  /// No description provided for @alcoholNotedReading.
  ///
  /// In en, this message translates to:
  /// **'The reading is above 0.00, so the drive cannot start right now. Please contact the office; they will tell you what happens next.'**
  String get alcoholNotedReading;

  /// No description provided for @alcoholNotedFull.
  ///
  /// In en, this message translates to:
  /// **'With these answers, the drive cannot start right now. Please contact the office; they will tell you what happens next.'**
  String get alcoholNotedFull;

  /// No description provided for @alcoholAnswerAgain.
  ///
  /// In en, this message translates to:
  /// **'If this was a mistake, answer again'**
  String get alcoholAnswerAgain;

  /// No description provided for @alcoholRecordDriver.
  ///
  /// In en, this message translates to:
  /// **'Driver'**
  String get alcoholRecordDriver;

  /// No description provided for @alcoholRecordVehicle.
  ///
  /// In en, this message translates to:
  /// **'Vehicle'**
  String get alcoholRecordVehicle;

  /// No description provided for @alcoholRecordTime.
  ///
  /// In en, this message translates to:
  /// **'Date and time'**
  String get alcoholRecordTime;

  /// No description provided for @checklistCheckNumber.
  ///
  /// In en, this message translates to:
  /// **'Please check the number (for example 0.00).'**
  String get checklistCheckNumber;

  /// No description provided for @alcoholNoConfirmSend.
  ///
  /// In en, this message translates to:
  /// **'Send “No”'**
  String get alcoholNoConfirmSend;

  /// No description provided for @alcoholNoConfirmBody.
  ///
  /// In en, this message translates to:
  /// **'This answer is kept in the record, and the office will look at it.'**
  String get alcoholNoConfirmBody;

  /// No description provided for @alcoholNoConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Send “No”?'**
  String get alcoholNoConfirmTitle;

  /// No description provided for @alcoholPrefilled.
  ///
  /// In en, this message translates to:
  /// **'Same as last time. Change it if it is different.'**
  String get alcoholPrefilled;

  /// No description provided for @startBlockedAnswerAgain.
  ///
  /// In en, this message translates to:
  /// **'If you answered “No” by mistake, answer again'**
  String get startBlockedAnswerAgain;

  /// A person's display name in a sentence (Japanese adds さん).
  ///
  /// In en, this message translates to:
  /// **'{name}'**
  String personName(String name);

  /// No description provided for @setUpAgainConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Set up this device again?'**
  String get setUpAgainConfirmTitle;

  /// No description provided for @setUpAgainConfirmBody.
  ///
  /// In en, this message translates to:
  /// **'This device stops sharing the location until it is set up again.'**
  String get setUpAgainConfirmBody;

  /// No description provided for @notStaffBodyNoName.
  ///
  /// In en, this message translates to:
  /// **'{email} is not set up for this operator yet. Please ask your office to invite you, or sign out and use another account.'**
  String notStaffBodyNoName(String email);

  /// No description provided for @fixedErrShiftCode.
  ///
  /// In en, this message translates to:
  /// **'This code is for devices where staff sign in. Scan the code of this bus instead.'**
  String get fixedErrShiftCode;

  /// No description provided for @fixedScanTitle.
  ///
  /// In en, this message translates to:
  /// **'Code of the bus'**
  String get fixedScanTitle;

  /// No description provided for @fixedScanHint.
  ///
  /// In en, this message translates to:
  /// **'Point the camera at the bus\'s code in Buspilot Office.'**
  String get fixedScanHint;

  /// No description provided for @fixedShiftCodeTitle.
  ///
  /// In en, this message translates to:
  /// **'This code is for devices where staff sign in'**
  String get fixedShiftCodeTitle;

  /// No description provided for @fixedShiftCodeBody.
  ///
  /// In en, this message translates to:
  /// **'For a device that stays in one bus, open Vehicles in Buspilot Office and press the QR code button of that bus. Then scan the code that appears.'**
  String get fixedShiftCodeBody;

  /// No description provided for @fixedShiftCodeUseSignIn.
  ///
  /// In en, this message translates to:
  /// **'Use with sign-in instead'**
  String get fixedShiftCodeUseSignIn;

  /// No description provided for @fixedTitle.
  ///
  /// In en, this message translates to:
  /// **'Device that stays in one bus'**
  String get fixedTitle;

  /// No description provided for @fixedIntro.
  ///
  /// In en, this message translates to:
  /// **'This device always stays in the same bus. It shares the bus location without anyone signing in.'**
  String get fixedIntro;

  /// No description provided for @fixedHowTo.
  ///
  /// In en, this message translates to:
  /// **'At the office, open Buspilot Office on a computer, go to Vehicles and press the QR code button of this bus. Then scan the code that appears.'**
  String get fixedHowTo;

  /// No description provided for @fixedScanButton.
  ///
  /// In en, this message translates to:
  /// **'Scan the code from the office'**
  String get fixedScanButton;

  /// No description provided for @fixedAdvancedTitle.
  ///
  /// In en, this message translates to:
  /// **'Advanced (for the Buspilot team)'**
  String get fixedAdvancedTitle;

  /// No description provided for @fixedAdvancedBody.
  ///
  /// In en, this message translates to:
  /// **'Enter the address and the ID by hand in the settings. Only needed without a code.'**
  String get fixedAdvancedBody;

  /// No description provided for @fixedManualButton.
  ///
  /// In en, this message translates to:
  /// **'Enter by hand'**
  String get fixedManualButton;

  /// No description provided for @fixedDoneTitle.
  ///
  /// In en, this message translates to:
  /// **'All set'**
  String get fixedDoneTitle;

  /// No description provided for @fixedDoneBody.
  ///
  /// In en, this message translates to:
  /// **'This device is now set up for {vehicle}.'**
  String fixedDoneBody(String vehicle);

  /// No description provided for @fixedDoneBodyNoName.
  ///
  /// In en, this message translates to:
  /// **'This device is now set up for the bus.'**
  String get fixedDoneBodyNoName;

  /// No description provided for @fixedDoneNext.
  ///
  /// In en, this message translates to:
  /// **'Leave it in the bus and press \"Start tracking\".'**
  String get fixedDoneNext;

  /// No description provided for @fixedThisPhone.
  ///
  /// In en, this message translates to:
  /// **'This is the device of {vehicle}'**
  String fixedThisPhone(String vehicle);

  /// No description provided for @fixedMissingTitle.
  ///
  /// In en, this message translates to:
  /// **'The bus settings are missing'**
  String get fixedMissingTitle;

  /// No description provided for @fixedMissingBody.
  ///
  /// In en, this message translates to:
  /// **'Scan the code from the office again.'**
  String get fixedMissingBody;

  /// No description provided for @fixedScanShort.
  ///
  /// In en, this message translates to:
  /// **'Scan'**
  String get fixedScanShort;

  /// No description provided for @fixedUpdateBody.
  ///
  /// In en, this message translates to:
  /// **'Ask the office to show this bus\'s code, and scan it again. Until then the location is shared as before.'**
  String get fixedUpdateBody;

  /// No description provided for @settingsFixFields.
  ///
  /// In en, this message translates to:
  /// **'Some entries are missing or not right. They are marked in red.'**
  String get settingsFixFields;

  /// No description provided for @settingsUnsavedTitle.
  ///
  /// In en, this message translates to:
  /// **'Save the changes?'**
  String get settingsUnsavedTitle;

  /// No description provided for @settingsUnsavedBody.
  ///
  /// In en, this message translates to:
  /// **'You changed settings that are not saved yet.'**
  String get settingsUnsavedBody;

  /// No description provided for @settingsDiscardButton.
  ///
  /// In en, this message translates to:
  /// **'Don\'t save'**
  String get settingsDiscardButton;

  /// No description provided for @settingsScanAgain.
  ///
  /// In en, this message translates to:
  /// **'Missing. Scan the code from the office again.'**
  String get settingsScanAgain;

  /// No description provided for @fixedDoneSending.
  ///
  /// In en, this message translates to:
  /// **'The location is being shared with the new settings.'**
  String get fixedDoneSending;

  /// No description provided for @fixedScanAgainShort.
  ///
  /// In en, this message translates to:
  /// **'Scan again'**
  String get fixedScanAgainShort;

  /// No description provided for @settingsSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'The settings could not be saved. Please try again.'**
  String get settingsSaveFailed;

  /// No description provided for @checkTitle.
  ///
  /// In en, this message translates to:
  /// **'Device check'**
  String get checkTitle;

  /// No description provided for @checkLocation.
  ///
  /// In en, this message translates to:
  /// **'Location'**
  String get checkLocation;

  /// No description provided for @checkConnection.
  ///
  /// In en, this message translates to:
  /// **'Connection'**
  String get checkConnection;

  /// No description provided for @checkBattery.
  ///
  /// In en, this message translates to:
  /// **'Battery'**
  String get checkBattery;

  /// No description provided for @checkReceived.
  ///
  /// In en, this message translates to:
  /// **'Buspilot receives your bus'**
  String get checkReceived;

  /// No description provided for @checkTrip.
  ///
  /// In en, this message translates to:
  /// **'Today\'s trip'**
  String get checkTrip;

  /// No description provided for @checkTripToday.
  ///
  /// In en, this message translates to:
  /// **'Today: {name}'**
  String checkTripToday(String name);

  /// No description provided for @checkTripTodayAt.
  ///
  /// In en, this message translates to:
  /// **'Today: {name}, {time}'**
  String checkTripTodayAt(String name, String time);

  /// No description provided for @checkRiders.
  ///
  /// In en, this message translates to:
  /// **'Riders can see your bus'**
  String get checkRiders;

  /// No description provided for @checkFixLocation.
  ///
  /// In en, this message translates to:
  /// **'Allow Buspilot to use your location all the time.'**
  String get checkFixLocation;

  /// No description provided for @checkFixConnection.
  ///
  /// In en, this message translates to:
  /// **'No connection. Move to a place with signal, or turn on mobile data.'**
  String get checkFixConnection;

  /// No description provided for @checkFixBatteryLow.
  ///
  /// In en, this message translates to:
  /// **'Charge the device.'**
  String get checkFixBatteryLow;

  /// No description provided for @checkFixBatteryBackground.
  ///
  /// In en, this message translates to:
  /// **'Let Buspilot keep running when the screen is closed.'**
  String get checkFixBatteryBackground;

  /// No description provided for @checkFixNotReceived.
  ///
  /// In en, this message translates to:
  /// **'Your position does not arrive. Try again, or call the office.'**
  String get checkFixNotReceived;

  /// No description provided for @checkFixBusPhone.
  ///
  /// In en, this message translates to:
  /// **'The bus\'s position isn\'t arriving yet. Please tell the driver or the office.'**
  String get checkFixBusPhone;

  /// No description provided for @checkFixNoTrip.
  ///
  /// In en, this message translates to:
  /// **'No trip planned for this bus right now. Riders won\'t get alerts.'**
  String get checkFixNoTrip;

  /// No description provided for @checkFixNoTripLeft.
  ///
  /// In en, this message translates to:
  /// **'This bus\'s trips are done for today. Riders won\'t get alerts.'**
  String get checkFixNoTripLeft;

  /// No description provided for @checkFixOtherVehicles.
  ///
  /// In en, this message translates to:
  /// **'Today\'s trips are set for other buses. If that\'s not right, please tell the office.'**
  String get checkFixOtherVehicles;

  /// No description provided for @checkFixRiders.
  ///
  /// In en, this message translates to:
  /// **'Riders can\'t see this trip. Please tell the office.'**
  String get checkFixRiders;

  /// No description provided for @checkOpenSettings.
  ///
  /// In en, this message translates to:
  /// **'Open settings'**
  String get checkOpenSettings;

  /// No description provided for @checkAllow.
  ///
  /// In en, this message translates to:
  /// **'Allow'**
  String get checkAllow;

  /// No description provided for @checkAllSet.
  ///
  /// In en, this message translates to:
  /// **'All set. Riders can see your bus.'**
  String get checkAllSet;

  /// No description provided for @checkAllSetShort.
  ///
  /// In en, this message translates to:
  /// **'All set.'**
  String get checkAllSetShort;

  /// No description provided for @checkThingsToFix.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{One thing to fix} other{{count} things to fix}}'**
  String checkThingsToFix(int count);

  /// No description provided for @checkRunning.
  ///
  /// In en, this message translates to:
  /// **'Checking…'**
  String get checkRunning;

  /// No description provided for @checkOnTrip.
  ///
  /// In en, this message translates to:
  /// **'The bus is on a trip. Check again when it has stopped.'**
  String get checkOnTrip;

  /// No description provided for @checkDone.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get checkDone;

  /// No description provided for @checkAgain.
  ///
  /// In en, this message translates to:
  /// **'Check again'**
  String get checkAgain;

  /// No description provided for @checkStateOk.
  ///
  /// In en, this message translates to:
  /// **'OK'**
  String get checkStateOk;

  /// No description provided for @checkStateWarn.
  ///
  /// In en, this message translates to:
  /// **'Needs a look'**
  String get checkStateWarn;

  /// No description provided for @checkRowTitle.
  ///
  /// In en, this message translates to:
  /// **'Device check'**
  String get checkRowTitle;

  /// No description provided for @checkRowOk.
  ///
  /// In en, this message translates to:
  /// **'All set'**
  String get checkRowOk;

  /// No description provided for @checkRowWarn.
  ///
  /// In en, this message translates to:
  /// **'Something to fix'**
  String get checkRowWarn;

  /// No description provided for @checkRowHint.
  ///
  /// In en, this message translates to:
  /// **'Location, connection and whether riders can see your bus'**
  String get checkRowHint;

  /// No description provided for @checkFixService.
  ///
  /// In en, this message translates to:
  /// **'Buspilot can\'t check right now. Try again in a moment, or tell the office.'**
  String get checkFixService;

  /// No description provided for @roadTitle.
  ///
  /// In en, this message translates to:
  /// **'On the road'**
  String get roadTitle;

  /// No description provided for @roadShiftDetails.
  ///
  /// In en, this message translates to:
  /// **'Shift details'**
  String get roadShiftDetails;

  /// No description provided for @roadOpen.
  ///
  /// In en, this message translates to:
  /// **'On-the-road screen'**
  String get roadOpen;

  /// No description provided for @roadOpenHint.
  ///
  /// In en, this message translates to:
  /// **'Next stop and the plan'**
  String get roadOpenHint;

  /// No description provided for @roadNextStop.
  ///
  /// In en, this message translates to:
  /// **'Next stop'**
  String get roadNextStop;

  /// No description provided for @roadNextStops.
  ///
  /// In en, this message translates to:
  /// **'Next stops'**
  String get roadNextStops;

  /// No description provided for @roadAnyOrder.
  ///
  /// In en, this message translates to:
  /// **'In any order'**
  String get roadAnyOrder;

  /// No description provided for @roadAnyOrderAhead.
  ///
  /// In en, this message translates to:
  /// **'In any order'**
  String get roadAnyOrderAhead;

  /// No description provided for @roadWait.
  ///
  /// In en, this message translates to:
  /// **'Wait here'**
  String get roadWait;

  /// No description provided for @roadGo.
  ///
  /// In en, this message translates to:
  /// **'Go when ready'**
  String get roadGo;

  /// No description provided for @roadLastStop.
  ///
  /// In en, this message translates to:
  /// **'Last stop'**
  String get roadLastStop;

  /// No description provided for @roadToFirstStop.
  ///
  /// In en, this message translates to:
  /// **'First stop'**
  String get roadToFirstStop;

  /// No description provided for @roadStopsLeft.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{No more stops} =1{1 more stop} other{{count} more stops}}'**
  String roadStopsLeft(int count);

  /// No description provided for @roadTo.
  ///
  /// In en, this message translates to:
  /// **'To {name}'**
  String roadTo(String name);

  /// No description provided for @roadStopNumber.
  ///
  /// In en, this message translates to:
  /// **'Stop {number}'**
  String roadStopNumber(int number);

  /// No description provided for @roadRiders.
  ///
  /// In en, this message translates to:
  /// **'Riders can see your bus'**
  String get roadRiders;

  /// No description provided for @roadPositionMissing.
  ///
  /// In en, this message translates to:
  /// **'Your position is not arriving. Please tell the office when you stop.'**
  String get roadPositionMissing;

  /// No description provided for @roadOffRoute.
  ///
  /// In en, this message translates to:
  /// **'Off the usual route. Riders see the last expected times.'**
  String get roadOffRoute;

  /// No description provided for @roadOffline.
  ///
  /// In en, this message translates to:
  /// **'No connection. The screen updates by itself.'**
  String get roadOffline;

  /// No description provided for @shiftKeptOffline.
  ///
  /// In en, this message translates to:
  /// **'No connection. Your shift as last loaded; the screen updates by itself.'**
  String get shiftKeptOffline;

  /// No description provided for @checkInKeptOnly.
  ///
  /// In en, this message translates to:
  /// **'No connection right now. This is what was last loaded on this device.'**
  String get checkInKeptOnly;

  /// No description provided for @errStartNotSent.
  ///
  /// In en, this message translates to:
  /// **'This works once the start of your drive has been sent. You can drive on as usual.'**
  String get errStartNotSent;

  /// No description provided for @checkInKept.
  ///
  /// In en, this message translates to:
  /// **'No connection right now. This is what was last loaded on this device. You can start driving as usual; it will be sent when there is signal.'**
  String get checkInKept;

  /// No description provided for @checkInNotLoaded.
  ///
  /// In en, this message translates to:
  /// **'No connection right now. Your buses are not on this device yet. They appear here once there is signal.'**
  String get checkInNotLoaded;

  /// No description provided for @startNeedsSignal.
  ///
  /// In en, this message translates to:
  /// **'No connection right now. The checks for this bus are not on this device yet. The drive can start once there is signal.'**
  String get startNeedsSignal;

  /// No description provided for @shiftStartWaiting.
  ///
  /// In en, this message translates to:
  /// **'Your drive has started. It will be sent when there is signal.'**
  String get shiftStartWaiting;

  /// No description provided for @shiftStartRefused.
  ///
  /// In en, this message translates to:
  /// **'The office needs to look at the record of one of your drives. It is kept on this device. Please mention it to the office after the drive.'**
  String get shiftStartRefused;

  /// No description provided for @shiftStartUndelivered.
  ///
  /// In en, this message translates to:
  /// **'A drive you started without signal could not be sent. Please tell the office.'**
  String get shiftStartUndelivered;

  /// No description provided for @shiftEndWaiting.
  ///
  /// In en, this message translates to:
  /// **'Your drive has ended. It will be sent when there is signal.'**
  String get shiftEndWaiting;

  /// No description provided for @shiftLeaveWaiting.
  ///
  /// In en, this message translates to:
  /// **'You stopped riding along. It will be sent when there is signal.'**
  String get shiftLeaveWaiting;

  /// No description provided for @endCheckUndelivered.
  ///
  /// In en, this message translates to:
  /// **'One of your checks could not be sent. Please tell the office.'**
  String get endCheckUndelivered;

  /// No description provided for @checklistFailedQueuedNote.
  ///
  /// In en, this message translates to:
  /// **'Saved on this device. Some answers need a look from the office; they will see them once there is signal.'**
  String get checklistFailedQueuedNote;

  /// No description provided for @positionsKept.
  ///
  /// In en, this message translates to:
  /// **'{n, plural, =1{1 position kept, sent when there is signal.} other{{n} positions kept, sent when there is signal.}}'**
  String positionsKept(int n);

  /// No description provided for @roadSignedOut.
  ///
  /// In en, this message translates to:
  /// **'This screen is not updating right now. The drive and the bus location go on as usual.'**
  String get roadSignedOut;

  /// No description provided for @shiftSignInLater.
  ///
  /// In en, this message translates to:
  /// **'You were signed out. The drive and the bus location go on as usual. Please sign in after your drive.'**
  String get shiftSignInLater;

  /// No description provided for @shiftBusScreenLater.
  ///
  /// In en, this message translates to:
  /// **'This screen lost its link to the office. The drive and the bus location go on as usual. Please tell the office after your drive.'**
  String get shiftBusScreenLater;

  /// No description provided for @signInStoppedTitle.
  ///
  /// In en, this message translates to:
  /// **'Is the bus stopped?'**
  String get signInStoppedTitle;

  /// No description provided for @signInStoppedBody.
  ///
  /// In en, this message translates to:
  /// **'Please sign in only while the bus is stopped. After your drive is fine too.'**
  String get signInStoppedBody;

  /// No description provided for @errOtherPersonsShift.
  ///
  /// In en, this message translates to:
  /// **'Someone else\'s drive is still open on this device. Go back to the drive and end it, then you can sign in.'**
  String get errOtherPersonsShift;

  /// No description provided for @signInBackToDrive.
  ///
  /// In en, this message translates to:
  /// **'Back to the drive'**
  String get signInBackToDrive;

  /// No description provided for @signInDriveGoesOn.
  ///
  /// In en, this message translates to:
  /// **'The drive and the bus location go on while you sign in.'**
  String get signInDriveGoesOn;

  /// No description provided for @signInEndWaits.
  ///
  /// In en, this message translates to:
  /// **'The end of a drive is saved on this device. It goes to the office when the same person signs in.'**
  String get signInEndWaits;

  /// No description provided for @roadOfflineFollowing.
  ///
  /// In en, this message translates to:
  /// **'No connection. The next stop is shown from this device\'s location.'**
  String get roadOfflineFollowing;

  /// No description provided for @roadOfflineKept.
  ///
  /// In en, this message translates to:
  /// **'No connection. Shown as of {time}. The screen updates by itself.'**
  String roadOfflineKept(String time);

  /// No description provided for @roadStripLabel.
  ///
  /// In en, this message translates to:
  /// **'{passed} of {total} stops done'**
  String roadStripLabel(int passed, int total);

  /// No description provided for @roadStopsDone.
  ///
  /// In en, this message translates to:
  /// **'{count} done'**
  String roadStopsDone(int count);

  /// No description provided for @roadMoreStops.
  ///
  /// In en, this message translates to:
  /// **'…+{count}'**
  String roadMoreStops(int count);

  /// No description provided for @roadDashLocationOk.
  ///
  /// In en, this message translates to:
  /// **'Location: OK'**
  String get roadDashLocationOk;

  /// No description provided for @roadDashLocationWaiting.
  ///
  /// In en, this message translates to:
  /// **'Location: waiting'**
  String get roadDashLocationWaiting;

  /// No description provided for @roadDashConnectionOk.
  ///
  /// In en, this message translates to:
  /// **'Connection: OK'**
  String get roadDashConnectionOk;

  /// No description provided for @roadDashConnectionWaiting.
  ///
  /// In en, this message translates to:
  /// **'Connection: waiting'**
  String get roadDashConnectionWaiting;

  /// No description provided for @roadDashRidersWaiting.
  ///
  /// In en, this message translates to:
  /// **'Riders can\'t see the bus yet'**
  String get roadDashRidersWaiting;

  /// No description provided for @roadDashOpenCheck.
  ///
  /// In en, this message translates to:
  /// **'Open the device check'**
  String get roadDashOpenCheck;

  /// No description provided for @roadDashRidersUnknown.
  ///
  /// In en, this message translates to:
  /// **'Riders: checking'**
  String get roadDashRidersUnknown;

  /// No description provided for @roadPlannedArrival.
  ///
  /// In en, this message translates to:
  /// **'planned {time}'**
  String roadPlannedArrival(String time);

  /// No description provided for @roadDeparts.
  ///
  /// In en, this message translates to:
  /// **'departs {time}'**
  String roadDeparts(String time);

  /// No description provided for @roadListDone.
  ///
  /// In en, this message translates to:
  /// **'Left'**
  String get roadListDone;

  /// No description provided for @roadListPassed.
  ///
  /// In en, this message translates to:
  /// **'Passed without stopping'**
  String get roadListPassed;

  /// No description provided for @roadListHere.
  ///
  /// In en, this message translates to:
  /// **'The bus is here'**
  String get roadListHere;

  /// No description provided for @roadListOnTheWay.
  ///
  /// In en, this message translates to:
  /// **'On the way'**
  String get roadListOnTheWay;

  /// No description provided for @roadListOnTheWayTo.
  ///
  /// In en, this message translates to:
  /// **'On the way to {name}'**
  String roadListOnTheWayTo(String name);

  /// No description provided for @roadViewDriving.
  ///
  /// In en, this message translates to:
  /// **'Next stop'**
  String get roadViewDriving;

  /// No description provided for @roadViewStops.
  ///
  /// In en, this message translates to:
  /// **'All stops'**
  String get roadViewStops;

  /// No description provided for @roadViewMap.
  ///
  /// In en, this message translates to:
  /// **'Map'**
  String get roadViewMap;

  /// No description provided for @roadMapNone.
  ///
  /// In en, this message translates to:
  /// **'No map for this trip.'**
  String get roadMapNone;

  /// No description provided for @roadMapHeadingUp.
  ///
  /// In en, this message translates to:
  /// **'Direction of travel up'**
  String get roadMapHeadingUp;

  /// No description provided for @roadMapNorthUp.
  ///
  /// In en, this message translates to:
  /// **'North up'**
  String get roadMapNorthUp;

  /// No description provided for @roadMapOverview.
  ///
  /// In en, this message translates to:
  /// **'3D, wide'**
  String get roadMapOverview;

  /// No description provided for @roadMapClose.
  ///
  /// In en, this message translates to:
  /// **'3D, close'**
  String get roadMapClose;

  /// No description provided for @roadMapView.
  ///
  /// In en, this message translates to:
  /// **'Map view: {view}. Tap for the next one.'**
  String roadMapView(String view);

  /// No description provided for @otherBusTripsBody.
  ///
  /// In en, this message translates to:
  /// **'Today\'s trips are on {vehicle}. Drive {vehicle}?'**
  String otherBusTripsBody(String vehicle);

  /// No description provided for @otherBusPlanBody.
  ///
  /// In en, this message translates to:
  /// **'Today\'s plan is {vehicle}. Drive {vehicle}?'**
  String otherBusPlanBody(String vehicle);

  /// No description provided for @otherBusKeepNote.
  ///
  /// In en, this message translates to:
  /// **'Using {vehicle} today, for example as a spare bus? Then keep it; that\'s fine.'**
  String otherBusKeepNote(String vehicle);

  /// No description provided for @otherBusDrive.
  ///
  /// In en, this message translates to:
  /// **'Drive {vehicle}'**
  String otherBusDrive(String vehicle);

  /// No description provided for @otherBusKeep.
  ///
  /// In en, this message translates to:
  /// **'Keep {vehicle}'**
  String otherBusKeep(String vehicle);

  /// No description provided for @changeBusButton.
  ///
  /// In en, this message translates to:
  /// **'Change bus'**
  String get changeBusButton;

  /// No description provided for @changeBusHint.
  ///
  /// In en, this message translates to:
  /// **'When you drive another bus'**
  String get changeBusHint;

  /// No description provided for @changeBusTitle.
  ///
  /// In en, this message translates to:
  /// **'Change bus'**
  String get changeBusTitle;

  /// No description provided for @changeBusBody.
  ///
  /// In en, this message translates to:
  /// **'Choose the bus you drive now. The drive goes on, and your alcohol check still counts. If this bus has its own check, it comes next.'**
  String get changeBusBody;

  /// No description provided for @changeBusTodayTrips.
  ///
  /// In en, this message translates to:
  /// **'Today\'s trips'**
  String get changeBusTodayTrips;

  /// No description provided for @changeBusNoOther.
  ///
  /// In en, this message translates to:
  /// **'There is no other bus you can choose.'**
  String get changeBusNoOther;

  /// No description provided for @changeBusDone.
  ///
  /// In en, this message translates to:
  /// **'You are on {vehicle} now.'**
  String changeBusDone(String vehicle);

  /// No description provided for @permissionsNeededForChange.
  ///
  /// In en, this message translates to:
  /// **'To share this bus\'s location, the device needs the location permission. The drive goes on as it was.'**
  String get permissionsNeededForChange;

  /// No description provided for @changeBlockedBody.
  ///
  /// In en, this message translates to:
  /// **'Thank you for doing the check. Before you change the bus, the office will go through it with you. Please give them a call; they will tell you what happens next.'**
  String get changeBlockedBody;

  /// No description provided for @updateRequiredTitle.
  ///
  /// In en, this message translates to:
  /// **'Please update the app'**
  String get updateRequiredTitle;

  /// No description provided for @updateRequiredBody.
  ///
  /// In en, this message translates to:
  /// **'This version can no longer be used. Please update the app in the Play Store.'**
  String get updateRequiredBody;

  /// No description provided for @updateRequiredButton.
  ///
  /// In en, this message translates to:
  /// **'Open the Play Store'**
  String get updateRequiredButton;

  /// No description provided for @updateRequiredHelp.
  ///
  /// In en, this message translates to:
  /// **'If you cannot update, please ask your office.'**
  String get updateRequiredHelp;

  /// No description provided for @updateStoreNotOpened.
  ///
  /// In en, this message translates to:
  /// **'The Play Store did not open. Please open it from the home screen and search for Buspilot Crew.'**
  String get updateStoreNotOpened;

  /// No description provided for @updateAvailableBody.
  ///
  /// In en, this message translates to:
  /// **'A new version of the app is available. You can update it when it is convenient.'**
  String get updateAvailableBody;

  /// No description provided for @updateAvailableButton.
  ///
  /// In en, this message translates to:
  /// **'Update'**
  String get updateAvailableButton;

  /// Menu entry that opens Crew's release notes on the website. Not shown during a shift.
  ///
  /// In en, this message translates to:
  /// **'What\'s new'**
  String get whatsNewMenu;

  /// Read by screen readers for the small dot next to the menu entry, before a shift.
  ///
  /// In en, this message translates to:
  /// **'A new version is available'**
  String get whatsNewNewer;

  /// Shown when the browser did not open the What's new page.
  ///
  /// In en, this message translates to:
  /// **'The page did not open. Please try again later.'**
  String get whatsNewNotOpened;

  /// Tag on the card of the person's vehicle booking for today, on the start screen.
  ///
  /// In en, this message translates to:
  /// **'Today\'s booking'**
  String get bookingToday;

  /// No description provided for @bookingNoVehicleName.
  ///
  /// In en, this message translates to:
  /// **'Vehicle'**
  String get bookingNoVehicleName;

  /// Shown on a booking card when today's bookings could not be read (for example no connection).
  ///
  /// In en, this message translates to:
  /// **'Last loaded on this device; it may have changed since.'**
  String get bookingKept;

  /// The booked vehicle is not one the person may start a drive on.
  ///
  /// In en, this message translates to:
  /// **'This vehicle is not on your list yet, so the drive cannot start from here. Please tell your office, or pick another vehicle below.'**
  String get bookingNotYourVehicle;

  /// Button on the booking card once the booking has started.
  ///
  /// In en, this message translates to:
  /// **'After the trip: add a record (optional)'**
  String get bookingLogAdd;

  /// No description provided for @bookingLogDone.
  ///
  /// In en, this message translates to:
  /// **'Recorded after the trip'**
  String get bookingLogDone;

  /// No description provided for @bookingLogEdit.
  ///
  /// In en, this message translates to:
  /// **'Change record'**
  String get bookingLogEdit;

  /// Title of the optional trip log screen (km, fuel, a note).
  ///
  /// In en, this message translates to:
  /// **'After the trip'**
  String get bookingLogTitle;

  /// No description provided for @bookingLogIntro.
  ///
  /// In en, this message translates to:
  /// **'All of this is optional. Fill in only what you know.'**
  String get bookingLogIntro;

  /// No description provided for @bookingLogKm.
  ///
  /// In en, this message translates to:
  /// **'Distance'**
  String get bookingLogKm;

  /// No description provided for @bookingLogFuel.
  ///
  /// In en, this message translates to:
  /// **'Fuel added'**
  String get bookingLogFuel;

  /// No description provided for @bookingLogNotes.
  ///
  /// In en, this message translates to:
  /// **'Notes'**
  String get bookingLogNotes;

  /// No description provided for @bookingLogNotesExample.
  ///
  /// In en, this message translates to:
  /// **'e.g. left mirror scratched'**
  String get bookingLogNotesExample;

  /// No description provided for @bookingLogSave.
  ///
  /// In en, this message translates to:
  /// **'Save record'**
  String get bookingLogSave;

  /// Closes the trip log without saving.
  ///
  /// In en, this message translates to:
  /// **'Not now'**
  String get bookingLogSkip;

  /// No description provided for @bookingLogSaved.
  ///
  /// In en, this message translates to:
  /// **'Record saved'**
  String get bookingLogSaved;

  /// No description provided for @bookingLogNumberInvalid.
  ///
  /// In en, this message translates to:
  /// **'Please enter a number of 0 or more, with at most one decimal (distance up to 100,000 km, fuel up to 10,000 L).'**
  String get bookingLogNumberInvalid;

  /// No description provided for @bookingLogRefused.
  ///
  /// In en, this message translates to:
  /// **'This booking cannot get a record yet (it has not started, or it was cancelled).'**
  String get bookingLogRefused;

  /// No description provided for @bookingLogNotAllowed.
  ///
  /// In en, this message translates to:
  /// **'Only the booking\'s driver and staff who book vehicles can record it.'**
  String get bookingLogNotAllowed;

  /// Rare: the notes fit the counter but are longer than the server takes (emoji count as several characters).
  ///
  /// In en, this message translates to:
  /// **'The notes are too long. Please shorten them a little.'**
  String get bookingLogNotesTooLong;

  /// No description provided for @endTripButton.
  ///
  /// In en, this message translates to:
  /// **'End this trip'**
  String get endTripButton;

  /// No description provided for @endTripHintPlanned.
  ///
  /// In en, this message translates to:
  /// **'Before departure: the trip won\'t run'**
  String get endTripHintPlanned;

  /// No description provided for @endTripHintActive.
  ///
  /// In en, this message translates to:
  /// **'The trip ends where the bus is now'**
  String get endTripHintActive;

  /// No description provided for @endTripTitlePlanned.
  ///
  /// In en, this message translates to:
  /// **'Cancel this trip?'**
  String get endTripTitlePlanned;

  /// No description provided for @endTripTitleActive.
  ///
  /// In en, this message translates to:
  /// **'End this trip here?'**
  String get endTripTitleActive;

  /// No description provided for @endTripBody.
  ///
  /// In en, this message translates to:
  /// **'Riders who follow this trip are told that the bus won\'t come.'**
  String get endTripBody;

  /// No description provided for @endTripReason.
  ///
  /// In en, this message translates to:
  /// **'Reason (optional)'**
  String get endTripReason;

  /// No description provided for @endTripReasonBreakdown.
  ///
  /// In en, this message translates to:
  /// **'Breakdown'**
  String get endTripReasonBreakdown;

  /// No description provided for @endTripReasonAccident.
  ///
  /// In en, this message translates to:
  /// **'Accident'**
  String get endTripReasonAccident;

  /// No description provided for @endTripReasonRoadClosed.
  ///
  /// In en, this message translates to:
  /// **'Road closed'**
  String get endTripReasonRoadClosed;

  /// No description provided for @endTripReasonOther.
  ///
  /// In en, this message translates to:
  /// **'Other'**
  String get endTripReasonOther;

  /// No description provided for @endTripBack.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get endTripBack;

  /// No description provided for @endTripConfirmPlanned.
  ///
  /// In en, this message translates to:
  /// **'Cancel the trip'**
  String get endTripConfirmPlanned;

  /// No description provided for @endTripConfirmActive.
  ///
  /// In en, this message translates to:
  /// **'End here'**
  String get endTripConfirmActive;

  /// No description provided for @endTripDoneCancelled.
  ///
  /// In en, this message translates to:
  /// **'The trip won\'t run. Riders who follow it are told.'**
  String get endTripDoneCancelled;

  /// No description provided for @endTripDoneEnded.
  ///
  /// In en, this message translates to:
  /// **'The trip ended here. Riders who follow it are told.'**
  String get endTripDoneEnded;

  /// No description provided for @endTripDoneCompleted.
  ///
  /// In en, this message translates to:
  /// **'The trip is complete.'**
  String get endTripDoneCompleted;

  /// No description provided for @endTripAlreadyEnded.
  ///
  /// In en, this message translates to:
  /// **'This trip has already ended.'**
  String get endTripAlreadyEnded;

  /// No description provided for @endTripNotAllowed.
  ///
  /// In en, this message translates to:
  /// **'Only the office can end this trip. Please contact the office.'**
  String get endTripNotAllowed;

  /// No description provided for @roadMenuWhenStopped.
  ///
  /// In en, this message translates to:
  /// **'Available when the bus has stopped.'**
  String get roadMenuWhenStopped;

  /// No description provided for @roadOpenMaps.
  ///
  /// In en, this message translates to:
  /// **'Directions in Google Maps'**
  String get roadOpenMaps;

  /// No description provided for @roadMapsTitle.
  ///
  /// In en, this message translates to:
  /// **'Open Google Maps?'**
  String get roadMapsTitle;

  /// No description provided for @roadMapsBody.
  ///
  /// In en, this message translates to:
  /// **'Google Maps shows the way to {destination}. It does not know the route of this trip and may take other roads. The bus\'s position is sent as before. To come back, open Buspilot Crew again.\n\nGoogle Maps plans routes for cars. With a large bus, watch for height and width limits.'**
  String roadMapsBody(String destination);

  /// No description provided for @roadMapsOpen.
  ///
  /// In en, this message translates to:
  /// **'Open Google Maps'**
  String get roadMapsOpen;

  /// No description provided for @roadMapsFailed.
  ///
  /// In en, this message translates to:
  /// **'Google Maps could not be opened.'**
  String get roadMapsFailed;

  /// No description provided for @roadMapsLastStop.
  ///
  /// In en, this message translates to:
  /// **'the last stop'**
  String get roadMapsLastStop;

  /// No description provided for @endTripChanged.
  ///
  /// In en, this message translates to:
  /// **'The trip has changed. Please look again.'**
  String get endTripChanged;

  /// No description provided for @busScreenSetupSectionTitle.
  ///
  /// In en, this message translates to:
  /// **'Screen that stays in one bus'**
  String get busScreenSetupSectionTitle;

  /// No description provided for @busScreenSetupSectionBody.
  ///
  /// In en, this message translates to:
  /// **'For a tablet or the car\'s own screen in one bus. Crew tap their name on it to start a shift, without signing in. You need a code from the bus in Buspilot Office.'**
  String get busScreenSetupSectionBody;

  /// No description provided for @busScreenSetupButton.
  ///
  /// In en, this message translates to:
  /// **'Use as the bus screen'**
  String get busScreenSetupButton;

  /// No description provided for @busScreenSetupTitle.
  ///
  /// In en, this message translates to:
  /// **'Bus screen'**
  String get busScreenSetupTitle;

  /// No description provided for @busScreenSetupBody.
  ///
  /// In en, this message translates to:
  /// **'Enter the code that Buspilot Office shows for this bus\'s screen. The code works once, for 30 minutes.'**
  String get busScreenSetupBody;

  /// No description provided for @busScreenCodeLabel.
  ///
  /// In en, this message translates to:
  /// **'Code'**
  String get busScreenCodeLabel;

  /// No description provided for @busScreenConnectButton.
  ///
  /// In en, this message translates to:
  /// **'Connect'**
  String get busScreenConnectButton;

  /// No description provided for @busScreenConnecting.
  ///
  /// In en, this message translates to:
  /// **'Connecting…'**
  String get busScreenConnecting;

  /// No description provided for @busScreenCodeInvalid.
  ///
  /// In en, this message translates to:
  /// **'This code does not work. Check it, or make a new code in Buspilot Office.'**
  String get busScreenCodeInvalid;

  /// No description provided for @busScreenCodeOffline.
  ///
  /// In en, this message translates to:
  /// **'No connection. Check the internet connection and try again.'**
  String get busScreenCodeOffline;

  /// No description provided for @busScreenCodeFailed.
  ///
  /// In en, this message translates to:
  /// **'The screen could not be connected. Please make a new code in Buspilot Office and try again.'**
  String get busScreenCodeFailed;

  /// No description provided for @busScreenPickName.
  ///
  /// In en, this message translates to:
  /// **'Tap your name to start.'**
  String get busScreenPickName;

  /// No description provided for @busScreenNoName.
  ///
  /// In en, this message translates to:
  /// **'No name'**
  String get busScreenNoName;

  /// No description provided for @busScreenAssistantOwnPhone.
  ///
  /// In en, this message translates to:
  /// **'You are on this shift as an assistant. Please use your own phone.'**
  String get busScreenAssistantOwnPhone;

  /// No description provided for @busScreenPlanned.
  ///
  /// In en, this message translates to:
  /// **'Planned {start}–{end}'**
  String busScreenPlanned(String start, String end);

  /// No description provided for @busScreenNoCrew.
  ///
  /// In en, this message translates to:
  /// **'Nobody is on this bus\'s list today. Names appear here once the office adds drivers to this bus or plans today\'s shifts in Buspilot Office.'**
  String get busScreenNoCrew;

  /// No description provided for @busScreenNotOnList.
  ///
  /// In en, this message translates to:
  /// **'This name is not on today\'s list. Please tap your name again, or ask the office.'**
  String get busScreenNotOnList;

  /// No description provided for @busScreenShiftOpen.
  ///
  /// In en, this message translates to:
  /// **'{name} is on a shift with this bus.'**
  String busScreenShiftOpen(String name);

  /// No description provided for @busScreenShiftOpenNoName.
  ///
  /// In en, this message translates to:
  /// **'Someone is on a shift with this bus.'**
  String get busScreenShiftOpenNoName;

  /// No description provided for @busScreenInactive.
  ///
  /// In en, this message translates to:
  /// **'This bus is not in use in Buspilot Office. Shifts can start once the office puts it back in use.'**
  String get busScreenInactive;

  /// No description provided for @busScreenDisconnected.
  ///
  /// In en, this message translates to:
  /// **'This screen is no longer connected to the bus. To use it again, make a new code in Buspilot Office and set up again.'**
  String get busScreenDisconnected;

  /// No description provided for @busScreenOtherPerson.
  ///
  /// In en, this message translates to:
  /// **'Back to the names'**
  String get busScreenOtherPerson;

  /// No description provided for @settingsLockedNote.
  ///
  /// In en, this message translates to:
  /// **'The office sets where this device sends positions, and its ID. Only the end of the ID is shown; the token is hidden.'**
  String get settingsLockedNote;

  /// No description provided for @settingsUnlockLongPress.
  ///
  /// In en, this message translates to:
  /// **'Show and change (press and hold)'**
  String get settingsUnlockLongPress;

  /// No description provided for @settingsUnlockHint.
  ///
  /// In en, this message translates to:
  /// **'Press and hold to show them.'**
  String get settingsUnlockHint;

  /// No description provided for @settingsUnlockTitle.
  ///
  /// In en, this message translates to:
  /// **'Show the ID and the token?'**
  String get settingsUnlockTitle;

  /// No description provided for @settingsUnlockBody.
  ///
  /// In en, this message translates to:
  /// **'With them, positions can be sent for this bus. Show them only when the office asks you to. After a change, positions may stop arriving.'**
  String get settingsUnlockBody;

  /// No description provided for @settingsUnlockButton.
  ///
  /// In en, this message translates to:
  /// **'Show'**
  String get settingsUnlockButton;

  /// No description provided for @cardSignIn.
  ///
  /// In en, this message translates to:
  /// **'Sign in with your staff card'**
  String get cardSignIn;

  /// No description provided for @emailSignIn.
  ///
  /// In en, this message translates to:
  /// **'Sign in with email'**
  String get emailSignIn;

  /// No description provided for @cardScanHint.
  ///
  /// In en, this message translates to:
  /// **'Hold the QR code on your card in front of the camera.'**
  String get cardScanHint;

  /// No description provided for @scanLightOn.
  ///
  /// In en, this message translates to:
  /// **'Turn the light on'**
  String get scanLightOn;

  /// No description provided for @scanLightOff.
  ///
  /// In en, this message translates to:
  /// **'Turn the light off'**
  String get scanLightOff;

  /// No description provided for @cardPin.
  ///
  /// In en, this message translates to:
  /// **'Type your 4-digit PIN.'**
  String get cardPin;

  /// No description provided for @cardStartCode.
  ///
  /// In en, this message translates to:
  /// **'Type the start code from your office.'**
  String get cardStartCode;

  /// No description provided for @cardNewPin.
  ///
  /// In en, this message translates to:
  /// **'Choose a 4-digit PIN to use from now on.'**
  String get cardNewPin;

  /// No description provided for @cardNewPinAgain.
  ///
  /// In en, this message translates to:
  /// **'Type the same PIN once more.'**
  String get cardNewPinAgain;

  /// No description provided for @cardWorking.
  ///
  /// In en, this message translates to:
  /// **'Checking…'**
  String get cardWorking;

  /// No description provided for @cardTyped.
  ///
  /// In en, this message translates to:
  /// **'{typed} of {length} digits typed'**
  String cardTyped(int typed, int length);

  /// No description provided for @cardDeleteDigit.
  ///
  /// In en, this message translates to:
  /// **'Delete one digit'**
  String get cardDeleteDigit;

  /// No description provided for @cardNoSignal.
  ///
  /// In en, this message translates to:
  /// **'You can sign in once there is signal. Please wait a moment.'**
  String get cardNoSignal;

  /// No description provided for @cardNoSignalEnded.
  ///
  /// In en, this message translates to:
  /// **'There was no signal. Where there is signal, please scan your card again.'**
  String get cardNoSignalEnded;

  /// No description provided for @cardNotACard.
  ///
  /// In en, this message translates to:
  /// **'This doesn\'t look like a staff card. Please check the card and scan it again.'**
  String get cardNotACard;

  /// No description provided for @cardWrongPin.
  ///
  /// In en, this message translates to:
  /// **'That PIN doesn\'t match. Please try again.'**
  String get cardWrongPin;

  /// No description provided for @cardWait.
  ///
  /// In en, this message translates to:
  /// **'{minutes, plural, =1{Please try again in about a minute.} other{Please try again in about {minutes} minutes.}} If you are in a hurry, call your office.'**
  String cardWait(int minutes);

  /// No description provided for @cardLocked.
  ///
  /// In en, this message translates to:
  /// **'This card can\'t be used right now. Ask your office for a start code.'**
  String get cardLocked;

  /// No description provided for @cardWrongStartCode.
  ///
  /// In en, this message translates to:
  /// **'That start code doesn\'t match. Please try again.'**
  String get cardWrongStartCode;

  /// No description provided for @cardStartCodeEnded.
  ///
  /// In en, this message translates to:
  /// **'This start code no longer works. Ask your office for a new one.'**
  String get cardStartCodeEnded;

  /// No description provided for @cardPinTooEasy.
  ///
  /// In en, this message translates to:
  /// **'Please choose another one. Numbers like 1111, 1234 or 4747 and years like 1985 can\'t be used.'**
  String get cardPinTooEasy;

  /// No description provided for @cardPinsDiffer.
  ///
  /// In en, this message translates to:
  /// **'The two PINs weren\'t the same. Please choose again.'**
  String get cardPinsDiffer;

  /// No description provided for @cardNotValid.
  ///
  /// In en, this message translates to:
  /// **'This card doesn\'t work. Please ask your office.'**
  String get cardNotValid;

  /// No description provided for @cardUseEmail.
  ///
  /// In en, this message translates to:
  /// **'Your card can\'t be used right now. You can sign in with email.'**
  String get cardUseEmail;

  /// No description provided for @cardBusy.
  ///
  /// In en, this message translates to:
  /// **'It\'s busy right now. Please try again in a moment.'**
  String get cardBusy;

  /// No description provided for @cardOnceMore.
  ///
  /// In en, this message translates to:
  /// **'That didn\'t get through. Please type it once more.'**
  String get cardOnceMore;

  /// No description provided for @cardPhoneNotRegistered.
  ///
  /// In en, this message translates to:
  /// **'Cards don\'t work on this device. Please sign in with email.'**
  String get cardPhoneNotRegistered;

  /// No description provided for @changePinMenu.
  ///
  /// In en, this message translates to:
  /// **'Change your PIN'**
  String get changePinMenu;

  /// No description provided for @pinChangeIntro.
  ///
  /// In en, this message translates to:
  /// **'First scan your staff card. Then type the PIN you use now, and choose a new one.'**
  String get pinChangeIntro;

  /// No description provided for @pinChangeScan.
  ///
  /// In en, this message translates to:
  /// **'Scan your card'**
  String get pinChangeScan;

  /// No description provided for @pinChangeOld.
  ///
  /// In en, this message translates to:
  /// **'Type the 4-digit PIN you use now.'**
  String get pinChangeOld;

  /// No description provided for @pinChangeDone.
  ///
  /// In en, this message translates to:
  /// **'Your PIN is changed. From now on, sign in with the new one. If you were signed in with your card on another device, you are signed out there.'**
  String get pinChangeDone;

  /// No description provided for @pinChangeNoSignal.
  ///
  /// In en, this message translates to:
  /// **'Your PIN can be changed once there is signal. Please wait a moment.'**
  String get pinChangeNoSignal;

  /// No description provided for @pinChangeUnknown.
  ///
  /// In en, this message translates to:
  /// **'We can\'t tell whether your PIN was changed. Next time, type the new PIN first. If it doesn\'t match, type the old one.'**
  String get pinChangeUnknown;

  /// No description provided for @pinChangeNoPinYet.
  ///
  /// In en, this message translates to:
  /// **'This card has no PIN yet. Sign in with the card and the start code from your office first; you choose a PIN then.'**
  String get pinChangeNoPinYet;

  /// No description provided for @pinChangePhoneNotRegistered.
  ///
  /// In en, this message translates to:
  /// **'Cards don\'t work on this device. Please ask your office.'**
  String get pinChangePhoneNotRegistered;

  /// No description provided for @signedOutIdle.
  ///
  /// In en, this message translates to:
  /// **'Signed out, because no drive had started.'**
  String get signedOutIdle;

  /// No description provided for @sharedPhoneRegistering.
  ///
  /// In en, this message translates to:
  /// **'Registering this device…'**
  String get sharedPhoneRegistering;

  /// No description provided for @sharedPhoneRegistered.
  ///
  /// In en, this message translates to:
  /// **'This device is registered as “{name}”.'**
  String sharedPhoneRegistered(String name);

  /// No description provided for @sharedPhoneCodeEnded.
  ///
  /// In en, this message translates to:
  /// **'This code no longer works. Please ask your office to show a new code, then scan it.'**
  String get sharedPhoneCodeEnded;

  /// No description provided for @sharedPhoneNewCodeNeeded.
  ///
  /// In en, this message translates to:
  /// **'To use staff cards on this device after that, you need a new QR code from your office.'**
  String get sharedPhoneNewCodeNeeded;

  /// No description provided for @personalPhoneConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Change to a personal device?'**
  String get personalPhoneConfirmTitle;

  /// No description provided for @personalPhoneConfirmButton.
  ///
  /// In en, this message translates to:
  /// **'Change'**
  String get personalPhoneConfirmButton;

  /// No description provided for @noticesTitle.
  ///
  /// In en, this message translates to:
  /// **'Notices from the office'**
  String get noticesTitle;

  /// No description provided for @noticesHint.
  ///
  /// In en, this message translates to:
  /// **'Read what the office wrote'**
  String get noticesHint;

  /// No description provided for @noticesNew.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{There is a new notice from the office.} other{There are {count} new notices from the office.}}'**
  String noticesNew(int count);

  /// No description provided for @noticesRead.
  ///
  /// In en, this message translates to:
  /// **'Read'**
  String get noticesRead;

  /// No description provided for @noticesEmpty.
  ///
  /// In en, this message translates to:
  /// **'No notices right now.'**
  String get noticesEmpty;

  /// No description provided for @noticesNotLoaded.
  ///
  /// In en, this message translates to:
  /// **'Notices can\'t be shown right now. They appear once there is signal.'**
  String get noticesNotLoaded;

  /// No description provided for @noticeNew.
  ///
  /// In en, this message translates to:
  /// **'New'**
  String get noticeNew;

  /// No description provided for @noticeForYou.
  ///
  /// In en, this message translates to:
  /// **'For you'**
  String get noticeForYou;

  /// No description provided for @pushChannelName.
  ///
  /// In en, this message translates to:
  /// **'Notices and shifts'**
  String get pushChannelName;

  /// No description provided for @myShiftsTitle.
  ///
  /// In en, this message translates to:
  /// **'My shifts'**
  String get myShiftsTitle;

  /// No description provided for @myShiftsHint.
  ///
  /// In en, this message translates to:
  /// **'Your planned shifts for the next two weeks'**
  String get myShiftsHint;

  /// No description provided for @myShiftsChanged.
  ///
  /// In en, this message translates to:
  /// **'Your planned shifts have changed.'**
  String get myShiftsChanged;

  /// No description provided for @myShiftsChangedShort.
  ///
  /// In en, this message translates to:
  /// **'Something has changed'**
  String get myShiftsChangedShort;

  /// No description provided for @myShiftsCount.
  ///
  /// In en, this message translates to:
  /// **'Changed shifts: {n}. They are marked below.'**
  String myShiftsCount(int n);

  /// No description provided for @myShiftsNotNow.
  ///
  /// In en, this message translates to:
  /// **'Your shifts can\'t be shown right now. Please open this page again later.'**
  String get myShiftsNotNow;

  /// No description provided for @myShiftsShow.
  ///
  /// In en, this message translates to:
  /// **'Show'**
  String get myShiftsShow;

  /// No description provided for @myShiftsEmpty.
  ///
  /// In en, this message translates to:
  /// **'No shifts are planned for you in the next two weeks.'**
  String get myShiftsEmpty;

  /// No description provided for @myShiftsNotLoaded.
  ///
  /// In en, this message translates to:
  /// **'Your shifts can\'t be shown right now. They appear once there is signal.'**
  String get myShiftsNotLoaded;

  /// No description provided for @myShiftsMayBeOld.
  ///
  /// In en, this message translates to:
  /// **'No connection right now. These are your shifts as last loaded.'**
  String get myShiftsMayBeOld;

  /// No description provided for @myShiftsNoBus.
  ///
  /// In en, this message translates to:
  /// **'Bus not chosen yet'**
  String get myShiftsNoBus;

  /// No description provided for @myShiftNew.
  ///
  /// In en, this message translates to:
  /// **'New'**
  String get myShiftNew;

  /// No description provided for @myShiftChanged.
  ///
  /// In en, this message translates to:
  /// **'Changed'**
  String get myShiftChanged;

  /// No description provided for @myShiftCancelled.
  ///
  /// In en, this message translates to:
  /// **'Cancelled'**
  String get myShiftCancelled;

  /// No description provided for @myShiftBefore.
  ///
  /// In en, this message translates to:
  /// **'Before: {what}'**
  String myShiftBefore(String what);

  /// No description provided for @listComma.
  ///
  /// In en, this message translates to:
  /// **', '**
  String get listComma;

  /// No description provided for @myShiftCancelledHint.
  ///
  /// In en, this message translates to:
  /// **'This shift is no longer planned for you.'**
  String get myShiftCancelledHint;

  /// No description provided for @pushKindsTitle.
  ///
  /// In en, this message translates to:
  /// **'Notifications on your device'**
  String get pushKindsTitle;

  /// No description provided for @pushKindReminder.
  ///
  /// In en, this message translates to:
  /// **'Before a shift'**
  String get pushKindReminder;

  /// No description provided for @pushKindPlan.
  ///
  /// In en, this message translates to:
  /// **'When my shifts change'**
  String get pushKindPlan;

  /// No description provided for @pushKindsHint.
  ///
  /// In en, this message translates to:
  /// **'Notices from the office always come. This choice is yours, on every device you sign in on; the office does not see it.'**
  String get pushKindsHint;

  /// No description provided for @noteTitle.
  ///
  /// In en, this message translates to:
  /// **'Note to the office'**
  String get noteTitle;

  /// No description provided for @noteRowHint.
  ///
  /// In en, this message translates to:
  /// **'Write down what happened on this drive'**
  String get noteRowHint;

  /// No description provided for @noteWhoReads.
  ///
  /// In en, this message translates to:
  /// **'Only the office and the crew of this drive can read it.'**
  String get noteWhoReads;

  /// No description provided for @noteLabel.
  ///
  /// In en, this message translates to:
  /// **'Note'**
  String get noteLabel;

  /// No description provided for @noteHint.
  ///
  /// In en, this message translates to:
  /// **'For example: a child was picked up at school today'**
  String get noteHint;

  /// No description provided for @noteSend.
  ///
  /// In en, this message translates to:
  /// **'Send to the office'**
  String get noteSend;

  /// No description provided for @noteSent.
  ///
  /// In en, this message translates to:
  /// **'The note is with the office.'**
  String get noteSent;

  /// No description provided for @noteWaits.
  ///
  /// In en, this message translates to:
  /// **'Saved on this device. It is sent once there is signal.'**
  String get noteWaits;

  /// No description provided for @noteWaitingTag.
  ///
  /// In en, this message translates to:
  /// **'Not sent yet'**
  String get noteWaitingTag;

  /// No description provided for @noteWaitingLater.
  ///
  /// In en, this message translates to:
  /// **'A note to the office is still on this device. It is sent once there is signal; there is nothing to do.'**
  String get noteWaitingLater;

  /// No description provided for @noteUndelivered.
  ///
  /// In en, this message translates to:
  /// **'A note did not reach the office. If it matters, please contact the office.'**
  String get noteUndelivered;

  /// No description provided for @notesOfShift.
  ///
  /// In en, this message translates to:
  /// **'Notes of this drive'**
  String get notesOfShift;

  /// No description provided for @notesNotLoaded.
  ///
  /// In en, this message translates to:
  /// **'Notes already sent can\'t be shown right now.'**
  String get notesNotLoaded;

  /// No description provided for @lateButton.
  ///
  /// In en, this message translates to:
  /// **'Tell riders about a delay'**
  String get lateButton;

  /// No description provided for @lateHint.
  ///
  /// In en, this message translates to:
  /// **'Riders who wait for this trip get a message'**
  String get lateHint;

  /// No description provided for @lateMinutes.
  ///
  /// In en, this message translates to:
  /// **'About how late?'**
  String get lateMinutes;

  /// No description provided for @lateMinutesChoice.
  ///
  /// In en, this message translates to:
  /// **'{minutes} min'**
  String lateMinutesChoice(int minutes);

  /// No description provided for @lateReason.
  ///
  /// In en, this message translates to:
  /// **'Reason'**
  String get lateReason;

  /// No description provided for @lateReasonTraffic.
  ///
  /// In en, this message translates to:
  /// **'Heavy traffic'**
  String get lateReasonTraffic;

  /// No description provided for @lateReasonWeather.
  ///
  /// In en, this message translates to:
  /// **'Weather'**
  String get lateReasonWeather;

  /// No description provided for @lateReasonManyRiders.
  ///
  /// In en, this message translates to:
  /// **'Many riders'**
  String get lateReasonManyRiders;

  /// No description provided for @lateReasonOther.
  ///
  /// In en, this message translates to:
  /// **'Don\'t say'**
  String get lateReasonOther;

  /// No description provided for @latePreview.
  ///
  /// In en, this message translates to:
  /// **'Riders read this'**
  String get latePreview;

  /// No description provided for @lateUndoHint.
  ///
  /// In en, this message translates to:
  /// **'You can stop it for 20 seconds after sending.'**
  String get lateUndoHint;

  /// No description provided for @lateSend.
  ///
  /// In en, this message translates to:
  /// **'Send'**
  String get lateSend;

  /// No description provided for @lateWaits.
  ///
  /// In en, this message translates to:
  /// **'Riders will be told in a moment: about {minutes} min late.'**
  String lateWaits(int minutes);

  /// No description provided for @lateOut.
  ///
  /// In en, this message translates to:
  /// **'Riders were told at {time}: about {minutes} min late.'**
  String lateOut(String time, int minutes);

  /// No description provided for @lateUndo.
  ///
  /// In en, this message translates to:
  /// **'Don\'t send'**
  String get lateUndo;

  /// No description provided for @lateWithdraw.
  ///
  /// In en, this message translates to:
  /// **'Take back'**
  String get lateWithdraw;

  /// No description provided for @lateNotSent.
  ///
  /// In en, this message translates to:
  /// **'It was not sent to riders.'**
  String get lateNotSent;

  /// No description provided for @lateWithdrawn.
  ///
  /// In en, this message translates to:
  /// **'Riders no longer see the message.'**
  String get lateWithdrawn;

  /// No description provided for @lateSwitchedOff.
  ///
  /// In en, this message translates to:
  /// **'Only the office writes to riders here. Please contact the office.'**
  String get lateSwitchedOff;

  /// No description provided for @messagesStoppedBody.
  ///
  /// In en, this message translates to:
  /// **'The app can\'t tell right now. Please read and write only while the bus is stopped.'**
  String get messagesStoppedBody;

  /// No description provided for @messagesStoppedYes.
  ///
  /// In en, this message translates to:
  /// **'It is stopped'**
  String get messagesStoppedYes;

  /// No description provided for @lateNoAnswer.
  ///
  /// In en, this message translates to:
  /// **'The message may not have gone out. You can send it again.'**
  String get lateNoAnswer;

  /// No description provided for @signInNoteWaits.
  ///
  /// In en, this message translates to:
  /// **'A note to the office is saved on this device. It goes to the office when the same person signs in within 7 days.'**
  String get signInNoteWaits;

  /// No description provided for @recordRow.
  ///
  /// In en, this message translates to:
  /// **'Record a route'**
  String get recordRow;

  /// No description provided for @recordRowHint.
  ///
  /// In en, this message translates to:
  /// **'Drive once so that the line shows on the map'**
  String get recordRowHint;

  /// No description provided for @recordRowAfterTrip.
  ///
  /// In en, this message translates to:
  /// **'You can start when this trip is over.'**
  String get recordRowAfterTrip;

  /// No description provided for @recordTitle.
  ///
  /// In en, this message translates to:
  /// **'Record a route'**
  String get recordTitle;

  /// No description provided for @recordListBody.
  ///
  /// In en, this message translates to:
  /// **'These routes have no line on the map yet. Which one do you drive?'**
  String get recordListBody;

  /// No description provided for @recordListEmpty.
  ///
  /// In en, this message translates to:
  /// **'Every route has its line on the map. There is nothing to record.'**
  String get recordListEmpty;

  /// No description provided for @recordInReview.
  ///
  /// In en, this message translates to:
  /// **'Already driven. The office checks the line.'**
  String get recordInReview;

  /// No description provided for @recordFromTo.
  ///
  /// In en, this message translates to:
  /// **'From {first} to {last}'**
  String recordFromTo(String first, String last);

  /// No description provided for @recordStartsOn.
  ///
  /// In en, this message translates to:
  /// **'For the new timetable from {date}. You can drive it before then.'**
  String recordStartsOn(String date);

  /// No description provided for @recordHow.
  ///
  /// In en, this message translates to:
  /// **'Drive your usual way once, from the first stop to the last.'**
  String get recordHow;

  /// No description provided for @recordHowPace.
  ///
  /// In en, this message translates to:
  /// **'Drive as you always do. You can stop and wait whenever you need to.'**
  String get recordHowPace;

  /// No description provided for @recordHowRiders.
  ///
  /// In en, this message translates to:
  /// **'Riders don\'t see this drive.'**
  String get recordHowRiders;

  /// No description provided for @recordHowSignal.
  ///
  /// In en, this message translates to:
  /// **'Without signal, this device keeps the way and sends it later.'**
  String get recordHowSignal;

  /// No description provided for @recordStart.
  ///
  /// In en, this message translates to:
  /// **'Start recording'**
  String get recordStart;

  /// No description provided for @recordStartHint.
  ///
  /// In en, this message translates to:
  /// **'Tap it before you leave the first stop.'**
  String get recordStartHint;

  /// No description provided for @recordHeading.
  ///
  /// In en, this message translates to:
  /// **'Route recording: {route}'**
  String recordHeading(String route);

  /// No description provided for @recordHeadingOnly.
  ///
  /// In en, this message translates to:
  /// **'Route recording'**
  String get recordHeadingOnly;

  /// No description provided for @recordPlanned.
  ///
  /// In en, this message translates to:
  /// **'The office has planned a route recording for this bus.'**
  String get recordPlanned;

  /// No description provided for @recordPlannedOpen.
  ///
  /// In en, this message translates to:
  /// **'See how it works'**
  String get recordPlannedOpen;

  /// No description provided for @recordNoLonger.
  ///
  /// In en, this message translates to:
  /// **'This route can\'t be recorded right now. Please ask the office.'**
  String get recordNoLonger;

  /// No description provided for @recordNeedsSignal.
  ///
  /// In en, this message translates to:
  /// **'Starting needs signal. Please try again where there is signal.'**
  String get recordNeedsSignal;

  /// No description provided for @recordEnd.
  ///
  /// In en, this message translates to:
  /// **'Finish the recording'**
  String get recordEnd;

  /// No description provided for @recordEndHint.
  ///
  /// In en, this message translates to:
  /// **'At the last stop, or whenever you want to stop'**
  String get recordEndHint;

  /// No description provided for @recordCancelHint.
  ///
  /// In en, this message translates to:
  /// **'The recording has not begun yet'**
  String get recordCancelHint;

  /// No description provided for @recordCancelRow.
  ///
  /// In en, this message translates to:
  /// **'Record it another time'**
  String get recordCancelRow;

  /// No description provided for @recordEndTitle.
  ///
  /// In en, this message translates to:
  /// **'Finish the recording here?'**
  String get recordEndTitle;

  /// No description provided for @recordEndBody.
  ///
  /// In en, this message translates to:
  /// **'The office gets the way you drove up to here. You can record this route again at any time.'**
  String get recordEndBody;

  /// No description provided for @recordCancelTitle.
  ///
  /// In en, this message translates to:
  /// **'Leave this recording for another time?'**
  String get recordCancelTitle;

  /// No description provided for @recordCancelBody.
  ///
  /// In en, this message translates to:
  /// **'Nothing has been recorded yet.'**
  String get recordCancelBody;

  /// No description provided for @recordCancelConfirm.
  ///
  /// In en, this message translates to:
  /// **'Another time'**
  String get recordCancelConfirm;

  /// No description provided for @recordCancelled.
  ///
  /// In en, this message translates to:
  /// **'The recording is taken off. You can start it again at any time.'**
  String get recordCancelled;

  /// No description provided for @recordThanks.
  ///
  /// In en, this message translates to:
  /// **'Thank you. The office checks the line now.'**
  String get recordThanks;

  /// No description provided for @recordSendingTitle.
  ///
  /// In en, this message translates to:
  /// **'The way is still being sent'**
  String get recordSendingTitle;

  /// No description provided for @recordSendingBody.
  ///
  /// In en, this message translates to:
  /// **'If you finish now, a part may be missing. You can also leave it: the recording finishes by itself when the bus leaves the last stop.'**
  String get recordSendingBody;

  /// No description provided for @recordSendingWait.
  ///
  /// In en, this message translates to:
  /// **'Wait'**
  String get recordSendingWait;

  /// No description provided for @recordSendingAnyway.
  ///
  /// In en, this message translates to:
  /// **'Finish now'**
  String get recordSendingAnyway;

  /// No description provided for @recordBeginsByItself.
  ///
  /// In en, this message translates to:
  /// **'The recording begins by itself. If another trip is planned now, it begins after that trip.'**
  String get recordBeginsByItself;

  /// No description provided for @testDrivesTitle.
  ///
  /// In en, this message translates to:
  /// **'Test drives'**
  String get testDrivesTitle;

  /// No description provided for @testDrivesBody.
  ///
  /// In en, this message translates to:
  /// **'Drive any way once and mark the stops. Then drive it again as a test, or let it play by itself. It stays on this phone: riders and the office don\'t see it.'**
  String get testDrivesBody;

  /// No description provided for @testDriveRecord.
  ///
  /// In en, this message translates to:
  /// **'Record a drive'**
  String get testDriveRecord;

  /// No description provided for @testDriveBackToRecording.
  ///
  /// In en, this message translates to:
  /// **'Back to the recording'**
  String get testDriveBackToRecording;

  /// No description provided for @testDrivesRecorded.
  ///
  /// In en, this message translates to:
  /// **'Recorded drives'**
  String get testDrivesRecorded;

  /// No description provided for @testDriveOf.
  ///
  /// In en, this message translates to:
  /// **'Drive on {date}'**
  String testDriveOf(String date);

  /// No description provided for @testDriveKm.
  ///
  /// In en, this message translates to:
  /// **'{km} km'**
  String testDriveKm(String km);

  /// No description provided for @testDriveStops.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 stop} other{{count} stops}}'**
  String testDriveStops(int count);

  /// No description provided for @testDriveMinutes.
  ///
  /// In en, this message translates to:
  /// **'{count} min'**
  String testDriveMinutes(int count);

  /// No description provided for @testDriveNeedsPosition.
  ///
  /// In en, this message translates to:
  /// **'This needs the phone\'s location. Please allow it and switch it on.'**
  String get testDriveNeedsPosition;

  /// No description provided for @testDriveRecording.
  ///
  /// In en, this message translates to:
  /// **'Recording a drive'**
  String get testDriveRecording;

  /// No description provided for @testDriveNoticeText.
  ///
  /// In en, this message translates to:
  /// **'Your location stays on this phone.'**
  String get testDriveNoticeText;

  /// No description provided for @testDriveFirstLast.
  ///
  /// In en, this message translates to:
  /// **'The first and the last stop are added by themselves.'**
  String get testDriveFirstLast;

  /// No description provided for @testDriveLocating.
  ///
  /// In en, this message translates to:
  /// **'Looking for your location. It is quicker outdoors.'**
  String get testDriveLocating;

  /// No description provided for @testDriveStopHere.
  ///
  /// In en, this message translates to:
  /// **'Stop here'**
  String get testDriveStopHere;

  /// No description provided for @testDriveWhenStanding.
  ///
  /// In en, this message translates to:
  /// **'When the bus has stopped'**
  String get testDriveWhenStanding;

  /// No description provided for @testDriveStopMarked.
  ///
  /// In en, this message translates to:
  /// **'Stop added.'**
  String get testDriveStopMarked;

  /// No description provided for @testDriveStopAlready.
  ///
  /// In en, this message translates to:
  /// **'There is a stop here already.'**
  String get testDriveStopAlready;

  /// No description provided for @testDriveFinish.
  ///
  /// In en, this message translates to:
  /// **'Finish the recording'**
  String get testDriveFinish;

  /// No description provided for @testDriveShortTitle.
  ///
  /// In en, this message translates to:
  /// **'This drive is still very short'**
  String get testDriveShortTitle;

  /// No description provided for @testDriveShortBody.
  ///
  /// In en, this message translates to:
  /// **'A drive needs at least 200 m. If you finish now, it is not kept.'**
  String get testDriveShortBody;

  /// No description provided for @testDriveGoOn.
  ///
  /// In en, this message translates to:
  /// **'Go on'**
  String get testDriveGoOn;

  /// No description provided for @testDriveShortEnd.
  ///
  /// In en, this message translates to:
  /// **'Finish without keeping it'**
  String get testDriveShortEnd;

  /// No description provided for @testDriveNotSaved.
  ///
  /// In en, this message translates to:
  /// **'The phone could not save this. Please try again.'**
  String get testDriveNotSaved;

  /// No description provided for @testDriveAgain.
  ///
  /// In en, this message translates to:
  /// **'Drive it as a test'**
  String get testDriveAgain;

  /// No description provided for @testDriveAgainHint.
  ///
  /// In en, this message translates to:
  /// **'It begins when you leave the first stop.'**
  String get testDriveAgainHint;

  /// No description provided for @testDrivePlay.
  ///
  /// In en, this message translates to:
  /// **'Let it play'**
  String get testDrivePlay;

  /// No description provided for @testDrivePlayHint.
  ///
  /// In en, this message translates to:
  /// **'Without driving, to look at it or show it.'**
  String get testDrivePlayHint;

  /// No description provided for @testDriveStopNames.
  ///
  /// In en, this message translates to:
  /// **'Stops'**
  String get testDriveStopNames;

  /// No description provided for @testDriveRename.
  ///
  /// In en, this message translates to:
  /// **'Name of this drive'**
  String get testDriveRename;

  /// No description provided for @testDriveDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete this drive'**
  String get testDriveDelete;

  /// No description provided for @testDriveDeleteTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete this drive?'**
  String get testDriveDeleteTitle;

  /// No description provided for @testDriveDeleteBody.
  ///
  /// In en, this message translates to:
  /// **'It is only on this phone and can\'t be brought back.'**
  String get testDriveDeleteBody;

  /// No description provided for @testDriveOn.
  ///
  /// In en, this message translates to:
  /// **'Test drive'**
  String get testDriveOn;

  /// No description provided for @testDriveOver.
  ///
  /// In en, this message translates to:
  /// **'Test drive: last stop reached'**
  String get testDriveOver;

  /// No description provided for @testDriveEnd.
  ///
  /// In en, this message translates to:
  /// **'End test'**
  String get testDriveEnd;

  /// No description provided for @carLoading.
  ///
  /// In en, this message translates to:
  /// **'Getting ready'**
  String get carLoading;

  /// No description provided for @carNoShift.
  ///
  /// In en, this message translates to:
  /// **'No shift yet'**
  String get carNoShift;

  /// No description provided for @carNoShiftHint.
  ///
  /// In en, this message translates to:
  /// **'Once stopped, start it on the phone.'**
  String get carNoShiftHint;

  /// No description provided for @carSendsOnly.
  ///
  /// In en, this message translates to:
  /// **'No trips here'**
  String get carSendsOnly;

  /// No description provided for @carSendsOnlyHint.
  ///
  /// In en, this message translates to:
  /// **'This phone only sends the bus\'s location.'**
  String get carSendsOnlyHint;

  /// No description provided for @carNoTrip.
  ///
  /// In en, this message translates to:
  /// **'No trip right now'**
  String get carNoTrip;

  /// No description provided for @carNoTripHint.
  ///
  /// In en, this message translates to:
  /// **'Your trip appears here when it is due.'**
  String get carNoTripHint;

  /// No description provided for @carOffRoute.
  ///
  /// In en, this message translates to:
  /// **'Off the usual route'**
  String get carOffRoute;

  /// No description provided for @carTurnLeft.
  ///
  /// In en, this message translates to:
  /// **'Turn left'**
  String get carTurnLeft;

  /// No description provided for @carTurnRight.
  ///
  /// In en, this message translates to:
  /// **'Turn right'**
  String get carTurnRight;

  /// No description provided for @carTurnSharpLeft.
  ///
  /// In en, this message translates to:
  /// **'Sharp left'**
  String get carTurnSharpLeft;

  /// No description provided for @carTurnSharpRight.
  ///
  /// In en, this message translates to:
  /// **'Sharp right'**
  String get carTurnSharpRight;

  /// No description provided for @carTurnAround.
  ///
  /// In en, this message translates to:
  /// **'Turn around'**
  String get carTurnAround;

  /// No description provided for @carPaused.
  ///
  /// In en, this message translates to:
  /// **'Guidance is paused'**
  String get carPaused;

  /// No description provided for @carGoOn.
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get carGoOn;

  /// No description provided for @carAboutMap.
  ///
  /// In en, this message translates to:
  /// **'About the map'**
  String get carAboutMap;

  /// No description provided for @carChannel.
  ///
  /// In en, this message translates to:
  /// **'Trip on the car\'s screen'**
  String get carChannel;

  /// No description provided for @carWayBack.
  ///
  /// In en, this message translates to:
  /// **'Way back'**
  String get carWayBack;

  /// No description provided for @carBack.
  ///
  /// In en, this message translates to:
  /// **'Back on the route'**
  String get carBack;

  /// No description provided for @carBackHint.
  ///
  /// In en, this message translates to:
  /// **'Tap to go on with Buspilot'**
  String get carBackHint;

  /// No description provided for @carDemo.
  ///
  /// In en, this message translates to:
  /// **'Demo drive'**
  String get carDemo;

  /// No description provided for @carDemoEnd.
  ///
  /// In en, this message translates to:
  /// **'End demo'**
  String get carDemoEnd;

  /// No description provided for @carDemoNotNow.
  ///
  /// In en, this message translates to:
  /// **'The demo drive works only while no shift or test drive is on.'**
  String get carDemoNotNow;

  /// No description provided for @carDemoNotYet.
  ///
  /// In en, this message translates to:
  /// **'Buspilot is getting ready. The demo drive starts right after.'**
  String get carDemoNotYet;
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
      <String>['en', 'ja'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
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
