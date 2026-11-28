// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for German (`de`).
class AppLocalizationsDe extends AppLocalizations {
  AppLocalizationsDe([String locale = 'de']) : super(locale);

  @override
  String get appTitle => 'Buspilot';

  @override
  String get notificationText => 'Standortübertragung ist an';

  @override
  String get notificationChannelName => 'Standortübertragung';

  @override
  String get openButton => 'Öffnen';

  @override
  String get saveButton => 'Speichern';

  @override
  String get cancelButton => 'Abbrechen';

  @override
  String get refreshButton => 'Aktualisieren';

  @override
  String get clearButton => 'Leeren';

  @override
  String get doneButton => 'Fertig';

  @override
  String get yes => 'ja';

  @override
  String get no => 'nein';

  @override
  String get bleDebugTitle => 'BLE-Tags (Debug)';

  @override
  String get deviceStatusTitle => 'Gerätestatus';

  @override
  String get settingsTitle => 'Einstellungen';

  @override
  String get licencesTooltip => 'Lizenzen';

  @override
  String get permissionsMissingTitle => 'Berechtigungen fehlen';

  @override
  String get permissionsMissingBody =>
      'Ohne sie kann die Übertragung nicht laufen.';

  @override
  String get fixButton => 'Beheben';

  @override
  String get settingsIncompleteTitle => 'Einstellungen unvollständig';

  @override
  String get settingsIncompleteBody => 'Prüfen Sie die Server-URL und die IDs.';

  @override
  String get trackingOn => 'Übertragung ist an';

  @override
  String get trackingOff => 'Übertragung ist aus';

  @override
  String get trackingOnBody =>
      'Positionen gehen an Traccar. GPS pausiert, während der Bus parkt.';

  @override
  String get trackingOffBody => 'Es werden keine Positionen gesendet.';

  @override
  String get startTracking => 'Übertragung starten';

  @override
  String get stopTracking => 'Übertragung beenden';

  @override
  String get companionTitle => 'Tags und Gerätezustand';

  @override
  String get companionRunning => 'Läuft im Hintergrund';

  @override
  String get companionNotRunning => 'Läuft nicht';

  @override
  String get eventsTitle => 'Ereignisse an die Buspilot-Engine';

  @override
  String eventsCounts(int waiting, int sent) {
    return '$waiting wartend · $sent gesendet';
  }

  @override
  String eventsLastSent(String time) {
    return 'zuletzt $time';
  }

  @override
  String eventsDropped(int count) {
    return '$count verworfen (Warteschlange voll)';
  }

  @override
  String get eventsNoEngine =>
      'Keine Engine-URL eingestellt: Ereignisse bleiben auf dem Telefon.';

  @override
  String eventsRetry(String time) {
    return 'neuer Versuch um $time';
  }

  @override
  String get tagsTitle => 'Tags';

  @override
  String get tagsNotConfigured => 'Keine Tag-IDs eingestellt: keine Suche';

  @override
  String tagsOnBoard(int count) {
    return '$count an Bord';
  }

  @override
  String get batteryTitle => 'Akku';

  @override
  String get needsAttention => 'Bitte prüfen';

  @override
  String get deviceIdLabel => 'Geräte-ID';

  @override
  String get lastUploadTitle => 'Letzte Positionsübertragung';

  @override
  String get lastUploadNone => 'Keine im Protokoll';

  @override
  String get sdkLogTitle => 'Traccar-SDK-Protokoll';

  @override
  String sdkLogEntries(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Einträge',
      one: '1 Eintrag',
    );
    return '$_temp0';
  }

  @override
  String get tagScanStopped => 'gestoppt';

  @override
  String get tagScanScanning => 'sucht';

  @override
  String get tagScanWaitingForBluetooth => 'wartet auf Bluetooth';

  @override
  String get tagScanLocationOff => 'Standort ist aus';

  @override
  String get tagScanNoPermission => 'Berechtigung „Geräte in der Nähe“ fehlt';

  @override
  String get tagScanNotConfigured => 'keine Tag-IDs eingestellt';

  @override
  String get tagScanBusy => 'eine andere Suche läuft';

  @override
  String get tagScanError => 'Suche unterbrochen, neuer Versuch folgt';

  @override
  String get warningShortBatteryHot => 'Akku heiß';

  @override
  String get warningShortFullCharge => 'zu lange bei 100 %';

  @override
  String get warningShortBatteryHealth => 'Akkuzustand';

  @override
  String get serverUrlLabel => 'Server-URL';

  @override
  String get serverUrlHelper => 'OsmAnd-Endpunkt von Traccar';

  @override
  String get deviceIdHelper =>
      'Registrieren Sie diese ID in Traccar für diesen Bus';

  @override
  String get newRandomId => 'Neue zufällige ID';

  @override
  String get sectionPositions => 'Positionen';

  @override
  String get accuracyLabel => 'Genauigkeit';

  @override
  String get accuracyHelper =>
      'Hoch: GPS mit dem Intervall unten (empfohlen). Höchste: jede GPS-Position, etwa eine pro Sekunde.';

  @override
  String get accuracyHighest => 'Höchste';

  @override
  String get accuracyHigh => 'Hoch (GPS)';

  @override
  String get accuracyMedium => 'Mittel (etwa 100 m)';

  @override
  String get accuracyLow => 'Niedrig (etwa 1 km)';

  @override
  String get intervalLabel => 'Intervall (Sekunden)';

  @override
  String get intervalHelper =>
      'Zeit zwischen zwei Positionen während der Fahrt';

  @override
  String get distanceLabel => 'Strecke (Meter)';

  @override
  String get distanceHelper =>
      '0 = Intervall verwenden (empfohlen). Mehr als 0: stattdessen nach dieser Strecke senden; das Intervall wird dann ignoriert.';

  @override
  String get pauseGpsTitle => 'GPS beim Parken pausieren';

  @override
  String get pauseGpsSubtitle =>
      'Spart Akku: GPS stoppt, wenn das Telefon eine Weile still liegt, und startet wieder, wenn der Bus fährt.';

  @override
  String get parkedAfterLabel => 'Geparkt nach (Sekunden)';

  @override
  String get parkedAfterHelper =>
      'Länger als ein Halt an einer Haltestelle oder Ampel';

  @override
  String get heartbeatLabel => 'Position beim Parken alle (Sekunden)';

  @override
  String get heartbeatHelper =>
      '0 = keine. Jede Position schaltet GPS kurz ein.';

  @override
  String get sectionEngine => 'Buspilot-Engine';

  @override
  String get engineUrlLabel => 'Engine-URL';

  @override
  String get engineUrlHelper =>
      'Empfängt Tag- und Geräteereignisse. Leer: Ereignisse bleiben auf dem Telefon und werden gesendet, sobald eine URL eingestellt ist.';

  @override
  String get vehicleTokenLabel => 'Fahrzeug-Token';

  @override
  String get vehicleTokenHelper => 'Vom Betreiber für diesen Bus ausgegeben';

  @override
  String get hideButton => 'Verbergen';

  @override
  String get showButton => 'Anzeigen';

  @override
  String get iBeaconLabel => 'iBeacon-UUIDs';

  @override
  String get iBeaconHelper => 'Eine pro Zeile. Nur diese Tags werden gemeldet.';

  @override
  String get eddystoneLabel => 'Eddystone-Namespaces';

  @override
  String get eddystoneHelper =>
      'Einer pro Zeile, 20 Hex-Ziffern. Ohne UUIDs und Namespaces sucht das Telefon nicht nach Tags.';

  @override
  String get settingsPrivacyNote =>
      'Nur auf diesem Telefon gespeichert. Die App sendet Position, Geschwindigkeit, Fahrtrichtung und Akkustand des Busses an Traccar sowie Tag-IDs und Akkuzustand an die Buspilot-Engine. Keine Namen oder anderen personenbezogenen Daten.';

  @override
  String get errServerUrlEmpty => 'Geben Sie die URL des Traccar-Servers ein.';

  @override
  String errUrlNotFull(String example) {
    return 'Geben Sie eine vollständige URL ein, zum Beispiel $example';
  }

  @override
  String get errUrlHttp =>
      'Verwenden Sie https://. Einfaches http:// ist nur in Debug-Builds erlaubt.';

  @override
  String get errUrlScheme => 'Die URL muss mit https:// beginnen';

  @override
  String get errUrlUserInfo =>
      'Entfernen Sie Benutzername und Passwort aus der URL.';

  @override
  String get errUrlFragment => 'Entfernen Sie den Teil mit # aus der URL.';

  @override
  String get errUrlQuery => 'Entfernen Sie den Teil mit ? aus der URL.';

  @override
  String get errDeviceIdEmpty => 'Geben Sie eine Geräte-ID ein.';

  @override
  String errMaxChars(int max) {
    return 'Höchstens $max Zeichen.';
  }

  @override
  String get errDeviceIdChars =>
      'Nur Buchstaben, Ziffern, Punkt, Bindestrich und Unterstrich.';

  @override
  String errSecondsRange(int min, int max) {
    return 'Geben Sie $min bis $max Sekunden ein.';
  }

  @override
  String errMetresRange(int max) {
    return 'Geben Sie 0 bis $max Meter ein.';
  }

  @override
  String get errHeartbeatEmpty =>
      'Geben Sie eine Anzahl Sekunden ein (0 = aus).';

  @override
  String errHeartbeatRange(int min, int max) {
    return 'Geben Sie 0 (aus) oder $min bis $max Sekunden ein.';
  }

  @override
  String get errTokenChars =>
      'Nur Buchstaben, Ziffern und Sonderzeichen, ohne Leerzeichen.';

  @override
  String errNotIBeacon(String id) {
    return 'Keine iBeacon-UUID: $id';
  }

  @override
  String errNotEddystone(String id) {
    return 'Kein Eddystone-Namespace (20 Hex-Ziffern): $id';
  }

  @override
  String get permissionsTitle => 'Berechtigungen';

  @override
  String get permissionsIntro =>
      'Dieses Telefon sendet die Position des Busses an den Buspilot-Server, auch bei ausgeschaltetem Bildschirm. Bitte erlauben Sie Folgendes. Die App erhebt keine personenbezogenen Daten.';

  @override
  String get allowButton => 'Erlauben';

  @override
  String get openSettingsButton => 'Einstellungen öffnen';

  @override
  String get stepNotificationsTitle => 'Benachrichtigungen';

  @override
  String get stepNotificationsText =>
      'Eine dauerhafte Benachrichtigung zeigt, dass die Übertragung läuft.';

  @override
  String get stepLocationTitle => 'Standort';

  @override
  String get stepLocationText =>
      'Nötig, um zu wissen, wo der Bus ist. Wählen Sie „Genau“.';

  @override
  String get stepLocationDeniedText =>
      'Der Standort wurde abgelehnt. Öffnen Sie die App-Einstellungen und erlauben Sie den genauen Standort.';

  @override
  String get stepLocationAlwaysTitle => 'Standort immer zulassen';

  @override
  String get stepLocationAlwaysText =>
      'Wählen Sie „Immer zulassen“, damit die Übertragung bei ausgeschaltetem Bildschirm weiterläuft und nach einem Neustart des Telefons wieder startet.';

  @override
  String get stepLocationAlwaysSettingsHint =>
      'Öffnen Sie in den App-Einstellungen Berechtigungen › Standort.';

  @override
  String get stepActivityTitle => 'Körperliche Aktivität';

  @override
  String get stepActivityText =>
      'Damit bemerkt das Telefon, wenn der Bus parkt, und schaltet GPS aus, um Akku zu sparen.';

  @override
  String get stepLocationOnTitle => 'Standort eingeschaltet';

  @override
  String get stepLocationOnText =>
      'Der Standort muss in den Telefoneinstellungen eingeschaltet sein.';

  @override
  String get stepBatteryTitle => 'Keine Akkuoptimierung';

  @override
  String get stepBatteryText =>
      'Verhindert, dass Android die Übertragung zum Stromsparen pausiert.';

  @override
  String get stepNearbyTitle => 'Geräte in der Nähe (empfohlen)';

  @override
  String get stepNearbyText =>
      'Nötig, um die Bluetooth-Tags an Bord zu erkennen. Nicht nötig, wenn dieser Bus keine Tags verwendet.';

  @override
  String get stepsNeeded => 'Schritte 1–6 nötig';

  @override
  String get leaveKioskTitle => 'Kioskmodus verlassen?';

  @override
  String get leaveKioskBody =>
      'Andere Apps und die Systemeinstellungen werden auf diesem Telefon nutzbar. Der Kioskmodus bleibt auch nach einem Neustart aus, bis Sie ihn wieder starten.';

  @override
  String get leaveKioskButton => 'Kioskmodus verlassen';

  @override
  String kioskProblem(String detail) {
    return 'Kioskmodus: $detail';
  }

  @override
  String get kioskAndroidOnly =>
      'Der Kioskmodus ist nur unter Android verfügbar.';

  @override
  String get settingsNotOpened =>
      'Die Einstellungen ließen sich nicht öffnen. Verlassen Sie zuerst den Kioskmodus.';

  @override
  String get noWarnings => 'Keine Warnungen';

  @override
  String get noReadingYet => 'Noch kein Messwert';

  @override
  String get batteryLevel => 'Ladestand';

  @override
  String get batteryStatus => 'Status';

  @override
  String get batteryPowerSource => 'Stromquelle';

  @override
  String get batteryTemperature => 'Temperatur';

  @override
  String get batteryHealth => 'Zustand';

  @override
  String get batteryVoltage => 'Spannung';

  @override
  String get batteryChargeCycles => 'Ladezyklen';

  @override
  String get chargeStatusCharging => 'lädt';

  @override
  String get chargeStatusDischarging => 'entlädt';

  @override
  String get chargeStatusFull => 'voll';

  @override
  String get chargeStatusNotCharging => 'lädt nicht';

  @override
  String get unknownValue => 'unbekannt';

  @override
  String get powerSourceNone => 'keine';

  @override
  String get powerSourceAc => 'Netzteil';

  @override
  String get powerSourceUsb => 'USB';

  @override
  String get powerSourceWireless => 'kabellos';

  @override
  String get powerSourceDock => 'Dock';

  @override
  String get healthGood => 'gut';

  @override
  String get healthOverheat => 'überhitzt';

  @override
  String get healthDead => 'defekt';

  @override
  String get healthOverVoltage => 'Überspannung';

  @override
  String get healthFailure => 'Fehlfunktion';

  @override
  String get healthCold => 'kalt';

  @override
  String get dedicatedPhoneTitle => 'Dediziertes Telefon';

  @override
  String get deviceOwnerLabel => 'Geräteinhaber (Device Owner)';

  @override
  String get kioskLabel => 'Kiosk';

  @override
  String get kioskLocked => 'gesperrt (Device Owner)';

  @override
  String get kioskPinned => 'App fixiert';

  @override
  String get kioskOff => 'aus';

  @override
  String get batteryOptimisationLabel => 'Akkuoptimierung';

  @override
  String get batteryOptimisationDisabled => 'für diese App deaktiviert';

  @override
  String get batteryOptimisationActive => 'aktiv';

  @override
  String get startKioskButton => 'Kioskmodus starten';

  @override
  String get longPressToLeaveKiosk =>
      'Lange drücken, um den Kioskmodus zu verlassen.';

  @override
  String get leaveKioskLongPressButton =>
      'Kioskmodus verlassen (lange drücken)';

  @override
  String get batteryOptimisationSettingsButton =>
      'Einstellungen zur Akkuoptimierung';

  @override
  String warnBatteryHot(String temperature, String limit) {
    return 'Der Akku hat $temperature °C (Grenze $limit °C). Halten Sie das Telefon aus der direkten Sonne und fern von Heizungsgebläsen.';
  }

  @override
  String warnFullCharge(String duration) {
    return 'Der Akku ist seit $duration am Strom bei 100 %. Schalten Sie die Ladebegrenzung ein oder versorgen Sie das Telefon nur bei laufendem Motor mit Strom.';
  }

  @override
  String warnBatteryHealth(String health) {
    return 'Android meldet den Akkuzustand „$health“. Prüfen Sie das Telefon und planen Sie einen Austausch.';
  }

  @override
  String durationHoursMinutes(int hours, int minutes) {
    return '$hours Std. $minutes Min.';
  }

  @override
  String durationMinutes(int minutes) {
    return '$minutes Min.';
  }

  @override
  String get errDeviceInfoAndroidOnly =>
      'Geräteinformationen gibt es nur unter Android.';

  @override
  String errDeviceStateRead(String detail) {
    return 'Der Gerätezustand ließ sich nicht lesen: $detail';
  }

  @override
  String get bleScanButton => 'Suchen';

  @override
  String get bleStopButton => 'Stopp';

  @override
  String bleState(String state) {
    return 'Status: $state';
  }

  @override
  String blePresent(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Tags erkannt',
      one: '1 Tag erkannt',
    );
    return '$_temp0';
  }

  @override
  String bleTagSeen(String address, int seconds, int sightings) {
    return '$address · vor $seconds s gesehen · $sightings-mal erkannt';
  }

  @override
  String get bleEvents => 'Ereignisse';

  @override
  String errSetupFailed(String detail) {
    return 'Die Übertragung ließ sich nicht einrichten: $detail';
  }

  @override
  String get errCompleteSettings =>
      'Vervollständigen Sie zuerst die Einstellungen.';

  @override
  String errStartFailed(String detail) {
    return 'Die Übertragung ließ sich nicht starten: $detail';
  }

  @override
  String errCompanionFailed(String detail) {
    return 'Positionen werden gesendet, Tags und Gerätezustand aber nicht: $detail';
  }

  @override
  String errStopFailed(String detail) {
    return 'Die Übertragung ließ sich nicht beenden: $detail';
  }

  @override
  String errApplyFailed(String detail) {
    return 'Die Einstellungen ließen sich nicht übernehmen: $detail';
  }

  @override
  String get errServiceSettingsIncomplete =>
      'Die Einstellungen sind unvollständig. Öffnen Sie die App, um sie zu ergänzen.';

  @override
  String errQueueOpen(String detail) {
    return 'Die Ereigniswarteschlange ließ sich nicht öffnen: $detail';
  }

  @override
  String errEventStore(String detail) {
    return 'Ein Ereignis ließ sich nicht speichern: $detail';
  }

  @override
  String get errEngineTimeout =>
      'Keine Antwort von der Engine (Zeitüberschreitung)';

  @override
  String errNoConnection(String detail) {
    return 'Keine Verbindung: $detail';
  }

  @override
  String get errTlsHandshake => 'TLS-Handshake fehlgeschlagen';

  @override
  String errConnectionFailed(String detail) {
    return 'Verbindung fehlgeschlagen: $detail';
  }

  @override
  String get errEngineUnauthorized =>
      'Die Engine hat das Fahrzeug-Token abgelehnt (HTTP 401)';

  @override
  String errEngineRejected(int status) {
    return 'Die Engine hat die Ereignisse nicht angenommen (HTTP $status)';
  }

  @override
  String errEventsNotSent(String detail) {
    return 'Ereignisse ließen sich nicht senden: $detail';
  }

  @override
  String errQueueUpdate(String detail) {
    return 'Die Ereigniswarteschlange ließ sich nicht aktualisieren: $detail';
  }
}
