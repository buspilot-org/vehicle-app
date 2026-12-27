import 'package:flutter/widgets.dart';

import 'road_map_data.dart';

/// The thin map layer of the on-the-road screen (vehicle-app#127): the
/// screen hands over plain data, and the map draws it. Phones and tablets
/// use MapLibre ([maplibreRoadMap]); the car screen (vehicle-app#137) can
/// bring its own without changing the screens; tests use a fake.
///
/// The map follows the bus by itself, on large screens in the view the
/// driver chose ([RoadMapData.mode]); it takes no pans or zooms.
typedef RoadMapBuilder = Widget Function(BuildContext context, RoadMapData data);
