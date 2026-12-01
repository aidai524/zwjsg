import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// 这台手机给不给“什么鬼天气”发通知
enum PushPermission {
  /// 开了
  granted,

  /// 还没问过（iOS 第一次、安卓 13 起第一次）：可以弹系统的授权框
  notDetermined,

  /// 关了、拒绝过：只能去系统设置里开
  denied,

  /// 电脑上跑测试、原生插件不在
  unknown,
}

/// 推送（2026-12-01）：iOS 直连苹果推送，安卓阿里云移动推送（原生在 ios/Runner/PushPlugin.swift、安卓 PushPlugin.kt），
/// 和“再玩我是狗”同一套做法。
/// - [register] 拿这台手机的设备号交给后端；[ask] 为 true 时还没问过就弹系统的授权框，false 时只在已经开了通知时拿。
///   安卓阿里云推送的 AppKey 没配（local.properties 里的 emas.appKey）时拿不到，返回 null
/// - [listen] 接点开的推送：冷启动时点的那条先交过来，之后点一条交一条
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

  static Future<PushPermission> permission() async {
    if (!isSupported) return PushPermission.unknown;
    try {
      return switch (await _channel.invokeMethod<String>('permission')) {
        'granted' => PushPermission.granted,
        'not_determined' => PushPermission.notDetermined,
        'denied' => PushPermission.denied,
        _ => PushPermission.unknown,
      };
    } on PlatformException {
      return PushPermission.unknown;
    } on MissingPluginException {
      return PushPermission.unknown;
    }
  }

  /// 打开系统设置里这个 App 的通知页（拒绝过以后只能去那里开）
  static Future<void> openSettings() async {
    if (!isSupported) return;
    try {
      await _channel.invokeMethod<void>('openSettings');
    } on PlatformException {
      // 打不开就算了
    } on MissingPluginException {
      // 同上
    }
  }

  /// 开始接点开的推送。[onTap] 拿到的是后端推送里带的数据（type 等，值都是字符串）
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
}
