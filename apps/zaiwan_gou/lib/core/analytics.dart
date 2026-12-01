import 'dart:convert';
import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

import 'api_client.dart';

/// 匿名使用统计（2026-11-27）：内测要看的结算卡分享率、次日 / 七日留存，在自己的后端记，不接第三方统计 SDK。
/// - 只记这几种事件的次数，按天：打开 App、做完引导、晒了结算卡、超时来电接了 / 拒了 / 学会狗叫放行了
/// - 不记 App 名称、使用时长、狗度，也不跟账号关联：用一个手机上随机生成的安装号区分手机，请求不带登录凭证
/// - 同意隐私政策以后才记、才交；“我的”里能关掉，关掉时把这台手机交过的都删掉
/// 事件的名字和后端 AnalyticsController::EVENTS 一致
class Analytics {
  Analytics(this._prefs, this._api, {required this.consented, required this.platform, DateTime Function()? now})
      : _now = now ?? DateTime.now;

  final SharedPreferences _prefs;
  final ApiClient _api;

  /// 同意了隐私政策没有
  final bool Function() consented;

  /// ios / android
  final String platform;
  final DateTime Function() _now;

  static const events = {'open', 'onboarded', 'card_shared', 'call_answered', 'call_declined', 'call_granted'};

  /// 最多留几天没交上去的（和后端一次最多收的天数一致）
  static const keepDays = 14;

  static const kInstall = 'analytics_install_id';
  static const kOff = 'analytics_off';
  static const kDays = 'analytics_days';

  /// 退出登录、注销时这几项留着：统计跟账号无关，换个账号还是同一台手机
  static const keys = {kInstall, kOff, kDays};

  bool get enabled => !(_prefs.getBool(kOff) ?? false);

  /// 这台手机的安装号（随机的 UUID）；第一次用时生成
  String get installId {
    final existing = _prefs.getString(kInstall);
    if (existing != null) return existing;
    final id = uuidV4(Random.secure());
    _prefs.setString(kInstall, id);
    return id;
  }

  /// 记一次。没同意隐私政策、关了统计时不记
  Future<void> record(String event) async {
    assert(events.contains(event), '后端不收 $event');
    if (!enabled || !consented() || !events.contains(event)) return;
    // 安卓的来电页是另一个 Flutter 引擎，也往这里记：先读一下最新的，免得把它记的盖掉
    await _prefs.reload();
    final days = _days();
    final today = _date(_now());
    final counts = days[today] ?? <String, int>{};
    counts[event] = (counts[event] ?? 0) + 1;
    days[today] = counts;
    await _save(days);
  }

  /// 一天里第一次打开记一次 open（回前台很频繁，不用每次都记）
  Future<void> recordOpen() async {
    if (!enabled || !consented()) return;
    await _prefs.reload();
    if ((_days()[_date(_now())]?['open'] ?? 0) > 0) return;
    await record('open');
  }

  /// 交给后端。交上去以后过完的日子从手机上删掉，今天的留着（今天还会再记）；交不上就下次再交
  Future<void> flush() async {
    if (!enabled || !consented()) return;
    await _prefs.reload();
    final days = _days();
    if (days.isEmpty) return;
    final payload = [
      for (final e in days.entries) {'date': e.key, 'events': e.value},
    ];
    try {
      await _api.sendAnalytics(installId: installId, platform: platform, days: payload);
    } on ApiException {
      return;
    }
    final today = _date(_now());
    await _save({for (final e in days.entries) if (e.key == today) e.key: e.value});
  }

  /// 打开 / 关掉。关掉时删掉手机上记的和后端存的；再打开换一个新的安装号
  Future<void> setEnabled(bool on) async {
    if (on == enabled) return;
    if (on) {
      await _prefs.remove(kOff);
      return;
    }
    await _prefs.setBool(kOff, true);
    final id = _prefs.getString(kInstall);
    await _prefs.remove(kDays);
    await _prefs.remove(kInstall);
    if (id == null) return;
    try {
      await _api.deleteAnalytics(id);
    } on ApiException {
      // 删不掉就算了：服务端存的是哈希，对不上人，400 天后自己清掉
    }
  }

  /// 手机上还没交的：日期 → 事件 → 次数，只留最近 [keepDays] 天
  Map<String, Map<String, int>> _days() {
    final raw = _prefs.getString(kDays);
    if (raw == null) return {};
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      final earliest = _date(_now().subtract(const Duration(days: keepDays - 1)));
      return {
        for (final e in map.entries)
          if (e.key.compareTo(earliest) >= 0)
            e.key: {for (final c in (e.value as Map).entries) c.key.toString(): (c.value as num).toInt()},
      };
    } on FormatException {
      return {};
    }
  }

  Future<void> _save(Map<String, Map<String, int>> days) =>
      days.isEmpty ? _prefs.remove(kDays) : _prefs.setString(kDays, jsonEncode(days));

  static String _date(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// 随机的 UUID（第 4 版）
  static String uuidV4(Random random) {
    final b = List<int>.generate(16, (_) => random.nextInt(256));
    b[6] = (b[6] & 0x0f) | 0x40;
    b[8] = (b[8] & 0x3f) | 0x80;
    final hex = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
  }
}
