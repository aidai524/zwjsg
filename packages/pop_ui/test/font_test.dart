import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pop_ui/pop_ui.dart';

void main() {
  test('界面里用到的字圆体都有（加了少见字要重跑 tool/subset_font.py），字体注册了两个字重', () {
    // 原字体本来就没有的（比如 ▾）由手机自带的字体顶上，不算
    final covered = {
      ...File('fonts/PopRound-chars.txt').readAsStringSync().runes,
      ...File('fonts/PopRound-fallback.txt').readAsStringSync().runes,
    };
    final missing = <String>{};
    for (final dir in ['../../apps/zaiwan_gou/lib', '../../apps/shenme_tianqi/lib', '../../packages']) {
      for (final f in Directory(dir).listSync(recursive: true).whereType<File>()) {
        if (!f.path.endsWith('.dart') || !f.path.contains('/lib/') || f.path.contains('/.dart_tool/')) continue;
        for (final r in f.readAsStringSync().runes) {
          if (r > 0x7F && !covered.contains(r)) missing.add(String.fromCharCode(r));
        }
      }
    }
    expect(missing, isEmpty, reason: '圆体里没有：${missing.join()}');

    final pubspec = File('pubspec.yaml').readAsStringSync();
    expect(pubspec, contains('fonts/PopRound-Regular.ttf'));
    expect(pubspec, contains('fonts/PopRound-Bold.ttf'));
    expect(Pop.font, 'packages/pop_ui/PopRound');
    expect(Pop.theme().textTheme.bodyMedium!.fontFamily, Pop.font);
    expect(PopText.title.fontFamily, Pop.font);
    // OFL：改过的字体不能用保留名
    expect(File('fonts/OFL.txt').readAsStringSync(), contains('Reserved Font Name'));
  });
}
