import 'package:flutter/services.dart';

/// 定位失败，[message] 是给用户看的话
class LocationException implements Exception {
  const LocationException(this.code, this.message);

  /// denied / disabled / timeout / failed / busy / unavailable
  final String code;
  final String message;

  @override
  String toString() => message;
}

/// 定位（2026-12-01，需求文档 P0“申请定位权限，可拒绝”）：
/// - 只要粗略位置：安卓只申请 ACCESS_COARSE_LOCATION，iOS 默认只给大致位置（NSLocationDefaultAccuracyReduced）
/// - 点“用我的位置”时才要权限、才取一次；不在后台定位，不记轨迹
/// - 坐标在手机上先四舍五入到 0.1°（约 10 公里，区县级），再交给服务端问是哪个区县；服务端不存
/// 原生在安卓 location/LocationChannel.kt、iOS LocationPlugin.swift；测试里换成假的
abstract class LocationSource {
  /// 返回 (纬度, 经度)，已经四舍五入到 0.1°
  Future<(double, double)> coarse();
}

class ChannelLocationSource implements LocationSource {
  const ChannelLocationSource();

  static const _channel = MethodChannel('shenmetianqi/location');

  static const _messages = {
    'denied': '没给定位权限。手动搜一下城市也一样，想用定位可以去系统设置里打开',
    'disabled': '手机的定位服务关着，手动搜一下城市吧',
    'timeout': '定位太久没结果，手动搜一下城市吧',
    'busy': '正在定位，稍等一下',
  };

  @override
  Future<(double, double)> coarse() async {
    try {
      final r = await _channel.invokeMapMethod<String, Object?>('coarse');
      final lat = (r?['lat'] as num?)?.toDouble();
      final lon = (r?['lon'] as num?)?.toDouble();
      if (lat == null || lon == null) throw const LocationException('failed', '没拿到位置，手动搜一下城市吧');
      return (round1(lat), round1(lon));
    } on PlatformException catch (e) {
      throw LocationException(e.code, _messages[e.code] ?? '没拿到位置，手动搜一下城市吧');
    } on MissingPluginException {
      throw const LocationException('unavailable', '这台设备用不了定位，手动搜一下城市吧');
    }
  }

  /// 四舍五入到 0.1°：原生那边已经做过，这里再保险一次
  static double round1(double v) => (v * 10).roundToDouble() / 10;
}
