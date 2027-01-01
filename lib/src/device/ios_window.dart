import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../l10n/l10n.dart';
import '../ui/widgets.dart';
import 'iphone.dart';

/// What iOS says about Crew's window (`AppDelegate.swift`, vehicle-app#303).
/// On an iPad the app can stand in a window or beside another app.
class IosWindow {
  static const _channel = MethodChannel('org.buspilot.vehicle/window');

  /// iPadOS took the camera away because another app is beside Crew.
  static final ValueNotifier<bool> cameraBlocked = ValueNotifier(false);

  /// How far down the content has to start to stay clear of the window
  /// buttons at the top left, or of the status bar over the whole screen; 0
  /// where iOS needs no help.
  static final ValueNotifier<double> topInset = ValueNotifier(0);

  static void _listen() => _channel.setMethodCallHandler((call) async {
    switch (call.method) {
      case 'cameraBlocked':
        cameraBlocked.value = call.arguments == true;
      case 'topInset':
        topInset.value = (call.arguments as num).toDouble();
    }
  });

  /// Asks once; from then on iOS tells every change by itself.
  static Future<void> watchTopInset() async {
    _listen();
    try {
      topInset.value = await _channel.invokeMethod<double>('topInset') ?? 0;
    } on Exception {
      topInset.value = 0;
    }
  }

  /// How the app is shown, in the camera's terms; null if unknown.
  static Future<DeviceOrientation?> orientation() async {
    if (!onIphone) return null;
    try {
      final name = await _channel.invokeMethod<String>('orientation');
      return DeviceOrientation.values.where((o) => o.name == name).firstOrNull;
    } on Exception {
      return null;
    }
  }
}

/// Keeps every screen below the window buttons of iPadOS: Flutter does not
/// count them as a part of the safe area.
class BelowWindowButtons extends StatefulWidget {
  const BelowWindowButtons({super.key, required this.child});

  final Widget child;

  @override
  State<BelowWindowButtons> createState() => _BelowWindowButtonsState();
}

class _BelowWindowButtonsState extends State<BelowWindowButtons>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    if (!onIphone) return;
    WidgetsBinding.instance.addObserver(this);
    IosWindow.watchTopInset();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeMetrics() => IosWindow.watchTopInset();

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    // The same tree with and without, so that no screen loses its state.
    return ValueListenableBuilder(
      valueListenable: IosWindow.topInset,
      child: widget.child,
      builder: (context, top, child) => MediaQuery(
        data: top <= media.padding.top
            ? media
            : media.copyWith(
                padding: media.padding.copyWith(top: top),
                viewPadding: media.viewPadding.copyWith(top: top),
              ),
        child: child!,
      ),
    );
  }
}

/// Over a camera picture: says why it stands still beside another app.
class CameraBlockedNotice extends StatefulWidget {
  const CameraBlockedNotice({super.key, required this.child});

  final Widget child;

  @override
  State<CameraBlockedNotice> createState() => _CameraBlockedNoticeState();
}

class _CameraBlockedNoticeState extends State<CameraBlockedNotice>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    // From an earlier camera screen; iOS says it again for this one.
    IosWindow.cameraBlocked.value = false;
    if (onIphone) IosWindow._listen();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// The camera screens close the camera behind another app and open it anew
  /// after that, so iOS never says that the old one is free again.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      IosWindow.cameraBlocked.value = false;
    }
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      widget.child,
      ValueListenableBuilder(
        valueListenable: IosWindow.cameraBlocked,
        builder: (context, blocked, _) => blocked
            ? Center(
                child: Notice(
                  key: const Key('camera-blocked'),
                  text: context.l10n.cameraBesideApp,
                ),
              )
            : const SizedBox.shrink(),
      ),
    ],
  );
}
