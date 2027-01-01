import AVFoundation
import CoreLocation
import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "DeviceChannel") {
      DeviceChannel.register(with: registrar)
      WindowChannel.register(with: registrar)
    }
  }
}

/// The part of Android's `DeviceChannel.kt` that Crew needs on an iPhone
/// (trial, vehicle-app#297). The Dart side copes with what is missing.
enum DeviceChannel {
  private static let location = CLLocationManager()
  private static let alwaysAskedKey = "org.buspilot.vehicle.location_always_asked"

  static func register(with registrar: FlutterPluginRegistrar) {
    UIDevice.current.isBatteryMonitoringEnabled = true
    _ = location  // made now, so that it knows the access when asked
    FlutterMethodChannel(
      name: "org.buspilot.vehicle/battery", binaryMessenger: registrar.messenger()
    ).setMethodCallHandler { call, result in
      result(call.method == "getBattery" ? battery() : FlutterMethodNotImplemented)
    }
    let channel = FlutterMethodChannel(
      name: "org.buspilot.vehicle/device", binaryMessenger: registrar.messenger())
    channel.setMethodCallHandler { call, result in
      switch call.method {
      case "keepScreenOn":
        let on = (call.arguments as? [String: Any])?["on"] as? Bool ?? false
        UIApplication.shared.isIdleTimerDisabled = on
        result(nil)
      case "getDeviceState":
        result([
          "ignoringBatteryOptimizations": true,
          "appVersion": Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "",
        ])
      case "locationAccess":
        let status = location.authorizationStatus
        result([
          "allowed": status == .authorizedAlways || status == .authorizedWhenInUse,
          "precise": location.accuracyAuthorization == .fullAccuracy,
          "alwaysAsked": UserDefaults.standard.bool(forKey: alwaysAskedKey),
          // How good the last position is, in metres, and how old, in seconds.
          "accuracy": location.location?.horizontalAccuracy ?? -1,
          "age": location.location.map { -$0.timestamp.timeIntervalSinceNow } ?? -1,
        ])
      case "askLocationAlways":
        location.requestAlwaysAuthorization()
        UserDefaults.standard.set(true, forKey: alwaysAskedKey)
        result(nil)
      case "openLocationSettings":
        // iOS lets an app open only its own settings page.
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return result(false) }
        UIApplication.shared.open(url) { result($0) }
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  /// The keys of Android's `BatteryReader.kt`. iOS does not say how the phone
  /// is charged, nor its temperature or health.
  private static func battery() -> [String: Any] {
    let device = UIDevice.current
    guard device.batteryLevel >= 0 else { return ["available": false] }
    let (status, plugged): (String, String) =
      switch device.batteryState {
      case .charging: ("charging", "usb")
      case .full: ("full", "usb")
      case .unplugged: ("discharging", "none")
      default: ("unknown", "unknown")
      }
    return [
      "available": true, "level": Int((device.batteryLevel * 100).rounded()),
      "status": status, "plugged": plugged,
    ]
  }
}

/// Crew's window on an iPad (vehicle-app#303): where its buttons are, how it
/// is turned, and whether another app beside it keeps the camera away.
enum WindowChannel {
  private static var observers: [NSObjectProtocol] = []

  static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(
      name: "org.buspilot.vehicle/window", binaryMessenger: registrar.messenger())
    channel.setMethodCallHandler { call, result in
      switch call.method {
      case "topInset": result(topInset { channel.invokeMethod("topInset", arguments: $0) })
      case "orientation": result(orientation())
      default: result(FlutterMethodNotImplemented)
      }
    }
    let center = NotificationCenter.default
    observers.forEach(center.removeObserver)
    observers = [
      center.addObserver(forName: AVCaptureSession.wasInterruptedNotification, object: nil, queue: .main) { note in
        let reason = (note.userInfo?[AVCaptureSessionInterruptionReasonKey] as? NSNumber)?.intValue
        let beside = AVCaptureSession.InterruptionReason.videoDeviceNotAvailableWithMultipleForegroundApps
        if reason == beside.rawValue { channel.invokeMethod("cameraBlocked", arguments: true) }
      },
      center.addObserver(forName: AVCaptureSession.interruptionEndedNotification, object: nil, queue: .main) { _ in
        channel.invokeMethod("cameraBlocked", arguments: false)
      },
    ]
  }

  private static var scene: UIWindowScene? {
    UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
  }

  /// The top of the area below the window buttons (iPadOS 26 and later), and
  /// from now on every change of it: it moves on while a window is resized.
  private static func topInset(changed: @escaping (Double) -> Void) -> Double {
    guard #available(iOS 26.0, *), UIDevice.current.userInterfaceIdiom == .pad,
      let window = scene?.windows.first(where: \.isKeyWindow) ?? scene?.windows.first
    else { return 0 }
    let view: UIView = window.rootViewController?.view ?? window
    if !view.subviews.contains(where: { $0 is TopInsetProbe }) {
      let probe = TopInsetProbe(changed: changed)
      view.addSubview(probe)
      NSLayoutConstraint.activate([
        probe.topAnchor.constraint(equalTo: view.topAnchor),
        probe.bottomAnchor.constraint(equalTo: view.layoutGuide(for: .safeArea(cornerAdaptation: .vertical)).topAnchor),
        probe.leadingAnchor.constraint(equalTo: view.leadingAnchor),
        probe.trailingAnchor.constraint(equalTo: view.trailingAnchor),
      ])
    }
    return TopInsetProbe.inset(of: view)
  }

  /// In the names of Flutter's `DeviceOrientation`: an app turned to the
  /// right is a device turned to the left.
  private static func orientation() -> String? {
    switch scene?.interfaceOrientation {
    case .portrait: "portraitUp"
    case .portraitUpsideDown: "portraitDown"
    case .landscapeRight: "landscapeLeft"
    case .landscapeLeft: "landscapeRight"
    default: nil
    }
  }
}

/// An unseen view over the space above the content: iOS lays it out again
/// whenever that space or the window's width changes.
@available(iOS 26.0, *)
private final class TopInsetProbe: UIView {
  private let changed: (Double) -> Void
  private var last = -1.0

  /// Over the whole screen there are no buttons, only the status bar. Asked
  /// for its height, as iPadOS keeps the safe area of the small window after
  /// that was made as big as the screen: the title stood under the clock.
  static func inset(of view: UIView) -> Double {
    guard let window = view.window, let scene = window.windowScene else { return 0 }
    if window.bounds.size == scene.screen.bounds.size {
      return Double(scene.statusBarManager?.statusBarFrame.height ?? 0)
    }
    return Double(view.edgeInsets(for: .safeArea(cornerAdaptation: .vertical)).top)
  }

  init(changed: @escaping (Double) -> Void) {
    self.changed = changed
    super.init(frame: .zero)
    translatesAutoresizingMaskIntoConstraints = false
    isUserInteractionEnabled = false
    backgroundColor = .clear
  }

  required init?(coder: NSCoder) { nil }

  override func layoutSubviews() {
    super.layoutSubviews()
    guard let view = superview else { return }
    let now = Self.inset(of: view)
    guard now != last else { return }
    last = now
    changed(now)
  }
}
