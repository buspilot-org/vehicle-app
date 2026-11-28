import '../l10n/l10n.dart';
import 'battery_snapshot.dart';
import 'device_health_config.dart';

enum DeviceWarningType {
  /// Battery temperature at or above [DeviceHealthConfig.hotThresholdC].
  batteryHot,

  /// At 100 % on power for longer than [DeviceHealthConfig.fullChargeWarnAfter].
  fullChargeTooLong,

  /// Android reports a battery health other than "good".
  batteryHealthNotGood,
}

class DeviceWarning {
  const DeviceWarning(this.type, this.message);

  final DeviceWarningType type;

  /// Text for the status screen, in the language passed to
  /// [evaluateDeviceWarnings].
  final String message;

  /// Stable code to send to the server later.
  String get code => type.name;

  @override
  String toString() => 'DeviceWarning($code: $message)';
}

/// Remembers since when the battery has been at 100 % on external power.
class FullChargeTracker {
  FullChargeTracker({this.config = const DeviceHealthConfig()});

  final DeviceHealthConfig config;
  DateTime? _fullSince;
  DateTime? _lastSample;

  /// Start of the current "100 % on power" period, or null if not full.
  DateTime? get fullSince => _fullSince;

  void update(BatterySnapshot snapshot) {
    final now = snapshot.timestamp;
    final last = _lastSample;
    _lastSample = now;
    if (!snapshot.isFullOnPower) {
      _fullSince = null;
      return;
    }
    final gapTooLong =
        last == null || now.difference(last) > config.maxSampleGap;
    if (_fullSince == null || gapTooLong) {
      _fullSince = now;
    }
  }
}

/// Applies the warning rules to one battery reading.
///
/// [fullSince] comes from a [FullChargeTracker] fed with the same readings.
/// The messages use [l10n], by default the phone's language (the monitor
/// that calls this has no BuildContext; see appL10n).
List<DeviceWarning> evaluateDeviceWarnings(
  BatterySnapshot snapshot, {
  DeviceHealthConfig config = const DeviceHealthConfig(),
  DateTime? fullSince,
  AppLocalizations? l10n,
}) {
  final warnings = <DeviceWarning>[];
  final l = l10n ?? appL10n();

  final temp = snapshot.temperatureC;
  if (temp != null && temp >= config.hotThresholdC) {
    warnings.add(
      DeviceWarning(
        DeviceWarningType.batteryHot,
        l.warnBatteryHot(
          temp.toStringAsFixed(1),
          config.hotThresholdC.toStringAsFixed(0),
        ),
      ),
    );
  }

  if (snapshot.isFullOnPower && fullSince != null) {
    final duration = snapshot.timestamp.difference(fullSince);
    if (duration >= config.fullChargeWarnAfter) {
      warnings.add(
        DeviceWarning(
          DeviceWarningType.fullChargeTooLong,
          l.warnFullCharge(_formatDuration(duration, l)),
        ),
      );
    }
  }

  final health = snapshot.health;
  if (health != BatteryHealth.good && health != BatteryHealth.unknown) {
    warnings.add(
      DeviceWarning(
        DeviceWarningType.batteryHealthNotGood,
        l.warnBatteryHealth(batteryHealthText(l, health)),
      ),
    );
  }

  return warnings;
}

String _formatDuration(Duration d, AppLocalizations l) {
  final hours = d.inHours;
  final minutes = d.inMinutes.remainder(60);
  return hours > 0
      ? l.durationHoursMinutes(hours, minutes)
      : l.durationMinutes(minutes);
}

/// Android's battery health in [l]'s language.
String batteryHealthText(AppLocalizations l, BatteryHealth health) =>
    switch (health) {
      BatteryHealth.good => l.healthGood,
      BatteryHealth.overheat => l.healthOverheat,
      BatteryHealth.dead => l.healthDead,
      BatteryHealth.overVoltage => l.healthOverVoltage,
      BatteryHealth.failure => l.healthFailure,
      BatteryHealth.cold => l.healthCold,
      BatteryHealth.unknown => l.unknownValue,
    };
