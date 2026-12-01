import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zwjsg_app/core/push_channel.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('汪一下推送带的数据（后端 SendNudgePush）点开后打开那个群', () {
    final job = File('../../backends/zaiwan_gou_api/app/Jobs/SendNudgePush.php').readAsStringSync();
    final data = RegExp(r"data: \['type' => '(\w+)', '(\w+)' =>").firstMatch(job)!;
    expect(PushChannel.routeFor({'type': data[1]!, data[2]!: '12'}), '/group/12');
  });

  test('点开推送打开哪一页：群号不对就打开群组列表，认不出来的只打开 App', () {
    expect(PushChannel.routeFor({'type': 'nudge', 'group_id': '3'}), '/group/3');
    expect(PushChannel.routeFor({'type': 'nudge', 'group_id': 'x'}), '/group');
    expect(PushChannel.routeFor({'type': 'nudge'}), '/group');
    expect(PushChannel.routeFor({'type': 'something_new'}), isNull);
    expect(PushChannel.routeFor({}), isNull);
  });

  test('原生交过来的数据统一成字符串：iOS 去掉 aps，数字变字符串', () {
    expect(
      PushChannel.tapData({
        'aps': {'alert': '汪！'},
        'type': 'nudge',
        'group_id': 12,
        'nested': [1, 2],
        'none': null,
      }),
      {'type': 'nudge', 'group_id': '12'},
    );
    // 安卓阿里云推送本来就全是字符串
    expect(PushChannel.tapData({'type': 'nudge', 'group_id': '12'}), {'type': 'nudge', 'group_id': '12'});
    expect(PushChannel.tapData(null), isEmpty);
    expect(PushChannel.tapData('oops'), isEmpty);
  });

  group('接点开的推送', () {
    const channel = MethodChannel('zwjsg/push');
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

    setUp(() => PushChannel.debugSupportedOverride = true);

    tearDown(() {
      PushChannel.debugSupportedOverride = null;
      messenger.setMockMethodCallHandler(channel, null);
    });

    /// 原生那边点开了一条推送（PushPlugin 往 Flutter 调 tap）
    Future<void> nativeTap(Map<String, Object> data) async {
      await messenger.handlePlatformMessage(
        channel.name,
        const StandardMethodCodec().encodeMethodCall(MethodCall('tap', data)),
        (_) {},
      );
    }

    test('冷启动时点的那条在 ready 时交过来，之后点一条交一条', () async {
      final calls = <String>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call.method);
        return call.method == 'ready' ? {'type': 'nudge', 'group_id': '7'} : null;
      });
      final taps = <Map<String, String>>[];
      await PushChannel.listen(taps.add);
      expect(calls, ['ready']);
      expect(taps, [
        {'type': 'nudge', 'group_id': '7'},
      ]);

      await nativeTap({'type': 'nudge', 'group_id': 9});
      expect(taps.last, {'type': 'nudge', 'group_id': '9'});
      expect(taps, hasLength(2));
    });

    test('没有冷启动那条就什么都不交；原生插件不在也不出错', () async {
      messenger.setMockMethodCallHandler(channel, (call) async => null);
      final taps = <Map<String, String>>[];
      await PushChannel.listen(taps.add);
      expect(taps, isEmpty);

      messenger.setMockMethodCallHandler(channel, null);
      await PushChannel.listen(taps.add);
      expect(taps, isEmpty);
    });

    test('电脑上（不是手机）不接', () async {
      PushChannel.debugSupportedOverride = false;
      final calls = <String>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call.method);
        return null;
      });
      await PushChannel.listen((_) {});
      expect(calls, isEmpty);
    });
  });
}
