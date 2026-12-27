import 'dart:async';

import 'package:buspilot_vehicle/src/device/own_position.dart';
import 'package:buspilot_vehicle/src/map/geo_point.dart';
import 'package:buspilot_vehicle/src/map/map_view_mode.dart';
import 'package:buspilot_vehicle/src/map/maplibre_road_map.dart';
import 'package:buspilot_vehicle/src/map/road_map_data.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, Object?> event({double lat = 35.68, double? accuracy = 5, double? bearing = 90, double? speedKmh = 30}) => {
  'lat': lat,
  'lon': 139.76,
  'accuracy': accuracy,
  'bearing': bearing,
  'speedKmh': speedKmh,
};

void main() {
  late StreamController<Object?> android;
  late bool sending;
  late OwnPosition own;

  void make() {
    android = StreamController<Object?>.broadcast();
    sending = true;
    own = OwnPosition(sending: () => sending, events: () => android.stream);
    addTearDown(own.dispose);
  }

  testWidgets('asks Android only while the map wants it, in front, on the device that sends', (tester) async {
    make();
    expect(android.hasListener, isFalse);
    own.want(true);
    expect(android.hasListener, isTrue);
    android.add(event());
    await tester.pump();
    expect(own.value!.at.lat, 35.68);
    expect(own.value!.heading, 90);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    expect(android.hasListener, isTrue, reason: 'a dialog above it');
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    expect(android.hasListener, isFalse);
    expect(own.value, isNull);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    expect(android.hasListener, isTrue);

    // Another device sends from now on.
    sending = false;
    android.add(event());
    await tester.pump();
    expect(own.value, isNull);
    expect(android.hasListener, isFalse);
    own.want(true);
    expect(android.hasListener, isFalse);

    sending = true;
    own.want(true);
    expect(android.hasListener, isTrue);
    own.want(false);
    expect(android.hasListener, isFalse);
  });

  testWidgets('an old place does not count, nor a vague one', (tester) async {
    make();
    own.want(true);
    android.add(event());
    await tester.pump();
    android.add(event(lat: 36, accuracy: 2000));
    await tester.pump();
    expect(own.value!.at.lat, 35.68);
    await tester.pump(const Duration(seconds: 9));
    expect(own.value, isNotNull);
    await tester.pump(const Duration(seconds: 2));
    expect(own.value, isNull);
    android.add(event(lat: 36, accuracy: null, bearing: null, speedKmh: null));
    await tester.pump();
    expect(own.value!.at.lat, 36);
    expect(own.value!.heading, isNull);
    own.want(false);
  });

  testWidgets('a standing bus keeps its place while GPS wanders', (tester) async {
    make();
    own.want(true);
    var told = 0;
    own.addListener(() => told++);
    android.add(event());
    await tester.pump();
    for (final m in [2, -3, 6]) {
      android.add(event(lat: 35.68 + m / 111320, speedKmh: 0));
      await tester.pump(const Duration(seconds: 6));
    }
    expect(told, 1);
    expect(own.value!.at.lat, 35.68, reason: 'still fresh, not wandering');
    android.add(event(lat: 35.68 + 4 / 111320, speedKmh: 15));
    await tester.pump();
    expect(told, 2, reason: 'it drives');
    android.add(event(lat: 35.68 + 20 / 111320, speedKmh: 0));
    await tester.pump();
    expect(told, 3, reason: 'too far to be wandering');
    own.want(false);
  });

  testWidgets('no positions from Android: asked again later, or at once after the settings', (tester) async {
    var asked = 0;
    final own = OwnPosition(
      sending: () => true,
      events: () {
        asked++;
        return const Stream.empty();
      },
    );
    own.want(true);
    await tester.pump();
    own.want(true);
    await tester.pump(const Duration(seconds: 29));
    own.want(true);
    expect(asked, 1);
    await tester.pump(const Duration(seconds: 2));
    own.want(true);
    expect(asked, 2);
    await tester.pump();
    for (final s in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
    expect(asked, 3);
    await tester.pump();
    own.dispose();
  });

  test('the map shows the own place only on a large screen, while the bus is on its trip', () {
    const engine = GeoPoint(35, 139), here = GeoPoint(35.001, 139);
    const fix = OwnFix(at: here, heading: 45, speedKmh: 30);
    RoadMapData data({GeoPoint? bus = engine, MapViewMode? mode = MapViewMode.headingUp, bool offline = false}) =>
        RoadMapData(line: const [], stops: const [], bus: bus, heading: 90, mode: mode, offline: offline);
    expect(roadMapBus(data(), fix), (bus: here, heading: 45.0, speedKmh: 30.0));
    expect(roadMapBus(data(), null), (bus: engine, heading: 90.0, speedKmh: null));
    expect(roadMapBus(data(mode: null), fix).bus, engine, reason: 'phones');
    expect(roadMapBus(data(bus: null), fix).bus, isNull, reason: 'not on the trip');
    expect(roadMapBus(data(bus: null, offline: true), fix).bus, here, reason: 'no connection');
  });
}
