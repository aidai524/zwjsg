import Flutter
import UIKit
import UserNotifications

/// 推送（汪一下，2026-11-27）：直连苹果推送（APNs），不用第三方 SDK。拿到 deviceToken 交给 Flutter，Flutter 再交给后端。
/// register(ask:)：已经开了通知就直接拿；还没问过、ask 为 true 时先弹系统的授权框（建群、进群时）；拒绝了就返回 nil。
final class PushPlugin: NSObject, FlutterPlugin {
  private var waiting: [FlutterResult] = []

  static func register(with registrar: FlutterPluginRegistrar) {
    let plugin = PushPlugin()
    let channel = FlutterMethodChannel(name: "zwjsg/push", binaryMessenger: registrar.messenger())
    registrar.addMethodCallDelegate(plugin, channel: channel)
    // 苹果把 deviceToken 交给 AppDelegate，Flutter 的 AppDelegate 再转给登记过的插件
    registrar.addApplicationDelegate(plugin)
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    guard call.method == "register" else { return result(FlutterMethodNotImplemented) }
    let ask = (call.arguments as? [String: Any])?["ask"] as? Bool ?? false
    let center = UNUserNotificationCenter.current()
    center.getNotificationSettings { settings in
      DispatchQueue.main.async {
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral:
          self.registerRemote(result)
        case .notDetermined where ask:
          center.requestAuthorization(options: [.alert, .sound, .badge]) { granted, _ in
            DispatchQueue.main.async { granted ? self.registerRemote(result) : result(nil) }
          }
        default:
          result(nil)
        }
      }
    }
  }

  private func registerRemote(_ result: @escaping FlutterResult) {
    waiting.append(result)
    UIApplication.shared.registerForRemoteNotifications()
    // 网络不通时苹果可能一直不回：10 秒后算没拿到，下次打开再试
    DispatchQueue.main.asyncAfter(deadline: .now() + 10) { [weak self] in self?.finish(nil) }
  }

  private func finish(_ token: String?) {
    let results = waiting
    waiting = []
    results.forEach { $0(token) }
  }

  func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
    finish(deviceToken.map { String(format: "%02x", $0) }.joined())
  }

  func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
    ScreenTimeStore.append("推送没登记上：\(error.localizedDescription)")
    finish(nil)
  }
}
