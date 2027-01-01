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
  static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(
      name: "org.buspilot.vehicle/device", binaryMessenger: registrar.messenger())
    channel.setMethodCallHandler { call, result in
      switch call.method {
      case "keepScreenOn":
        let on = (call.arguments as? [String: Any])?["on"] as? Bool ?? false
        UIApplication.shared.isIdleTimerDisabled = on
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
}
