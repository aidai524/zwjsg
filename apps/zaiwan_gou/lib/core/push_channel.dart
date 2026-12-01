import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// 推送（汪一下，2026-11-27）：iOS 直连苹果推送，安卓阿里云移动推送（原生在 PushPlugin.swift / PushPlugin.kt）。
/// [register] 拿这台手机的设备号交给后端；[ask] 为 true 时没开通知会弹系统的授权框，false 时只在已经开了通知时拿。
/// 安卓阿里云推送的 AppKey 没配（local.properties 里的 emas.appKey）时拿不到，返回 null，汪一下照样等打开 App 时看
abstract final class PushChannel {
  static const _channel = MethodChannel('zwjsg/push');

  static String get platform => Platform.isIOS ? 'ios' : 'android';

  static bool get isSupported => debugSupportedOverride ?? (Platform.isIOS || Platform.isAndroid);

  /// 测试用：在电脑上跑测试时当成手机
  @visibleForTesting
  static bool? debugSupportedOverride;

  static Future<String?> register({required bool ask}) async {
    if (!isSupported) return null;
    try {
      return await _channel.invokeMethod<String>('register', {'ask': ask});
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }
}
