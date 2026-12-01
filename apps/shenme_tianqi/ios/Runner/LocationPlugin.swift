import CoreLocation
import Flutter

/// 定位（2026-12-01）：只要大致位置（Info.plist 的 NSLocationDefaultAccuracyReduced，系统默认只给几公里精度），
/// 点“用我的位置”时才要权限（使用期间），取到一次就停。坐标在这里就四舍五入到 0.1°（约 10 公里，区县级）再交给 Flutter，
/// App 只拿它去问服务端是哪个区县，不存。
/// 通道 shenmetianqi/location 的 coarse：成功给 {lat, lon}，失败的错误码是 denied / disabled / timeout / failed / busy
final class LocationPlugin: NSObject, FlutterPlugin, CLLocationManagerDelegate {
  private let manager = CLLocationManager()
  private var pending: FlutterResult?
  private var locating = false

  static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(name: "shenmetianqi/location", binaryMessenger: registrar.messenger())
    registrar.addMethodCallDelegate(LocationPlugin(), channel: channel)
  }

  override init() {
    super.init()
    manager.delegate = self
    manager.desiredAccuracy = kCLLocationAccuracyReduced
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    guard call.method == "coarse" else {
      result(FlutterMethodNotImplemented)
      return
    }
    guard pending == nil else {
      result(FlutterError(code: "busy", message: nil, details: nil))
      return
    }
    pending = result
    switch manager.authorizationStatus {
    case .notDetermined:
      // 系统弹窗选完以后走 locationManagerDidChangeAuthorization
      manager.requestWhenInUseAuthorization()
    case .denied, .restricted:
      finish(error: "denied")
    default:
      start()
    }
  }

  func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
    guard pending != nil, !locating else { return }
    switch manager.authorizationStatus {
    case .notDetermined:
      return
    case .denied, .restricted:
      finish(error: "denied")
    default:
      start()
    }
  }

  /// 取一次；15 秒没结果就算超时（定位服务整个关了的话，系统会自己提示去打开，这边按取不到处理）
  private func start() {
    locating = true
    perform(#selector(onTimeout), with: nil, afterDelay: 15)
    manager.requestLocation()
  }

  @objc private func onTimeout() {
    finish(error: "timeout")
  }

  func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
    guard let loc = locations.last else { return }
    finish(value: ["lat": Self.round1(loc.coordinate.latitude), "lon": Self.round1(loc.coordinate.longitude)])
  }

  func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
    let denied = (error as? CLError)?.code == .denied
    finish(error: denied ? "denied" : "failed")
  }

  private static func round1(_ v: Double) -> Double { (v * 10).rounded() / 10 }

  private func finish(value: Any? = nil, error: String? = nil) {
    NSObject.cancelPreviousPerformRequests(withTarget: self, selector: #selector(onTimeout), object: nil)
    locating = false
    manager.stopUpdatingLocation()
    guard let result = pending else { return }
    pending = nil
    if let error {
      result(FlutterError(code: error, message: nil, details: nil))
    } else {
      result(value)
    }
  }
}
