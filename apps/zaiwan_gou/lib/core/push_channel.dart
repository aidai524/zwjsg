import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// 推送（汪一下，2026-11-27）：iOS 直连苹果推送，安卓阿里云移动推送（原生在 PushPlugin.swift / PushPlugin.kt）。
/// - [register] 拿这台手机的设备号交给后端；[ask] 为 true 时没开通知会弹系统的授权框，false 时只在已经开了通知时拿。
///   安卓阿里云推送的 AppKey 没配（local.properties 里的 emas.appKey）时拿不到，返回 null，汪一下照样等打开 App 时看
/// - [listen] 接点开的推送：点通知冷启动时的那条先交过来，之后点一条交一条；[routeFor] 说打开哪一页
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

  /// 开始接点开的推送。[onTap] 拿到的是后端推送里带的数据（type、group_id，值都是字符串）
  static Future<void> listen(void Function(Map<String, String> data) onTap) async {
    if (!isSupported) return;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'tap') onTap(tapData(call.arguments));
    });
    try {
      final pending = await _channel.invokeMethod<Object>('ready');
      if (pending != null) onTap(tapData(pending));
    } on PlatformException {
      // 原生那边出错就不管冷启动那条了
    } on MissingPluginException {
      // 同上
    }
  }

  /// 原生交过来的数据：iOS 是推送里 aps 以外的字段（数字是数字），安卓阿里云推送全是字符串。统一成字符串
  @visibleForTesting
  static Map<String, String> tapData(Object? raw) => {
        if (raw is Map)
          for (final MapEntry(:key, :value) in raw.entries)
            if (key is String && key != 'aps' && value != null && value is! Map && value is! List) key: '$value',
      };

  /// 点开一条推送要打开哪一页（后端推送数据里的 type，见后端 SendNudgePush）：汪一下打开那个群，
  /// 群号不对就打开群组列表；认不出来的只打开 App（null）
  static String? routeFor(Map<String, String> data) {
    switch (data['type']) {
      case 'nudge':
        final id = int.tryParse(data['group_id'] ?? '');
        return id == null ? '/group' : '/group/$id';
      default:
        return null;
    }
  }
}
