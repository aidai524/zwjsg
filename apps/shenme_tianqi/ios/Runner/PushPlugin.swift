import Flutter
import UIKit
import UserNotifications

/// 推送（2026-12-01）：直连苹果推送（APNs），不用第三方 SDK，和“再玩我是狗”的 PushPlugin 同一套做法。
/// 拿到 deviceToken 交给 Flutter，Flutter 再交给后端；早安播报、预警、关心群提醒都推到这里。
/// - register(ask:)：已经开了通知就直接拿；还没问过、ask 为 true 时先弹系统的授权框；拒绝了就返回 nil
/// - 它也是通知中心的代理（AppDelegate 一启动就设好，冷启动时点的那条也接得到）：App 开着时照样弹横幅；
///   点开的推送交给 Flutter 打开对应的页面，Flutter 还没准备好时先放着，等它来要（ready）
/// 只把数据放在内存里，不用 UserDefaults（省得在隐私清单里申报）
final class PushPlugin: NSObject, FlutterPlugin {
  static let shared = PushPlugin()

  private var channel: FlutterMethodChannel?
  private var waiting: [FlutterResult] = []
  /// Flutter 已经在接点开的推送了
  private var dartReady = false
  /// 点开的推送，Flutter 还没准备好时先放着
  private var pendingTap: [String: String]?

  static func register(with registrar: FlutterPluginRegistrar) {
    let plugin = PushPlugin.shared
    let channel = FlutterMethodChannel(name: "zwjsg/push", binaryMessenger: registrar.messenger())
    plugin.channel = channel
    plugin.dartReady = false
    registrar.addMethodCallDelegate(plugin, channel: channel)
    // 苹果把 deviceToken 交给 AppDelegate，Flutter 的 AppDelegate 再转给登记过的插件
    registrar.addApplicationDelegate(plugin)
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "register":
      let ask = (call.arguments as? [String: Any])?["ask"] as? Bool ?? false
      register(ask: ask, result: result)
    case "permission":
      UNUserNotificationCenter.current().getNotificationSettings { settings in
        let status: String
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral: status = "granted"
        case .notDetermined: status = "not_determined"
        default: status = "denied"
        }
        DispatchQueue.main.async { result(status) }
      }
    case "openSettings":
      let url: URL?
      if #available(iOS 16.0, *) {
        url = URL(string: UIApplication.openNotificationSettingsURLString)
      } else {
        url = URL(string: UIApplication.openSettingsURLString)
      }
      if let url { UIApplication.shared.open(url) }
      result(nil)
    case "ready":
      dartReady = true
      result(pendingTap)
      pendingTap = nil
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func register(ask: Bool, result: @escaping FlutterResult) {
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
    NSLog("[push] 推送没登记上：%@", error.localizedDescription)
    finish(nil)
  }

  // MARK: 通知中心的代理

  /// App 开着时收到推送：照样弹横幅（预警、家人的提醒不能等到退出 App 才看到）
  func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    willPresent notification: UNNotification,
    withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
  ) {
    completionHandler([.banner, .list, .sound])
  }

  /// 点开了推送：后端放在 aps 外面的数据（type、location_id 这些）交给 Flutter
  func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    didReceive response: UNNotificationResponse,
    withCompletionHandler completionHandler: @escaping () -> Void
  ) {
    if response.actionIdentifier == UNNotificationDefaultActionIdentifier {
      deliver(response.notification.request.content.userInfo)
    }
    completionHandler()
  }

  private func deliver(_ userInfo: [AnyHashable: Any]) {
    var data: [String: String] = [:]
    for (key, value) in userInfo {
      guard let key = key as? String, key != "aps" else { continue }
      if let text = value as? String {
        data[key] = text
      } else if let number = value as? NSNumber {
        data[key] = number.stringValue
      }
    }
    DispatchQueue.main.async {
      if self.dartReady, let channel = self.channel {
        channel.invokeMethod("tap", arguments: data)
      } else {
        self.pendingTap = data
      }
    }
  }
}
