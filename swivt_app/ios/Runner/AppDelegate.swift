import Flutter
import GoogleMaps
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    if let key = Bundle.main.object(forInfoDictionaryKey: "MapsApiKey") as? String {
      GMSServices.provideAPIKey(key)
    }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)

    // Hands Dart the Maps key from Info.plist, for address lookups.
    let config = FlutterMethodChannel(
      name: "swivt/config",
      binaryMessenger: engineBridge.applicationRegistrar.messenger())
    config.setMethodCallHandler { call, result in
      if call.method == "mapsApiKey" {
        result(Bundle.main.object(forInfoDictionaryKey: "MapsApiKey") as? String)
      } else {
        result(FlutterMethodNotImplemented)
      }
    }
  }
}
