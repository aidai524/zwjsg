import Flutter
import UIKit
import UserNotifications

/// 推送（汪一下，2026-11-27）：直连苹果推送（APNs），不用第三方 SDK。拿到 deviceToken 交给 Flutter，Flutter 再交给后端。
/// - register(ask:)：已经开了通知就直接拿；还没问过、ask 为 true 时先弹系统的授权框（建群、进群时）；拒绝了就返回 nil。
/// - 点开的推送交给 Flutter 打开那个群，Flutter 还没准备好（点推送冷启动）时先放着，等它来要（ready）。
///   通知中心的代理是 AppDelegate（启动时设好），Flutter 的 AppDelegate 把代理的调用转给每个登记过的插件，
///   每晚结算提醒（flutter_local_notifications）也在里面：它只管自己发的本地通知，这里只管后端推来的（userInfo 里有 type），
///   各自调 completionHandler，别的通知（比如屏幕使用时间扩展发的来电通知）两边都不碰。
/// 只把数据放在内存里，不用 UserDefaults（省得在隐私清单里申报）
final class PushPlugin: NSObject, FlutterPlugin {
  private var waiting: [FlutterResult] = []
  private var channel: FlutterMethodChannel?
  /// Flutter 已经在接点开的推送了
  private var dartReady = false
  /// 点开的推送，Flutter 还没准备好时先放着
  private var pendingTap: [String: String]?

  static func register(with registrar: FlutterPluginRegistrar) {
    let plugin = PushPlugin()
    let channel = FlutterMethodChannel(name: "zwjsg/push", binaryMessenger: registrar.messenger())
    plugin.channel = channel
    registrar.addMethodCallDelegate(plugin, channel: channel)
    // 苹果把 deviceToken、通知中心的代理调用交给 AppDelegate，Flutter 的 AppDelegate 再转给登记过的插件
    registrar.addApplicationDelegate(plugin)
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "register":
      let ask = (call.arguments as? [String: Any])?["ask"] as? Bool ?? false
      register(ask: ask, result: result)
    case "ready":
      // Flutter 开始接点开的推送了：点推送冷启动时的那条交过去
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
    ScreenTimeStore.append("推送没登记上：\(error.localizedDescription)")
    finish(nil)
  }

  // MARK: 通知中心的代理（AppDelegate 转过来的）

  /// 后端推来的（汪一下）：数据放在 aps 外面，一定有 type。本地通知、来电通知没有
  private static func fromBackend(_ userInfo: [AnyHashable: Any]) -> Bool {
    userInfo["type"] is String
  }

  /// App 开着时收到汪一下：照样弹横幅（和安卓一样；不然要等下次回到前台才看得到）
  func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    willPresent notification: UNNotification,
    withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
  ) {
    guard Self.fromBackend(notification.request.content.userInfo) else { return }
    completionHandler([.banner, .list, .sound])
  }

  /// 点开了汪一下：后端放在 aps 外面的数据（type、group_id）交给 Flutter，打开那个群
  func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    didReceive response: UNNotificationResponse,
    withCompletionHandler completionHandler: @escaping () -> Void
  ) {
    let userInfo = response.notification.request.content.userInfo
    guard Self.fromBackend(userInfo) else { return }
    if response.actionIdentifier == UNNotificationDefaultActionIdentifier {
      deliver(userInfo)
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
