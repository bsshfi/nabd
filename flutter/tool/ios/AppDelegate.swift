import Flutter
import UIKit
import UserNotifications

/// نبض — جسر الآيفون: رقم الأيقونة، ومفتاح العائلة والأسماء لملحق الإشعارات (على الجهاز نفسه فقط، داخل App Group)
@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  static let group = "group.com.wamdarc.nabd"

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    UNUserNotificationCenter.current().delegate = self
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let ch = FlutterMethodChannel(name: "nabd/ios", binaryMessenger: engineBridge.applicationRegistrar.messenger())
    ch.setMethodCallHandler { call, result in
      switch call.method {
      case "badge":
        let n = call.arguments as? Int ?? 0
        if #available(iOS 16.0, *) {
          UNUserNotificationCenter.current().setBadgeCount(n)
        } else {
          UIApplication.shared.applicationIconBadgeNumber = n
        }
        result(nil)
      case "share":
        let d = UserDefaults(suiteName: AppDelegate.group)
        if let v = call.arguments as? [String: Any], let j = try? JSONSerialization.data(withJSONObject: v) {
          d?.set(j, forKey: "nabd")
        } else {
          d?.removeObject(forKey: "nabd")
        }
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }
}
