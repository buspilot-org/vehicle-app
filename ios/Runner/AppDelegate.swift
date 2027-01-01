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
