import Flutter
import GoogleMaps
import UIKit
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    let apiKey = (Bundle.main.object(forInfoDictionaryKey: "GMSApiKey") as? String) ?? ""
    if !apiKey.isEmpty {
      GMSServices.provideAPIKey(apiKey)
    }

    // Must be set before launch completes. Under UIScene, plugins register later;
    // with no delegate, firebase_messaging takes ownership and
    // flutter_local_notifications never receives its callbacks.
    UNUserNotificationCenter.current().delegate = self

    // Under UIScene, applicationDidBecomeActive is not called, so clear the
    // badge when a scene becomes active instead.
    NotificationCenter.default.addObserver(
      self,
      selector: #selector(clearBadge),
      name: UIScene.didActivateNotification,
      object: nil
    )

    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
  }

  // Reset the app icon badge every time the app becomes active so a stale push
  // count does not linger after the user has opened the app.
  @objc private func clearBadge() {
    if #available(iOS 16.0, *) {
      UNUserNotificationCenter.current().setBadgeCount(0)
    } else {
      UIApplication.shared.applicationIconBadgeNumber = 0
    }
  }
}
