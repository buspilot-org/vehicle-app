import 'dart:async';
import 'dart:io' show Platform;

import 'package:maplibre_ivi_vehicle/maplibre_ivi_vehicle.dart';

/// One position of the bus, as the car measures it.
class CarFix {
  const CarFix({required this.lat, required this.lon, required this.headingDeg, required this.speedKmh});

  final double lat;
  final double lon;

  /// Degrees clockwise from north.
  final double headingDeg;
  final double speedKmh;
}

/// Where the car's position comes from on a car screen (vehicle-app#151).
abstract class CarPositions {
  /// The car's positions as they change. A car that stands still may send
  /// nothing new for a long time: [isWritten] tells that apart from a car
  /// that sends nothing at all.
  Stream<CarFix> get fixes;

  /// Whether the car writes its position right now: true while it does
  /// (also standing still), false when nothing writes it, null when the
  /// car's data service cannot be reached.
  Future<bool?> isWritten();

  Future<void> close();
}

/// The KUKSA Databroker's address on a car screen: `KUKSA_ADDRESS`, else
/// the broker on the same device.
String kuksaAddress() => Platform.environment['KUKSA_ADDRESS'] ?? '127.0.0.1:55555';

/// The car's position from the KUKSA Databroker (VSS
/// `Vehicle.CurrentLocation.*` and `Vehicle.Speed`), with the client of
/// dkastl/maplibre-ivi.
class KuksaCarPositions implements CarPositions {
  KuksaCarPositions([String? address]) : _address = address ?? kuksaAddress() {
    _signals = KuksaVehicleSignals(_address);
  }

  final String _address;
  late final KuksaVehicleSignals _signals;

  @override
  Stream<CarFix> get fixes => _signals.states.map(
    (s) => CarFix(lat: s.latitude, lon: s.longitude, headingDeg: s.heading, speedKmh: s.speed),
  );

  @override
  Future<bool?> isWritten() => kuksaPositionIsWritten(_address);

  @override
  Future<void> close() => _signals.close();
}
