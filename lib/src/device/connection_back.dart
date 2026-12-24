import 'dart:io' show Platform;

import 'package:flutter/services.dart';

/// One event each time a network that reaches the internet comes up on this
/// phone (vehicle-app#207), from `ConnectionBack.kt`: not for the one already
/// there when listening starts. Android tells the app, so nothing polls.
///
/// Null on other platforms. A network Android cannot check (some private-APN
/// SIMs) gives no event.
Stream<void>? connectionBackEvents() =>
    Platform.isAndroid ? const EventChannel('org.buspilot.vehicle/connectionBack').receiveBroadcastStream() : null;
