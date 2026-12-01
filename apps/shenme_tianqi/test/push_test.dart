import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shenme_tianqi/app.dart';
import 'package:shenme_tianqi/core/analytics.dart';
import 'package:shenme_tianqi/core/api_client.dart';
import 'package:shenme_tianqi/core/app_state.dart';
import 'package:shenme_tianqi/core/licenses.dart';
import 'package:shenme_tianqi/core/models.dart';
import 'package:shenme_tianqi/core/push_channel.dart';
import 'package:shenme_tianqi/core/push_target.dart';
import 'package:shenme_tianqi/features/care/care_page.dart';
import 'package:shenme_tianqi/features/care/group_page.dart';
import 'package:shenme_tianqi/features/home/home_page.dart';
import 'package:shenme_tianqi/features/privacy/privacy_page.dart';
import 'package:shenme_tianqi/features/settings/settings_page.dart';

/// 服务端：登记、删掉推送设备号记下来；推送设置、关心群、收到的提醒给空的
class PushApi extends WeatherApi {
  final registered = <(String, String)>[];
  final removed = <String>[];
  final updates = <Map<String, dynamic>>[];
  bool loggedOut = false;

  @override
  Future<void> registerPushDevice({required String platform, required String token, String? appVersion}) async =>
      registered.add((platform, token));

  @override
  Future<void> removePushDevice(String token) async => removed.add(token);

  @override
  Future<void> logout() async => loggedOut = true;

  @override
  Future<String> smsLogin(String phone, String code) async => 'token';

  @override
  Future<Map<String, dynamic>> me() async =>
      {'morning_push_on': true, 'morning_push_weekday': '07:30', 'morning_push_weekend': '09:00', 'alert_push_on': false};

  @override
  Future<void> updateSettings(Map<String, dynamic> settings) async => updates.add(settings);

  @override
  Future<List<City>> cities() async => const [];

  @override
  Future<List<GroupBrief>> groups() async => const [];

  @override
  Future<List<InboxItem>> inbox() async => const [];

  @override
  Future<GroupDetail> group(int id, {String? unit}) async => GroupDetail(
        id: id,
        name: '我们家',
        inviteCode: 'ABCD2345',
        isOwner: true,
        maxMembers: 8,
        members: const [Member(id: 1, nickname: '我', isMe: true, city: '北京')],
      );

  @override
  Future<WeatherData> weather(String locationId, {int? level, String? adm, String? unit}) =>
      Future.error(ApiException('测试里不查天气'));

  /// 匿名统计交上来的（打开 App 时会交一次）
  final analytics = <List<Map<String, Object>>>[];

  @override
  Future<void> sendAnalytics({required String installId, required String platform, required List<Map<String, Object>> days}) async =>
      analytics.add(days);

  @override
  Future<List<DexUnlock>> dex() async => const [];

  @override
  Future<List<DexUnlock>> syncDex(List<DexUnlock> items) async => items;
}

/// 假的原生推送插件：记下 Flutter 调了什么
class FakeNative {
  FakeNative({this.token = 'tok-1', this.permission = 'granted', this.pending});

  String? token;
  String permission;
  Map<String, String>? pending;
  final calls = <MethodCall>[];

  static const channel = MethodChannel('zwjsg/push');

  void install() {
    PushChannel.debugSupportedOverride = true;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return switch (call.method) {
        'register' => token,
        'permission' => permission,
        'ready' => pending,
        _ => null,
      };
    });
    addTearDown(() {
      PushChannel.debugSupportedOverride = null;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, null);
    });
  }

  Iterable<bool> get asks => calls.where((c) => c.method == 'register').map((c) => (c.arguments as Map)['ask'] as bool);

  /// 原生那边交过来一条点开的推送
  Future<void> tap(Map<String, String> data) async {
    await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.handlePlatformMessage(
      channel.name,
      const StandardMethodCodec().encodeMethodCall(MethodCall('tap', data)),
      (_) {},
    );
  }
}

const _cities = '[{"location_id":"101010100","name":"北京","is_home":true},'
    '{"location_id":"101280101","name":"广州","is_home":false}]';

Future<AppState> makeState({bool loggedIn = true, bool consented = true, PushApi? api}) async {
  SharedPreferences.setMockInitialValues({
    if (consented) 'privacy_version': AppState.privacyVersion,
    'onboarded': true,
    'cities': _cities,
    if (loggedIn) 'token': 't',
  });
  return AppState(await SharedPreferences.getInstance(), api: api ?? PushApi());
}

Future<AppState> pumpApp(WidgetTester tester, {PushApi? api}) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  final state = await makeState(api: api);
  await tester.pumpWidget(AppScope(state: state, child: ShenmeTianqiApp(state: state)));
  await tester.pumpAndSettle();
  return state;
}

void main() {
  group('点开推送去哪', () {
    test('早安播报、预警回首页翻到那个城市；家人的提醒去“收到的”；回执去那个群', () {
      expect(PushTarget.from({'type': 'morning', 'location_id': '101280101'}), const PushTarget('/', locationId: '101280101'));
      expect(PushTarget.from({'type': 'alert', 'location_id': '101280101'}), const PushTarget('/', locationId: '101280101'));
      expect(PushTarget.from({'type': 'alert'}), const PushTarget('/'));
      expect(PushTarget.from({'type': 'rain_soon', 'location_id': '101280101'}), const PushTarget('/', locationId: '101280101'));
      expect(PushTarget.from({'type': 'care_reminder', 'reminder_id': '3'}), const PushTarget('/care?tab=inbox'));
      expect(PushTarget.from({'type': 'care_ack', 'reminder_id': '3', 'care_group_id': '7'}), const PushTarget('/care/7'));
      expect(PushTarget.from({'type': 'care_ack'}), const PushTarget('/care'));
      expect(PushTarget.from({'type': 'nudge'}), isNull);
      expect(PushTarget.from({}), isNull);
    });

    test('后端推送里的每一种 type 都有地方去', () {
      final types = <String>{};
      for (final f in Directory('../../backends/shenme_tianqi_api/app').listSync(recursive: true).whereType<File>()) {
        if (!f.path.endsWith('.php')) continue;
        types.addAll(RegExp(r"'type' => '(\w+)'").allMatches(f.readAsStringSync()).map((m) => m[1]!));
      }
      expect(types, {'morning', 'alert', 'rain_soon', 'care_reminder', 'care_ack'});
      for (final t in types) {
        expect(PushTarget.from({'type': t}), isNotNull, reason: t);
      }
    });

    test('原生交过来的数据：去掉 aps，数字变成字符串', () {
      expect(
        PushChannel.tapData({
          'aps': {'alert': 'x'},
          'type': 'care_ack',
          'reminder_id': 42,
          'care_group_id': '7',
          'nested': {'a': 1},
        }),
        {'type': 'care_ack', 'reminder_id': '42', 'care_group_id': '7'},
      );
      expect(PushChannel.tapData(null), isEmpty);
    });
  });

  test('安卓的通知渠道和后端 PushChannels 一样', () {
    final php = File('../../backends/shenme_tianqi_api/app/Support/PushChannels.php').readAsStringSync();
    final kotlin = File('android/app/src/main/kotlin/com/zwjsg/shenme_tianqi/PushPlugin.kt').readAsStringSync();
    final backend = RegExp(r"const (\w+) = '(\w+)';").allMatches(php).map((m) => m[2]).toSet();
    final android = RegExp(r'const val CHANNEL_\w+ = "(\w+)"').allMatches(kotlin).map((m) => m[1]).toSet();
    expect(backend, {'morning', 'alert', 'care', 'rain'});
    expect(android, backend);
  });

  group('登记推送设备号', () {
    test('打开 App 时登录了的才登记（只登记一次），不弹授权框；退出登录先删掉', () async {
      final native = FakeNative()..install();
      final api = PushApi();
      final state = await makeState(api: api);

      await state.onOpen();
      await state.onOpen();
      expect(api.registered, [('android', 'tok-1')]);
      expect(native.asks, [false]);
      expect((await SharedPreferences.getInstance()).getString('push_token'), 'tok-1');

      await state.logout();
      expect(api.removed, ['tok-1']);
      expect(api.loggedOut, isTrue);
      expect((await SharedPreferences.getInstance()).getString('push_token'), isNull);
    });

    test('没登录、没同意隐私政策、没开通知时都不登记', () async {
      final native = FakeNative()..install();
      final api = PushApi();

      await (await makeState(loggedIn: false, api: api)).onOpen();
      await (await makeState(consented: false, api: api)).onOpen();
      expect(native.calls, isEmpty);

      native.token = null; // 没开通知：原生拿不到设备号
      await (await makeState(api: api)).onOpen();
      expect(api.registered, isEmpty);
    });

    test('登录以后已经开了通知的直接登记，不问', () async {
      final native = FakeNative()..install();
      final api = PushApi();
      final state = await makeState(loggedIn: false, api: api);

      await state.login('13800000000', '123456');
      await Future<void>.delayed(Duration.zero);
      expect(api.registered, [('android', 'tok-1')]);
      expect(native.asks, [false]);
    });

    test('设置里打开早安播报或预警推送时才问开不开通知', () async {
      final native = FakeNative()..install();
      final state = await makeState(api: PushApi());
      await state.loadPush();

      await state.updatePush(state.push!.copyWith(weekday: '08:00'));
      expect(native.asks, isEmpty);

      await state.updatePush(state.push!.copyWith(alertOn: true));
      await Future<void>.delayed(Duration.zero);
      expect(native.asks, [true]);
    });
  });

  group('点开推送打开对应的页面', () {
    testWidgets('冷启动时点的家人提醒：打开关心群的“收到的”', (tester) async {
      FakeNative(pending: {'type': 'care_reminder', 'reminder_id': '3'}).install();
      await pumpApp(tester);

      expect(find.byType(CarePage), findsOneWidget);
      expect(tester.widget<CarePage>(find.byType(CarePage)).initialTab, 1);
      // 返回回到首页
      expect(find.byType(HomePage, skipOffstage: false), findsOneWidget);
    });

    testWidgets('开着 App 时点了预警：回首页、翻到广州', (tester) async {
      final native = FakeNative()..install();
      final state = await pumpApp(tester);
      GoRouter.of(tester.element(find.byType(HomePage))).push('/settings');
      await tester.pumpAndSettle();
      expect(state.currentCity, 0);

      await native.tap({'type': 'alert', 'location_id': '101280101'});
      await tester.pumpAndSettle();

      expect(find.byType(SettingsPage, skipOffstage: false), findsNothing);
      expect(find.byType(HomePage), findsOneWidget);
      expect(state.currentCity, 1);
      expect(find.text('广州'), findsWidgets);
      // 点开推送记一次匿名统计（估早安推送的打开率）
      final days = jsonDecode((await SharedPreferences.getInstance()).getString(Analytics.kDays) ?? '{}') as Map;
      expect(days.values.map((d) => (d as Map)['push_opened'] ?? 0).fold<int>(0, (a, b) => a + (b as int)), 1);
    });

    testWidgets('“收到 ♥”回执：打开那个群', (tester) async {
      final native = FakeNative()..install();
      await pumpApp(tester);

      await native.tap({'type': 'care_ack', 'reminder_id': '3', 'care_group_id': '7'});
      await tester.pumpAndSettle();
      expect(tester.widget<GroupPage>(find.byType(GroupPage)).groupId, 7);
      expect(find.text('我们家'), findsWidgets);
    });
  });

  group('设置页：这台手机没开通知', () {
    Future<FakeNative> openPushSettings(WidgetTester tester, String permission) async {
      final native = FakeNative(permission: permission)..install();
      await pumpApp(tester);
      GoRouter.of(tester.element(find.byType(HomePage))).push('/settings');
      await tester.pumpAndSettle();
      return native;
    }

    testWidgets('还没问过：提示一句，点“打开通知”弹系统的授权框', (tester) async {
      final native = await openPushSettings(tester, 'not_determined');
      expect(find.textContaining('这台手机还没开通知'), findsOneWidget);

      native.permission = 'granted';
      await tester.tap(find.text('打开通知'));
      await tester.pumpAndSettle();
      expect(native.asks, contains(true));
      expect(find.textContaining('这台手机还没开通知'), findsNothing);
    });

    testWidgets('拒绝过：按钮去系统设置', (tester) async {
      final native = await openPushSettings(tester, 'denied');
      await tester.tap(find.text('去系统设置开'));
      await tester.pumpAndSettle();
      expect(native.calls.map((c) => c.method), contains('openSettings'));
      expect(native.asks, isNot(contains(true)));
    });

    testWidgets('开着通知时不提示', (tester) async {
      await openPushSettings(tester, 'granted');
      expect(find.textContaining('这台手机还没开通知'), findsNothing);
      expect(find.text('早安播报'), findsOneWidget);
    });
  });

  test('隐私政策写了推送设备号、阿里云移动推送 SDK 和最近打开日期', () {
    final text = PrivacyPage.sections.expand((s) => s.$2).join();
    expect(text, contains('推送设备号'));
    expect(text, contains('阿里云移动推送 SDK'));
    expect(text, contains('最近打开日期'));
    expect(text, isNot(contains('接入后')));
  });

  test('开源许可：安卓列阿里云移动推送 SDK，iOS 没有第三方推送 SDK', () async {
    final android = await AppLicenses.entries(TargetPlatform.android).toList();
    expect(android.single.packages, [AppLicenses.aliyunPush]);
    expect(android.single.paragraphs.map((p) => p.text).join(), contains('不是开源软件'));
    expect(await AppLicenses.entries(TargetPlatform.iOS).toList(), isEmpty);
  });
}
