import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../map/road_map_layer.dart';
import '../road/on_road_screen.dart';
import '../road/road_controller.dart';
import '../ui/theme.dart';
import 'test_drive.dart';

/// The on-the-road screen of a test drive (vehicle-app#259): the same as on a
/// real trip, below a bar that says it is a test and ends it.
class TestDriveScreen extends StatelessWidget {
  const TestDriveScreen({
    super.key,
    required this.test,
    required this.road,
    required this.onEnd,
    this.keepScreenOn,
    this.dimScreen,
    this.charging,
    this.map,
    this.carInFront,
  });

  final TestDrive test;
  final RoadController road;
  final VoidCallback onEnd;
  final Future<void> Function(bool on)? keepScreenOn;
  final Future<void> Function(bool dim)? dimScreen;
  final Future<bool> Function()? charging;
  final RoadMapBuilder? map;
  final ValueListenable<bool>? carInFront;

  @override
  Widget build(BuildContext context) {
    final bp = context.brand;
    return Column(
      children: [
        Material(
          color: bp.arrivingTint,
          child: SafeArea(
            bottom: false,
            child: ListenableBuilder(
              listenable: test,
              builder: (context, _) {
                final l = context.l10n;
                return Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
                  child: Row(
                    children: [
                      Icon(Icons.science_outlined, color: bp.arrivingText),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          test.finished ? l.testDriveOver : l.testDriveOn,
                          key: const Key('test-drive-bar'),
                          style: Theme.of(context).textTheme.titleMedium?.copyWith(color: bp.arrivingText),
                        ),
                      ),
                      // Nothing to tap while the bus drives.
                      TextButton(key: const Key('test-drive-end'), onPressed: test.drives ? null : onEnd, child: Text(l.testDriveEnd)),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
        Expanded(
          child: MediaQuery.removePadding(
            context: context,
            removeTop: true,
            child: OnRoadScreen(
              key: ObjectKey(test),
              controller: road,
              test: true,
              keepScreenOn: keepScreenOn,
              dimScreen: dimScreen,
              charging: charging,
              map: map,
              carInFront: carInFront,
            ),
          ),
        ),
      ],
    );
  }
}
