import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zwjsg_app/core/analytics.dart';
import 'package:zwjsg_app/core/api_client.dart';
import 'package:zwjsg_app/core/app_state.dart';
import 'package:zwjsg_app/core/push_channel.dart';

/// 记下交了什么统计、登记了什么推送设备
class StatsApi extends ApiClient {
  final sent = <({String installId, String platform, List<Map<String, Object>> days})>[];
  final deleted = <String>[];
  final pushDevices = <String>[];
  final removedDevices = <String>[];
  bool fail = false;

  @override
  Future<void> sendAnalytics({required String installId, required String platform, required List<Map<String, Object>> days}) async {
    if (fail) throw ApiException('网络不太行');
    sent.add((installId: installId, platform: platform, days: days));
  }

  @override
  Future<void> deleteAnalytics(String installId) async => deleted.add(installId);

  @override
  Future<void> registerPushDevice({required String platform, required String token, String? appVersion}) async =>
      pushDevices.add('$platform:$token:$appVersion');

  @override
  Future<void> removePushDevice(String token) async => removedDevices.add(token);

  @override
  Future<void> logout() async {}

  @override
  Future<Map<String, dynamic>> me() async => {'nickname': null};
}

void main() {
  test('统计的事件、手机上留几天和后端 AnalyticsController 一致；汪一下的通知渠道和后端、安卓一致', () {
    final php = File('../../backends/zaiwan_gou_api/app/Http/Controllers/Api/AnalyticsController.php').readAsStringSync();
    final events = RegExp(r'EVENTS = \[([^\]]*)\]').firstMatch(php)![1]!;
    expect(RegExp(r"'(\w+)'").allMatches(events).map((m) => m[1]).toSet(), Analytics.events);
    expect(RegExp(r'MAX_DAYS = (\d+)').firstMatch(php)![1], '${Analytics.keepDays}');

    final job = File('../../backends/zaiwan_gou_api/app/Jobs/SendNudgePush.php').readAsStringSync();
    final kotlin = File('android/app/src/main/kotlin/com/zwjsg/zwjsg_app/PushPlugin.kt').readAsStringSync();
    final channel = RegExp(r"channel: '(\w+)'").firstMatch(job)![1];
    expect(RegExp(r'CHANNEL_ID = "(\w+)"').firstMatch(kotlin)![1], channel);
  });

  TestWidgetsFlutterBinding.ensureInitialized();
  late DateTime now;

  Future<(Analytics, StatsApi, SharedPreferences)> make({bool consented = true, Map<String, Object> prefs = const {}}) async {
    SharedPreferences.setMockInitialValues(prefs);
    final p = await SharedPreferences.getInstance();
    final api = StatsApi();
    return (Analytics(p, api, consented: () => consented, platform: 'ios', now: () => now), api, p);
  }

  setUp(() => now = DateTime(2026, 11, 27, 9));

  group('匿名使用统计', () {
    test('同意隐私政策之前不记也不交', () async {
      final (a, api, p) = await make(consented: false);
      await a.record('card_shared');
      await a.recordOpen();
      await a.flush();
      expect(api.sent, isEmpty);
      expect(p.getString(Analytics.kDays), isNull);
      expect(p.getString(Analytics.kInstall), isNull);
    });

    test('按天记次数，一天只记一次打开；交上去以后过完的日子删掉，今天的留着', () async {
      final (a, api, p) = await make();
      await a.recordOpen();
      await a.recordOpen();
      await a.record('card_shared');
      await a.record('card_shared');
      now = DateTime(2026, 11, 28, 8);
      await a.recordOpen();
      await a.record('call_answered');
      await a.flush();

      expect(api.sent, hasLength(1));
      final s = api.sent.single;
      expect(s.platform, 'ios');
      expect(s.installId, matches(RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$')));
      expect(s.days, [
        {'date': '2026-11-27', 'events': {'open': 1, 'card_shared': 2}},
        {'date': '2026-11-28', 'events': {'open': 1, 'call_answered': 1}},
      ]);
      // 同一台手机一直是同一个安装号
      expect(a.installId, s.installId);

      await a.flush();
      expect(api.sent.last.days, [
        {'date': '2026-11-28', 'events': {'open': 1, 'call_answered': 1}},
      ]);
      expect(p.getString(Analytics.kDays), contains('2026-11-28'));
    });

    test('交不上就留着下次再交；只留最近 14 天', () async {
      final (a, api, _) = await make();
      api.fail = true;
      await a.recordOpen();
      now = DateTime(2026, 12, 20, 9);
      await a.recordOpen();
      await a.flush();
      api.fail = false;
      await a.flush();
      expect(api.sent.single.days.map((d) => d['date']), ['2026-12-20']);
    });

    test('关掉：删掉手机上记的、让后端删掉这台手机交过的；再打开换一个新的安装号', () async {
      final (a, api, p) = await make();
      await a.recordOpen();
      final id = a.installId;
      await a.setEnabled(false);
      expect(a.enabled, isFalse);
      expect(api.deleted, [id]);
      expect(p.getString(Analytics.kDays), isNull);
      await a.recordOpen();
      await a.flush();
      expect(api.sent, isEmpty);

      await a.setEnabled(true);
      await a.recordOpen();
      expect(a.installId, isNot(id));
    });
  });

  group('推送设备号和退出登录', () {
    const channel = MethodChannel('zwjsg/push');
    final asked = <bool>[];

    setUp(() {
      asked.clear();
      PushChannel.debugSupportedOverride = true;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
        asked.add((call.arguments as Map)['ask'] as bool);
        return 'device-token-1';
      });
    });

    tearDown(() {
      PushChannel.debugSupportedOverride = null;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, null);
    });

    test('登录了、同意了隐私政策才登记；退出登录时先删设备号，统计的安装号和关没关留着', () async {
      SharedPreferences.setMockInitialValues({'privacy_version': AppState.privacyVersion, 'onboarded': true});
      final api = StatsApi();
      final state = AppState(await SharedPreferences.getInstance(), api: api);

      // 没登录：不拿设备号
      await state.registerPush(ask: true);
      expect(asked, isEmpty);

      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('token', 't');
      final loggedIn = AppState(prefs, api: api);
      await loggedIn.registerPush(ask: true);
      expect(asked, [true]);
      // 电脑上跑测试时当成安卓
      expect(api.pushDevices, ['android:device-token-1:0.1.0']);

      await loggedIn.analytics.recordOpen();
      final installId = loggedIn.analytics.installId;
      await loggedIn.setAnalyticsEnabled(false);
      await loggedIn.setAnalyticsEnabled(true);
      await loggedIn.analytics.recordOpen();
      final newId = loggedIn.analytics.installId;
      expect(newId, isNot(installId));

      await loggedIn.logout();
      expect(api.removedDevices, ['device-token-1']);
      expect(loggedIn.isLoggedIn, isFalse);
      // 统计跟账号无关：退出登录以后还是同一台手机
      expect(loggedIn.analytics.installId, newId);
      expect(prefs.getString('push_token'), isNull);
    });

    test('打开 App：记一次打开、交统计；登录了的（一次）悄悄登记推送，不弹授权框', () async {
      SharedPreferences.setMockInitialValues({'privacy_version': AppState.privacyVersion, 'token': 't', 'onboarded': true});
      final api = StatsApi();
      final state = AppState(await SharedPreferences.getInstance(), api: api);
      await state.onForeground();
      await state.onForeground();
      await Future<void>.delayed(Duration.zero);
      expect(asked, [false]);
      expect(api.sent, isNotEmpty);
      expect(api.sent.first.days.single['events'], {'open': 1});
    });
  });
}
