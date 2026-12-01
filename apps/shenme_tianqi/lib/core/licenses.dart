import 'package:flutter/foundation.dart';

/// 开源许可页（“设置 › 开源许可”）要列的东西里，Dart 包的许可 Flutter 自己会列；
/// 这里补上 Dart 包以外、打包进 App 的第三方东西（2026-12-01）。两个平台带的不一样：
/// - 安卓：阿里云移动推送 SDK（build.gradle.kts 里的 com.aliyun.ams:alicloud-android-push 4.0.1）。
///   它不是开源软件，按阿里云的服务协议使用；列在这里，让用户知道 App 里带了它、它是干什么的
/// - iOS：没有（推送直连苹果，不用第三方 SDK；天气动画、形象都是代码画的）
/// 新打包进第三方的模型、字体、素材、SDK 时，在这里加一条。只在 main() 里注册一次
abstract final class AppLicenses {
  static const aliyunPush = '阿里云移动推送 SDK';

  static bool _registered = false;

  /// 加到 [LicenseRegistry]：许可页打开时才生成
  static void register({TargetPlatform? platform}) {
    if (_registered) return;
    _registered = true;
    final target = platform ?? defaultTargetPlatform;
    LicenseRegistry.addLicense(() => entries(target));
  }

  /// [platform] 上的 App 里带着的那几条
  static Stream<LicenseEntry> entries(TargetPlatform platform) async* {
    if (platform == TargetPlatform.android) {
      yield const LicenseEntryWithLineBreaks([aliyunPush], _aliyunPushNotice);
    }
  }

  static const _aliyunPushNotice = '安卓版用阿里云移动推送 SDK（com.aliyun.ams:alicloud-android-push 4.0.1，'
      '以及它带的 alicloud-android-utdid、alicloud-android-logger、alicloud-android-error、alicloud-android-els）'
      '把早安播报、预警、变天提醒和家人的关心提醒推送到手机上。\n\n'
      'Copyright Alibaba Cloud Computing Ltd.（阿里云计算有限公司）\n\n'
      '它不是开源软件，按阿里云移动推送的服务协议使用，列在这里方便你知道 App 里带了它。'
      '它收集哪些信息、怎么用，见 App 的隐私政策和阿里云移动推送 SDK 的隐私权政策。'
      'iPhone 版的推送直连苹果的推送服务，不用这个 SDK。';
}
