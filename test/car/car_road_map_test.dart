import 'package:buspilot_vehicle/src/car/car_positions.dart';
import 'package:buspilot_vehicle/src/car/car_road_map.dart';
import 'package:buspilot_vehicle/src/map/geo_point.dart';
import 'package:buspilot_vehicle/src/map/road_map_data.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

// The map on a car screen (vehicle-app#153): what can be checked without
// the native library.
void main() {
  const colours = (primary: Color(0xFF1B6FB5), accent: Color(0xFFF8B500), unknown: Color(0xFF8D9BB3));

  Map<String, dynamic> base() => {
    'version': 8,
    'sprite': '/maps/sprites/buspilot',
    'glyphs': 'fonts/{fontstack}/{range}.pbf',
    'sources': {
      'openmaptiles': {'type': 'vector', 'url': 'https://tiles.example/data/v3.json', 'attribution': '<a href="https://openmaptiles.org/">&copy; OpenMapTiles</a> <a href="https://www.openstreetmap.org/copyright">&copy; OpenStreetMap contributors</a>'},
      'hills': {'type': 'raster', 'tiles': ['/hills/{z}/{x}/{y}.png']},
    },
    'layers': [
      {'id': 'background', 'type': 'background'},
    ],
  };

  test('the route\'s sources and layers on top, in the phone\'s colours', () {
    final style = carMapStyle(base(), Uri.parse('https://maps.example/styles/buspilot-ja.json'), colours);
    final sources = style['sources'] as Map<String, dynamic>;
    for (final id in ['bp-line', 'bp-stops', 'bp-bus', 'bp-bus-arrow']) {
      expect(sources[id]['type'], 'geojson');
    }
    final layers = (style['layers'] as List).cast<Map<String, dynamic>>();
    expect(layers.first['id'], 'background');
    expect(layers.skip(1).map((l) => l['id']), ['bp-line-casing', 'bp-line', 'bp-line-straight', 'bp-stops', 'bp-bus', 'bp-bus-arrow']);
    expect(layers.firstWhere((l) => l['id'] == 'bp-line')['paint']['line-color'], '#1b6fb5');
    expect(layers.firstWhere((l) => l['id'] == 'bp-stops')['paint']['circle-color'], ['match', ['get', 'kind'], 'next', '#f8b500', 'passed', '#8d9bb3', '#ffffff']);
  });

  test('relative URLs made absolute (the style is loaded from a file), placeholders kept', () {
    final style = carMapStyle(base(), Uri.parse('https://maps.example/styles/buspilot-ja.json'), colours);
    expect(style['sprite'], 'https://maps.example/maps/sprites/buspilot');
    expect(style['glyphs'], 'https://maps.example/styles/fonts/{fontstack}/{range}.pbf');
    expect(style['sources']['openmaptiles']['url'], 'https://tiles.example/data/v3.json');
    expect(style['sources']['hills']['tiles'], ['https://maps.example/hills/{z}/{x}/{y}.png']);
  });

  test('several sprites and a GeoJSON source by URL also made absolute', () {
    final b = base()
      ..['sprite'] = [
        {'id': 'default', 'url': '/sprites/a'},
      ];
    (b['sources'] as Map<String, dynamic>)['areas'] = {'type': 'geojson', 'data': 'areas.geojson'};
    final style = carMapStyle(b, Uri.parse('https://maps.example/styles/x.json'), colours);
    expect(style['sprite'][0]['url'], 'https://maps.example/sprites/a');
    expect(style['sources']['areas']['data'], 'https://maps.example/styles/areas.geojson');
  });

  test('the attribution as plain text', () {
    expect(carMapAttribution(base()), '© OpenMapTiles © OpenStreetMap contributors');
    expect(
      carMapAttribution({
        'sources': {
          'a': {'attribution': 'Tiles&nbsp;&amp; data'},
        },
      }),
      'Tiles & data',
    );
  });

  test('the camera fits the line, not closer than following the bus', () {
    final line = [const GeoPoint(34.68, 135.17), const GeoPoint(34.70, 135.21)];
    final c = fitCamera(line, const Size(600, 800));
    expect(c.latitude, closeTo(34.69, 0.001));
    expect(c.longitude, closeTo(135.19, 1e-9));
    // 0.04° of longitude in 520 px: about zoom 13.
    expect(c.zoom, closeTo(13.0, 0.5));
    expect(fitCamera([line.first, line.first], const Size(600, 800)).zoom, 16);
  });

  test('the bus where the car says it is; followed on the trip, else the whole line with it', () {
    const line = [GeoPoint(34.68, 135.17), GeoPoint(34.70, 135.21)];
    const seen = GeoPoint(34.69, 135.18);
    const fix = CarFix(lat: 34.695, lon: 135.19, headingDeg: 0, speedKmh: 30);
    const own = GeoPoint(34.695, 135.19);
    const running = RoadMapData(line: line, stops: [], bus: seen);
    const due = RoadMapData(line: line, stops: []);
    expect(carMapView(running, fix), (bus: own, follow: true, frame: const <GeoPoint>[]));
    expect(carMapView(running, null).bus, seen, reason: 'the car is silent');
    final before = carMapView(due, fix);
    expect((before.bus, before.follow), (own, false));
    expect(before.frame, [...line, own]);
    expect(carMapView(due, null).frame, line);
    expect(carMapView(due, null).bus, isNull);
    expect(carMapView(const RoadMapData(line: line, stops: [], offline: true), fix).follow, isTrue);
  });

  test('a bus that drives out of the picture: seen on each side', () {
    const frame = [GeoPoint(34.68, 135.17), GeoPoint(34.70, 135.21)];
    expect(outsideOf(const GeoPoint(34.69, 135.18), frame), isFalse);
    expect(outsideOf(frame.first, frame), isFalse);
    for (final p in const [GeoPoint(34.67, 135.18), GeoPoint(34.71, 135.18), GeoPoint(34.69, 135.16), GeoPoint(34.69, 135.22)]) {
      expect(outsideOf(p, frame), isTrue);
    }
  });

  test('the map draws the same GeoJSON as the phone', () {
    const d = RoadMapData(
      line: [GeoPoint(34.68, 135.17), GeoPoint(34.70, 135.21)],
      lineFromStops: true,
      stops: [MapStop(sequence: 1, point: GeoPoint(34.68, 135.17), kind: MapStopKind.next)],
    );
    expect(roadLineGeoJson(d)['features'], [
      {
        'type': 'Feature',
        'properties': {'straight': true},
        'geometry': {
          'type': 'LineString',
          'coordinates': [
            [135.17, 34.68],
            [135.21, 34.70],
          ],
        },
      },
    ]);
    expect((roadStopsGeoJson(d)['features'] as List).single['properties'], {'kind': 'next'});
    expect(roadBusGeoJson(null)['features'], isEmpty);
  });
}
