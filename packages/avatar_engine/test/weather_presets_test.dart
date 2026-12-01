import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:avatar_engine/avatar_engine.dart';
import 'package:flutter_test/flutter_test.dart';

Future<Uint8List> pixels(Future<ui.Image> render) async {
  final image = await render;
  final bytes = (await image.toByteData())!.buffer.asUint8List();
  image.dispose();
  return bytes;
}

void main() {
  test('节气：24 个，名字认得回来', () {
    expect(SolarTerm.values, hasLength(24));
    for (final t in SolarTerm.values) {
      expect(SolarTerm.byName(t.name), t);
      expect(t.label, hasLength(2));
      expect(t.prop, isNotEmpty);
    }
    expect(SolarTerm.byName('qingming'), SolarTerm.qingming);
    expect(SolarTerm.byName('rainbow'), isNull);
    expect(SolarTerm.byName(null), isNull);
  });

  test('新加的三种天气名字和服务端一致', () {
    expect(weatherCondFromKey('hail'), WeatherCond.hail);
    expect(weatherCondFromKey('sleet'), WeatherCond.sleet);
    expect(weatherCondFromKey('fog'), WeatherCond.fog);
    expect(WeatherCond.values.map(weatherCondKey), containsAll(['hail', 'sleet', 'fog', 'light_rain', 'heavy_rain', 'serious']));
  });

  testWidgets('天气形象换一张脸就不一样；节气道具画得出来，严肃模式不拿', (tester) async {
    await tester.runAsync(() async {
      final faces = <String>{};
      for (final p in AvatarPreset.values) {
        faces.add(String.fromCharCodes(await pixels(renderWeatherAvatar(temp: WeatherTemp.mild, cond: WeatherCond.cloudy, preset: p, pixels: 120))));
      }
      expect(faces, hasLength(AvatarPreset.values.length));

      final plain = await pixels(renderWeatherAvatar(temp: WeatherTemp.mild, cond: WeatherCond.cloudy, pixels: 120));
      final props = <String>{};
      for (final t in SolarTerm.values) {
        final withProp = await pixels(renderWeatherAvatar(temp: WeatherTemp.mild, cond: WeatherCond.cloudy, solarTerm: t, pixels: 120));
        expect(withProp, isNot(plain), reason: t.name);
        props.add(String.fromCharCodes(withProp));
      }
      expect(props, hasLength(SolarTerm.values.length));

      final serious = await pixels(renderWeatherAvatar(temp: WeatherTemp.mild, cond: WeatherCond.serious, pixels: 120));
      final seriousWithTerm = await pixels(renderWeatherAvatar(temp: WeatherTemp.mild, cond: WeatherCond.serious, solarTerm: SolarTerm.dahan, pixels: 120));
      expect(seriousWithTerm, serious);
    });
  });
}
