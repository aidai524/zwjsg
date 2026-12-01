import 'dart:io';

import 'package:avatar_engine/avatar_engine.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pop_ui/pop_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shenme_tianqi/core/analytics.dart';
import 'package:shenme_tianqi/core/api_client.dart';
import 'package:shenme_tianqi/core/app_state.dart';
import 'package:shenme_tianqi/core/dex.dart';
import 'package:shenme_tianqi/core/location.dart';
import 'package:shenme_tianqi/core/models.dart';
import 'package:shenme_tianqi/core/scene.dart';
import 'package:shenme_tianqi/core/temp_unit.dart';
import 'package:shenme_tianqi/features/board/board_page.dart';
import 'package:shenme_tianqi/features/card/weather_card_page.dart';
import 'package:shenme_tianqi/features/dex/dex_page.dart';
import 'package:shenme_tianqi/features/quips/quip_submit_page.dart';

import 'weather_card_test.dart' show CardApi, FakeExporter, beijing, useTallPhone, weatherJson;

const _backend = '../../backends/shenme_tianqi_api';

/// config/weather.php 里 'key' => [ ... ] 这一段（按方括号配对）
String phpBlock(String src, String key) {
  final start = src.indexOf("'$key' => [");
  expect(start, isNot(-1), reason: key);
  var depth = 0;
  for (var i = src.indexOf('[', start); i < src.length; i++) {
    if (src[i] == '[') depth++;
    if (src[i] == ']' && --depth == 0) return src.substring(start, i + 1);
  }
  fail('$key 的方括号没配上');
}

/// 登录、定位、图鉴、榜单都用得到的假接口
class ExtrasApi extends WeatherApi {
  List<String> dexKeys = const ['first_snow'];
  final located = <(double, double)>[];
  Board board0 = const Board(date: '2026-12-01', stale: false, items: [], attributions: [], credit: '');

  @override
  Future<WeatherData> weather(String locationId, {int? level, String? adm, String? unit}) async {
    final j = Map<String, dynamic>.from(weatherJson());
    return WeatherData({...j, 'view': {...Map<String, dynamic>.from(j['view'] as Map), 'dex': dexKeys}});
  }

  @override
  Future<CityHit> locate(double lat, double lon) async {
    located.add((lat, lon));
    return const CityHit(locationId: '101280108', name: '海珠', adm: '广东省', adm2: '广州');
  }

  @override
  Future<List<DexUnlock>> syncDex(List<DexUnlock> items) async => items;

  @override
  Future<Board> board() async => board0;

  @override
  Future<void> logout() async {}
}

class FakeLocation implements LocationSource {
  FakeLocation([this.error]);
  final LocationException? error;

  @override
  Future<(double, double)> coarse() async {
    if (error != null) throw error!;
    return (23.1, 113.3);
  }
}

Future<AppState> newState({ExtrasApi? api, LocationSource? location, bool loggedIn = false, String? cities}) async {
  SharedPreferences.setMockInitialValues({
    'privacy_version': AppState.privacyVersion,
    'onboarded': true,
    'cities': cities ?? '[{"location_id":"101010100","name":"北京","is_home":true}]',
    if (loggedIn) 'token': 'test-token',
  });
  return AppState(await SharedPreferences.getInstance(), api: api ?? ExtrasApi(), location: location ?? FakeLocation());
}

Future<void> pumpPage(WidgetTester tester, AppState state, Widget page) async {
  useTallPhone(tester);
  await tester.pumpWidget(AppScope(state: state, child: MaterialApp(theme: Pop.theme(), home: page)));
  await tester.pumpAndSettle();
}

void main() {
  group('和服务端对一遍', () {
    final php = File('$_backend/config/weather.php').readAsStringSync();

    test('图鉴：key 和 config/weather.php 的 dex 一致，顺序也一样', () {
      final keys = RegExp(r"'(\w+)' => '[^']+'").allMatches(phpBlock(php, 'dex')).map((m) => m[1]).toList();
      expect(kDex.map((e) => e.key).toList(), keys);
    });

    test('节气：名字和 solar_terms 一致，每年 24 个', () {
      final block = phpBlock(php, 'solar_terms');
      for (final year in [2026, 2027, 2028, 2029, 2030]) {
        final line = RegExp('$year => \\[([^\\]]*)\\]').firstMatch(block)![1]!;
        final names = RegExp(r"'\d\d-\d\d' => '(\w+)'").allMatches(line).map((m) => m[1]!).toSet();
        expect(names, SolarTerm.values.map((t) => t.name).toSet(), reason: '$year');
      }
    });

    test('预设形象：名字和 avatar_presets 一致', () {
      final names = RegExp(r"'(\w+)'").allMatches(phpBlock(php, 'avatar_presets').split('=>').last).map((m) => m[1]).toList();
      expect(AvatarPreset.values.map((p) => p.name).toList(), names);
    });

    test('天气状态：icon_cond 里的每种 App 都认得，回南天、大风、严肃模式也认得', () {
      final conds = RegExp(r"'cond' => '(\w+)'").allMatches(phpBlock(php, 'icon_cond')).map((m) => m[1]!).toSet();
      final known = WeatherCond.values.map(weatherCondKey).toSet();
      expect(known.containsAll({...conds, 'wind', 'humid', 'serious'}), isTrue, reason: '$conds');
      for (final c in known) {
        expect(sceneColor(c, 'mild'), isNotNull);
      }
    });

    test('决策卡：首页的六张和 decisions 一致', () {
      final block = phpBlock(php, 'decisions');
      for (final k in decisionKeys) {
        expect(block.contains("'$k' => ["), isTrue, reason: k);
        expect(decisionTitles[k], isNotNull, reason: k);
        expect(decisionRule(k, TempUnit.celsius), isNotEmpty, reason: k);
      }
    });

    test('匿名统计：事件和天数和 AnalyticsController 一致', () {
      final src = File('$_backend/app/Http/Controllers/Api/AnalyticsController.php').readAsStringSync();
      final events = RegExp(r"'(\w+)'").allMatches(RegExp(r'EVENTS = \[([^\]]*)\]').firstMatch(src)![1]!).map((m) => m[1]).toSet();
      expect(Analytics.events, events);
      expect(Analytics.keepDays, int.parse(RegExp(r'MAX_DAYS = (\d+)').firstMatch(src)![1]!));
    });
  });

  group('定位', () {
    test('拿到大致位置问服务端是哪个区县', () async {
      final api = ExtrasApi();
      final state = await newState(api: api);
      final hit = await state.locateCity();
      expect(hit.name, '海珠');
      expect(api.located, [(23.1, 113.3)]);
    });

    test('没给权限：说原因，不问服务端', () async {
      final api = ExtrasApi();
      final state = await newState(api: api, location: FakeLocation(const LocationException('denied', '没给定位权限')));
      expect(state.locateCity, throwsA(isA<LocationException>()));
      expect(api.located, isEmpty);
    });

    test('坐标只留一位小数（约 10 公里）', () {
      expect(ChannelLocationSource.round1(23.1291), 23.1);
      expect(ChannelLocationSource.round1(113.2644), 113.3);
      expect(ChannelLocationSource.round1(-0.05), -0.1);
    });
  });

  group('天气图鉴', () {
    const cities = '[{"location_id":"101010100","name":"北京","is_home":true},'
        '{"location_id":"101280101","name":"广州"},'
        '{"location_id":"101020100","name":"上海","expires_at":"2099-01-01T00:00:00Z"}]';

    test('常驻城市、临时城市遇到才解锁；长期关注的别人的城市不算', () async {
      final api = ExtrasApi();
      final state = await newState(api: api, cities: cities);
      await state.loadWeather(state.cities[1]); // 广州：长期关注的，不算
      expect(state.dexUnlocks, isEmpty);

      await state.loadWeather(state.cities[0]); // 北京：常驻
      expect(state.dexUnlocks.keys, ['first_snow']);
      expect(state.dexUnlocks['first_snow']!.city, '北京');
      expect(state.freshDex, ['first_snow']);

      api.dexKeys = const ['first_snow', 'heat'];
      await state.loadWeather(state.cities[2], force: true); // 上海：临时城市，人在那儿
      expect(state.dexUnlocks['heat']!.city, '上海');
      expect(state.dexUnlocks['first_snow']!.city, '北京'); // 解锁过的不覆盖

      await state.dexCelebrated('first_snow');
      expect(state.freshDex, ['heat']);

      // 存在手机上，重开 App 还在
      final again = AppState(await SharedPreferences.getInstance(), api: api);
      expect(again.dexUnlocks.keys.toSet(), {'first_snow', 'heat'});
      expect(again.freshDex, ['heat']);
    });

    test('退出登录从手机上删掉（登录后存在服务端，再登录找回来）', () async {
      final state = await newState(loggedIn: true);
      await state.loadWeather(beijing);
      expect(state.dexUnlocks, isNotEmpty);
      await state.logout();
      expect(state.dexUnlocks, isEmpty);
      expect(state.freshDex, isEmpty);
    });

    test('每一项都有名字和解锁条件', () {
      for (final e in kDex) {
        expect(e.name, isNotEmpty);
        expect(e.how(TempUnit.celsius), isNotEmpty);
      }
      expect(dexEntry('heat')!.how(TempUnit.fahrenheit), contains('95°'));
    });
  });

  group('新页面', () {
    testWidgets('天气图鉴：解锁的写名字，没解锁的是 ？？？', (tester) async {
      final state = await newState();
      await state.loadWeather(beijing);
      await pumpPage(tester, state, const DexPage());
      expect(find.text('天气图鉴 1 / ${kDex.length}'), findsOneWidget);
      expect(find.text('第一场雪'), findsOneWidget);
      expect(find.text('？？？'), findsWidgets);
    });

    testWidgets('全国鬼天气榜：名次、城市、理由、鬼值，页尾原样显示来源', (tester) async {
      final api = ExtrasApi()
        ..board0 = const Board(
          date: '2026-12-01',
          stale: false,
          items: [
            BoardItem(rank: 1, locationId: '1', name: '哈尔滨', score: 62, reasons: ['一天温差 18°', '寒潮蓝色预警'], tempMax: -2, tempMin: -20, text: '晴', cond: 'sunny', outfit: 'freezing'),
          ],
          attributions: ['国家预警信息发布中心'],
          credit: '天气服务由和风天气驱动',
        );
      final state = await newState(api: api);
      await pumpPage(tester, state, const BoardPage());
      expect(find.text('哈尔滨'), findsOneWidget);
      expect(find.text('一天温差 18° · 寒潮蓝色预警'), findsOneWidget);
      expect(find.text('62'), findsOneWidget);
      expect(find.textContaining('国家预警信息发布中心'), findsOneWidget);
    });

    testWidgets('投稿吐槽：没登录先去登录', (tester) async {
      await pumpPage(tester, await newState(), const QuipSubmitPage());
      expect(find.text('去登录'), findsOneWidget);
    });

    testWidgets('晒卡：能切到异地对比和明信片', (tester) async {
      SharedPreferences.setMockInitialValues({
        'privacy_version': AppState.privacyVersion,
        'onboarded': true,
        'cities': '[{"location_id":"101010100","name":"北京","is_home":true},{"location_id":"101280101","name":"广州"}]',
      });
      final state = AppState(await SharedPreferences.getInstance(), api: CardApi());
      for (final c in state.cities) {
        await state.loadWeather(c);
      }
      useTallPhone(tester);
      await tester.pumpWidget(AppScope(
        state: state,
        child: MaterialApp(
          theme: Pop.theme(),
          home: WeatherCardPage(locationId: beijing.locationId, exporter: FakeExporter(), now: DateTime(2026, 11, 18, 9)),
        ),
      ));
      await tester.pumpAndSettle();

      await tester.tap(find.text('异地对比'));
      await tester.pumpAndSettle();
      expect(find.text('同一个我，两地天气'), findsOneWidget);
      expect(find.text('广州'), findsWidgets);
      expect(find.text('11 月 18 日 · 两地温差 0°'), findsOneWidget);

      await tester.tap(find.text('明信片'));
      await tester.pumpAndSettle();
      expect(find.text('来自北京'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '这边降温了');
      await tester.pumpAndSettle();
      expect(find.text('这边降温了'), findsWidgets);
    });
  });
}
