import 'package:avatar_engine/avatar_engine.dart';

import 'temp_unit.dart';

/// 天气图鉴的一项：名字、怎么解锁、卡片上画什么样的形象
class DexEntry {
  const DexEntry(this.key, this.name, this.how, this.temp, this.cond);

  /// 和服务端 config/weather.php 的 dex 一致（测试会对一遍）
  final String key;
  final String name;

  /// 怎么解锁（温度按用户选的单位写）
  final String Function(TempUnit unit) how;
  final WeatherTemp temp;
  final WeatherCond cond;
}

/// 天气图鉴（2026-12-01，需求文档第二版的“收集”）：常驻城市或临时城市（人在那儿）遇到这些天气，打开 App 看一眼就解锁。
/// 判断都在服务端（WeatherInterpreter::dex），这里只管名字、说明和画；没解锁的显示剪影和解锁条件
final kDex = <DexEntry>[
  DexEntry('first_snow', '第一场雪', (_) => '下雪的时候打开 App 看一眼', WeatherTemp.cold, WeatherCond.snow),
  DexEntry('thunder', '雷雨天', (_) => '打雷的时候', WeatherTemp.warm, WeatherCond.thunder),
  DexEntry('rainstorm', '暴雨天', (_) => '下暴雨，或者一天降水 50 毫米以上', WeatherTemp.mild, WeatherCond.heavyRain),
  DexEntry('hail', '冰雹天', (_) => '下冰雹的时候', WeatherTemp.warm, WeatherCond.hail),
  DexEntry('sleet', '雨夹雪', (_) => '雨夹雪、冻雨的时候', WeatherTemp.cold, WeatherCond.sleet),
  DexEntry('typhoon', '台风天', (_) => '所在城市发了台风预警', WeatherTemp.warm, WeatherCond.serious),
  DexEntry('cold_wave', '寒潮', (_) => '所在城市发了寒潮预警', WeatherTemp.freezing, WeatherCond.serious),
  DexEntry('heat', '烧烤模式', (u) => '一天最高 ${u.deg(35)} 以上', WeatherTemp.hot, WeatherCond.sunny),
  DexEntry('frozen', '冻成狗', (u) => '一天最低 ${u.deg(-10)} 以下', WeatherTemp.freezing, WeatherCond.cloudy),
  DexEntry('sauna', '桑拿天', (u) => '${u.deg(32)} 以上，湿度 70% 以上', WeatherTemp.hot, WeatherCond.humid),
  DexEntry('huinan', '回南天', (_) => '华南 2–4 月，湿度 90% 以上', WeatherTemp.mild, WeatherCond.humid),
  DexEntry('chunhan', '倒春寒', (u) => '3–4 月，接下来三天最高温降 ${u.delta(8)} 以上', WeatherTemp.cool, WeatherCond.cloudy),
  DexEntry('four_seasons', '一天过四季', (u) => '一天温差 ${u.delta(15)} 以上', WeatherTemp.mild, WeatherCond.cloudy),
  DexEntry('gale', '大风天', (_) => '风力 7 级以上', WeatherTemp.cool, WeatherCond.wind),
  DexEntry('fog', '大雾天', (_) => '起大雾的时候', WeatherTemp.cool, WeatherCond.fog),
  DexEntry('smog', '雾霾天', (_) => '中度以上的霾，或者空气质量指数 200 以上', WeatherTemp.cool, WeatherCond.smog),
  DexEntry('dust', '沙尘天', (_) => '扬沙、浮尘、沙尘暴', WeatherTemp.warm, WeatherCond.dust),
  DexEntry('blue_sky', '蓝天白云', (_) => '白天晴、空气优', WeatherTemp.mild, WeatherCond.sunny),
  DexEntry('perfect', '神仙天气', (u) => '体感 ${u.deg(18)}–${u.deg(26)}、空气好、风小、一整天不下雨', WeatherTemp.mild, WeatherCond.sunny),
];

DexEntry? dexEntry(String key) {
  for (final e in kDex) {
    if (e.key == key) return e;
  }
  return null;
}
