import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'package:pop_ui/pop_ui.dart';

import 'avatar_preset.dart';
import 'photo_sticker.dart';
import 'solar_term.dart';
import 'widget_images.dart';

/// 衣服档（按体感温度），和后端 config/weather.php 的 outfit_bands 一致。
enum WeatherTemp { hot, warm, mild, cool, cold, freezing }

/// 天气状态（形象叠加层），和后端 WeatherInterpreter::cond（config/weather.php 的 icon_cond）一致。
/// 2026-12-01 多了冰雹、雨夹雪、雾（原来雾和霾都算雾霾）
enum WeatherCond { sunny, cloudy, lightRain, heavyRain, thunder, snow, wind, smog, dust, humid, hail, sleet, fog, serious }

WeatherTemp weatherTempFromKey(String? key) => switch (key) {
      'hot' => WeatherTemp.hot,
      'mild' => WeatherTemp.mild,
      'cool' => WeatherTemp.cool,
      'cold' => WeatherTemp.cold,
      'freezing' => WeatherTemp.freezing,
      _ => WeatherTemp.warm,
    };

WeatherCond weatherCondFromKey(String? key) => switch (key) {
      'cloudy' => WeatherCond.cloudy,
      'light_rain' => WeatherCond.lightRain,
      'heavy_rain' => WeatherCond.heavyRain,
      'thunder' => WeatherCond.thunder,
      'snow' => WeatherCond.snow,
      'wind' => WeatherCond.wind,
      'smog' => WeatherCond.smog,
      'dust' => WeatherCond.dust,
      'humid' => WeatherCond.humid,
      'hail' => WeatherCond.hail,
      'sleet' => WeatherCond.sleet,
      'fog' => WeatherCond.fog,
      'serious' => WeatherCond.serious,
      _ => WeatherCond.sunny,
    };

/// 天气形象画法的版本：改了画法（包括换成美术素材）就加 1，
/// 桌面小组件用的形象图是 App 预先画好存在手机上的，版本变了才会重画。
/// 2：2026-12-01 默认形象改成和“再玩我是狗”同一个 Q 版人（能挑 7 张预设脸），多了冰雹、雨夹雪、雾
const weatherAvatarArtVersion = 2;

/// 服务端的衣服档名字（outfit_bands 的 key），和 [weatherTempFromKey] 互逆
String weatherTempKey(WeatherTemp t) => t.name;

/// 服务端的天气状态名字（WeatherInterpreter::cond），和 [weatherCondFromKey] 互逆
String weatherCondKey(WeatherCond c) => switch (c) {
      WeatherCond.lightRain => 'light_rain',
      WeatherCond.heavyRain => 'heavy_rain',
      _ => c.name,
    };

/// 不经过 Widget 树，把天气形象直接画成 [pixels] x [pixels] 的图片（背景透明）。
/// 给桌面小组件用：小组件跑不了 Flutter，App 预先画好每种天气下的样子，小组件按服务端给的衣服档和天气状态挑一张。
/// [sticker] 不为空时画照片形象（和 [PhotoWeatherAvatar] 一样），否则画默认形象（和 [WeatherAvatar] 一样，脸是 [preset]）。
/// 返回的图片用完要 dispose。
Future<ui.Image> renderWeatherAvatar({
  required WeatherTemp temp,
  required WeatherCond cond,
  ui.Image? sticker,
  int pixels = 360,
  AvatarPreset preset = AvatarPreset.fallback,
  SolarTerm? solarTerm,
}) =>
    paintToImage(
      sticker == null
          ? _WeatherAvatarPainter(temp, cond, solarTerm, preset)
          : _PhotoWeatherPainter(sticker, temp, cond, solarTerm),
      pixels,
    );

const _condNames = {
  WeatherCond.sunny: '晴',
  WeatherCond.cloudy: '多云',
  WeatherCond.lightRain: '小雨',
  WeatherCond.heavyRain: '大雨',
  WeatherCond.thunder: '雷阵雨',
  WeatherCond.snow: '雪',
  WeatherCond.wind: '大风',
  WeatherCond.smog: '雾霾',
  WeatherCond.dust: '沙尘',
  WeatherCond.humid: '回南天',
  WeatherCond.hail: '冰雹',
  WeatherCond.sleet: '雨夹雪',
  WeatherCond.fog: '雾',
  WeatherCond.serious: '预警中',
};

/// “什么鬼天气”的卡通形象：和“再玩我是狗”同一个 Q 版人（脸是挑的那张预设形象 [preset]），
/// 衣服按体感温度换，表情和道具按天气叠加；节气那天手里拿着节气的小东西（[solarTerm]，严肃模式不拿）。
/// 代码画的（2026-11-27 定：代码画的矢量图就是正式美术），以后请美术重画再按图层换。
class WeatherAvatar extends StatelessWidget {
  const WeatherAvatar({
    super.key,
    required this.temp,
    required this.cond,
    this.size = 220,
    this.preset = AvatarPreset.fallback,
    this.solarTerm,
  });

  final WeatherTemp temp;
  final WeatherCond cond;
  final double size;
  final AvatarPreset preset;
  final SolarTerm? solarTerm;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '天气形象：${_condNames[cond]}${solarTerm == null || cond == WeatherCond.serious ? '' : '，手里拿着${solarTerm!.prop}'}',
      image: true,
      child: SizedBox.square(
        dimension: size,
        child: CustomPaint(painter: _WeatherAvatarPainter(temp, cond, solarTerm, preset)),
      ),
    );
  }
}

const _gray = Color(0xFF9CA3AF);
const _rainBlue = Color(0xFF2F6BFF);
const _drop = Color(0xFF6FB7FF);
const _frost = Color(0xFF9FD3FF);
const _blush = Color(0xFFFF8FA8);
const _dust = Color(0xFFA8814A);
const _red = Color(0xFFE5484D);
const _ice = Color(0xFFE3F4FF);

/// 两种天气形象共用的画法：画笔工具、背景层（雾霾、雾、太阳、小云）、前景天气层（雨云、雪花、冰雹、风、雾……）和严肃模式的伞
abstract class _WeatherLayers extends CustomPainter {
  _WeatherLayers(this.t, this.c, this.term);

  final WeatherTemp t;
  final WeatherCond c;

  /// 节气道具；严肃模式不拿
  final SolarTerm? term;

  late Canvas _c;

  bool get _serious => c == WeatherCond.serious;

  SolarTerm? get _termShown => _serious ? null : term;

  // ---- 画笔工具 ----

  Paint _fill(Color color, [double opacity = 1]) => Paint()
    ..color = color.withAlpha((opacity * 255).round())
    ..style = PaintingStyle.fill
    ..isAntiAlias = true;

  Paint _stroke(double w, [Color color = Pop.ink, double opacity = 1]) => Paint()
    ..color = color.withAlpha((opacity * 255).round())
    ..style = PaintingStyle.stroke
    ..strokeWidth = w
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..isAntiAlias = true;

  void _path(String d, {Color? fill, double? stroke, Color strokeColor = Pop.ink, double opacity = 1}) {
    final p = _svgPath(d);
    if (fill != null) _c.drawPath(p, _fill(fill, opacity));
    if (stroke != null) _c.drawPath(p, _stroke(stroke, strokeColor, opacity));
  }

  void _circle(double x, double y, double r, {Color? fill, double? stroke, double opacity = 1}) {
    if (fill != null) _c.drawCircle(Offset(x, y), r, _fill(fill, opacity));
    if (stroke != null) _c.drawCircle(Offset(x, y), r, _stroke(stroke, Pop.ink, opacity));
  }

  void _rrect(double x, double y, double w, double h, double r, {Color? fill, double? stroke, double opacity = 1}) {
    final rr = RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), Radius.circular(r));
    if (fill != null) _c.drawRRect(rr, _fill(fill, opacity));
    if (stroke != null) _c.drawRRect(rr, _stroke(stroke, Pop.ink, opacity));
  }

  /// 背景：雾霾团、雾团、太阳、多云的小云
  void _background() {
    if (c == WeatherCond.smog) {
      _circle(40, 70, 34, fill: _gray, opacity: .35);
      _circle(164, 120, 40, fill: _gray, opacity: .35);
      _circle(150, 40, 26, fill: _gray, opacity: .3);
    }
    if (c == WeatherCond.fog) {
      _circle(40, 84, 36, fill: Colors.white, opacity: .6);
      _circle(166, 112, 40, fill: Colors.white, opacity: .6);
      _circle(156, 36, 24, fill: Colors.white, opacity: .5);
    }
    final sun = c == WeatherCond.sunny || (t == WeatherTemp.hot && (c == WeatherCond.cloudy || c == WeatherCond.wind));
    if (sun) {
      _path('M168 6 V12 M168 48 V54 M144 30 H150 M186 30 H192 M151 13 L155 17 M181 43 L185 47 M151 47 L155 43 M181 17 L185 13', stroke: 3);
      _circle(168, 30, 13, fill: Pop.yellow, stroke: 3);
    }
    if (c == WeatherCond.cloudy) {
      _path('M18 40 Q16 28 28 28 Q32 18 44 21 Q56 15 61 28 Q72 28 70 40 Q70 44 64 44 H24 Q18 44 18 40 Z', fill: Colors.white, stroke: 3);
    }
  }

  /// 大风时人整体被吹歪 8°
  void _windTilt(Canvas canvas) {
    if (c != WeatherCond.wind) return;
    canvas.translate(100, 150);
    canvas.rotate(8 * math.pi / 180);
    canvas.translate(-100, -150);
  }

  /// 严肃模式：举着伞（画在人后面，伞柄被头挡住，看起来是举在头顶）
  void _umbrella() {
    _path('M100 40 V150 Q100 160 92 158', stroke: 4);
    _path('M36 46 Q100 -14 164 46 Q148 38 132 46 Q116 38 100 46 Q84 38 68 46 Q52 38 36 46 Z', fill: _rainBlue, stroke: 3);
  }

  /// 前景天气：雨云和雨丝、闪电、冰雹、雪花、雨夹雪、沙尘、风线，雾挡在最前面
  void _foreground() {
    final clouded = const {WeatherCond.lightRain, WeatherCond.heavyRain, WeatherCond.thunder, WeatherCond.hail, WeatherCond.sleet};
    if (clouded.contains(c)) {
      final cloudFill = switch (c) {
        WeatherCond.lightRain => Colors.white,
        WeatherCond.thunder || WeatherCond.hail => const Color(0xFF4B5160),
        _ => const Color(0xFF8A93A3),
      };
      _path('M62 40 Q60 22 78 22 Q84 8 102 12 Q118 4 128 20 Q144 20 142 38 Q142 46 132 46 H70 Q62 46 62 40 Z', fill: cloudFill, stroke: 3);
    }
    if (c == WeatherCond.lightRain || c == WeatherCond.heavyRain || c == WeatherCond.thunder || c == WeatherCond.sleet) {
      _path('M80 54 L76 64 M100 54 L96 64 M120 54 L116 64', stroke: 4, strokeColor: _rainBlue);
    }
    if (c == WeatherCond.heavyRain) {
      _path('M30 70 L24 84 M170 80 L164 94 M24 120 L18 134 M178 130 L172 144 M40 160 L34 174 M166 170 L160 184 M150 56 L144 70 M48 50 L42 64',
          stroke: 3.5, strokeColor: _rainBlue);
    }
    if (c == WeatherCond.thunder) {
      _path('M112 46 L98 72 L110 72 L100 94 L126 64 L114 64 L122 46 Z', fill: Pop.yellow, stroke: 2.5);
      _circle(56, 24, 8, fill: _gray, opacity: .7);
      _circle(44, 34, 6, fill: _gray, opacity: .6);
    }
    if (c == WeatherCond.hail) {
      for (final f in const [[82.0, 58.0, 5.0], [104.0, 66.0, 5.5], [124.0, 56.0, 4.5], [34.0, 92.0, 5.0], [170.0, 86.0, 5.5], [24.0, 136.0, 4.5], [178.0, 146.0, 5.0], [154.0, 54.0, 4.0]]) {
        _circle(f[0], f[1], f[2], fill: _ice, stroke: 2.2);
      }
    }
    if (c == WeatherCond.sleet) {
      for (final f in const [[30.0, 70.0, 4.5], [172.0, 82.0, 4.5], [26.0, 128.0, 4.0], [180.0, 132.0, 4.0], [150.0, 56.0, 3.5]]) {
        _circle(f[0], f[1], f[2], fill: Colors.white, stroke: 1.5);
      }
      _path('M44 100 L40 110 M162 104 L158 114 M36 160 L32 170 M174 160 L170 170', stroke: 3, strokeColor: _rainBlue);
    }
    if (c == WeatherCond.snow) {
      for (final f in const [[30.0, 40.0, 5.0], [170.0, 56.0, 6.0], [20.0, 110.0, 4.0], [182.0, 120.0, 5.0], [160.0, 18.0, 4.0], [44.0, 160.0, 4.0]]) {
        _circle(f[0], f[1], f[2], fill: Colors.white, stroke: 1.5);
      }
    }
    if (c == WeatherCond.dust) {
      for (final d in const [[30.0, 50.0, 3.0], [50.0, 30.0, 2.5], [160.0, 40.0, 3.0], [176.0, 90.0, 2.5], [22.0, 130.0, 3.0], [170.0, 150.0, 3.0], [88.0, 80.0, 2.0], [118.0, 118.0, 2.0], [74.0, 124.0, 2.0]]) {
        _circle(d[0], d[1], d[2], fill: _dust);
      }
    }
    if (c == WeatherCond.wind) {
      _path('M8 72 H38 Q46 72 44 64 M2 116 H40 M12 160 H44 Q52 160 50 168', stroke: 4);
    }
    if (c == WeatherCond.fog) {
      // 一条条白雾挡在前面（左下角留空：桌面小组件按透明角落对齐）
      _rrect(10, 96, 112, 20, 10, fill: Colors.white, opacity: .5);
      _rrect(78, 134, 112, 20, 10, fill: Colors.white, opacity: .5);
      _rrect(22, 166, 96, 18, 9, fill: Colors.white, opacity: .45);
    }
  }

  @override
  bool shouldRepaint(covariant _WeatherLayers old) => old.t != t || old.c != c || old.term != term;
}

/// 默认形象：和“再玩我是狗”做人时（阶段 0）同一套画法和坐标（200 的画布，头是 140x128 的团子脸），
/// 整个人缩到 0.86、底边对齐，头顶上留出画雨云、伞、太阳的地方
class _WeatherAvatarPainter extends _WeatherLayers {
  _WeatherAvatarPainter(super.t, super.c, super.term, this.preset);

  final AvatarPreset preset;

  static const _scale = 0.86;
  static const _outline = 5.0;
  static const _blushLine = Color(0xFFF06A8C);
  static const _mouthRed = Color(0xFFB5304A);
  static const _tongue = Color(0xFFFF6F8E);
  static const _soot = Color(0xFF5C5C66);

  void _shape(Canvas canvas, Path path, Color fill, {double outline = _outline}) {
    canvas.drawPath(path, _fill(fill));
    canvas.drawPath(path, _stroke(outline));
  }

  void _oval(Canvas canvas, Offset center, double rx, double ry, Paint p, {double rotateDeg = 0}) {
    canvas.save();
    canvas.translate(center.dx, center.dy);
    if (rotateDeg != 0) canvas.rotate(rotateDeg * math.pi / 180);
    canvas.drawOval(Rect.fromCenter(center: Offset.zero, width: rx * 2, height: ry * 2), p);
    canvas.restore();
  }

  /// 水滴：尖朝上，[s] 是底下圆的半径
  void _teardrop(Canvas canvas, Offset p, double s, Color fill) {
    final drop = Path()
      ..moveTo(p.dx, p.dy - 1.7 * s)
      ..quadraticBezierTo(p.dx + 1.2 * s, p.dy - 0.2 * s, p.dx + s, p.dy + 0.3 * s)
      ..arcToPoint(Offset(p.dx - s, p.dy + 0.3 * s), radius: Radius.circular(s))
      ..quadraticBezierTo(p.dx - 1.2 * s, p.dy - 0.2 * s, p.dx, p.dy - 1.7 * s)
      ..close();
    canvas.drawPath(drop, _fill(fill));
    canvas.drawPath(drop, _stroke(3));
  }

  @override
  void paint(Canvas canvas, Size size) {
    _c = canvas;
    canvas.clipRect(Offset.zero & size);
    canvas.scale(size.width / 200, size.height / 200);

    _background();
    if (_serious) _umbrella();

    canvas.save();
    _windTilt(canvas);
    canvas.translate(100, 200);
    canvas.scale(_scale);
    canvas.translate(-100, -200);
    _person(canvas);
    canvas.restore();

    _foreground();
  }

  void _person(Canvas canvas) {
    final serious = _serious;
    final hot = t == WeatherTemp.hot;
    final cold = t == WeatherTemp.cold || t == WeatherTemp.freezing;
    final freezing = t == WeatherTemp.freezing;
    // 热得脸发红
    final skin = hot && !serious ? Color.lerp(preset.skin, const Color(0xFFFF7A59), 0.22)! : preset.skin;

    PresetArt.backHair(canvas, preset);
    // 雷阵雨：头发一根根炸起来（画在头后面）
    if (c == WeatherCond.thunder && !freezing) _frizz(canvas);

    _clothes(canvas, skin, cold && !freezing);

    final head = Path()..addOval(Rect.fromCenter(center: const Offset(100, 98), width: 140, height: 128));
    _shape(canvas, head, skin);

    PresetArt.frontHair(canvas, preset);
    if (freezing) {
      PresetArt.mark(canvas, preset, 0, capped: true);
      _knitHat(canvas);
    } else {
      if (c == WeatherCond.snow) _snowCap(canvas);
      PresetArt.mark(canvas, preset, 0);
    }
    if (c == WeatherCond.wind) _blownHair(canvas);
    if (c == WeatherCond.hail) _bump(canvas, skin);

    // 腮红：严肃模式、戴口罩不画；冷的时候更红；雷劈的换成两道黑印
    if (!serious && c != WeatherCond.smog) {
      if (c == WeatherCond.thunder) {
        for (final cx in const [56.0, 144.0]) {
          _oval(canvas, Offset(cx, 132), 13, 7, _fill(_soot, .75), rotateDeg: cx < 100 ? -12 : 12);
        }
      } else {
        final strong = cold || c == WeatherCond.sleet || c == WeatherCond.snow;
        for (final cx in const [54.0, 146.0]) {
          _oval(canvas, Offset(cx, 134), strong ? 14 : 12, strong ? 8 : 7, _fill(strong ? const Color(0xFFFF6F8E) : _blush, .9));
          for (var i = 0; i < 3; i++) {
            final x = cx - 7 + i * 6;
            canvas.drawLine(Offset(x, 137), Offset(x + 4, 131), _stroke(2, _blushLine));
          }
        }
      }
    }

    PresetArt.brows(canvas, preset, 0);
    if (freezing) {
      // 眉毛结霜
      for (final x in const [74.0, 126.0]) {
        canvas.drawPath(
          Path()
            ..moveTo(x - 13, 94)
            ..quadraticBezierTo(x, 85, x + 13, 94),
          _stroke(7, _frost),
        );
      }
    }
    _eyes(canvas);
    _mouth(canvas);
    _faceExtras(canvas, skin);
    if (freezing) _scarf(canvas, high: true);
    _hands(canvas, skin);
  }

  /// 衣服：按体感温度。冷（不是冻成狗）的围巾围在脖子上，被头挡住一半
  void _clothes(Canvas canvas, Color skin, bool scarfBehind) {
    final body = Path()
      ..moveTo(38, 208)
      ..cubicTo(38, 174, 64, 160, 100, 160)
      ..cubicTo(136, 160, 162, 174, 162, 208)
      ..close();
    final neck = Path()
      ..moveTo(82, 162)
      ..quadraticBezierTo(100, 174, 118, 162);
    switch (t) {
      case WeatherTemp.hot:
        // 背心：露着肩膀
        _shape(canvas, body, skin);
        final vest = Path()
          ..moveTo(58, 208)
          ..lineTo(62, 178)
          ..quadraticBezierTo(64, 166, 72, 164)
          ..lineTo(78, 164)
          ..quadraticBezierTo(100, 188, 122, 164)
          ..lineTo(128, 164)
          ..quadraticBezierTo(136, 166, 138, 178)
          ..lineTo(142, 208)
          ..close();
        _shape(canvas, vest, Pop.white);
      case WeatherTemp.warm:
        // 短袖：亮黄 T 恤，两道袖口
        _shape(canvas, body, Pop.yellow);
        canvas.drawPath(neck, _stroke(3.5));
        for (final s in const [-1.0, 1.0]) {
          canvas.drawLine(Offset(100 + s * 44, 176), Offset(100 + s * 54, 192), _stroke(3.5));
        }
      case WeatherTemp.mild:
        // 长袖 T 恤
        _shape(canvas, body, const Color(0xFF8EC5FF));
        canvas.drawPath(neck, _stroke(3.5));
      case WeatherTemp.cool:
        // 外套：拉链、翻领、两个口袋
        _shape(canvas, body, const Color(0xFF4A6FA5));
        canvas.drawLine(const Offset(100, 168), const Offset(100, 208), _stroke(3.5));
        for (final s in const [-1.0, 1.0]) {
          final lapel = Path()
            ..moveTo(100, 162)
            ..lineTo(100 + s * 18, 163)
            ..lineTo(100 + s * 7, 182)
            ..close();
          _shape(canvas, lapel, const Color(0xFF6E8FC4), outline: 3.5);
          canvas.drawLine(Offset(100 + s * 22, 194), Offset(100 + s * 38, 194), _stroke(3.5));
        }
      case WeatherTemp.cold || WeatherTemp.freezing:
        // 羽绒服：红色，一道道缝线，拉链
        _shape(canvas, body, _red);
        for (final y in const [184.0, 198.0]) {
          canvas.drawPath(
            Path()
              ..moveTo(46, y)
              ..quadraticBezierTo(100, y - 8, 154, y),
            _stroke(3, Pop.ink, .5),
          );
        }
        canvas.drawLine(const Offset(100, 168), const Offset(100, 208), _stroke(3.5));
        if (scarfBehind) _scarf(canvas, high: false);
    }
  }

  /// 黄围巾；[high]（冻成狗）围到下巴，画在脸前面
  void _scarf(Canvas canvas, {required bool high}) {
    final top = high ? 150.0 : 154.0;
    final band = RRect.fromRectAndRadius(Rect.fromLTWH(60, top, 80, 20), const Radius.circular(10));
    canvas.drawRRect(band, _fill(Pop.yellow));
    canvas.drawRRect(band, _stroke(4.5));
    final tail = RRect.fromRectAndRadius(Rect.fromLTWH(114, top + 12, 14, 30), const Radius.circular(5));
    canvas.drawRRect(tail, _fill(Pop.yellow));
    canvas.drawRRect(tail, _stroke(4));
    for (final y in [top + 30, top + 36]) {
      canvas.drawLine(Offset(117, y), Offset(125, y), _stroke(2.2));
    }
  }

  /// 冻成狗：红毛线帽，白帽边，头顶一个毛球
  void _knitHat(Canvas canvas) {
    final hat = Path()
      ..moveTo(32, 86)
      ..quadraticBezierTo(34, 20, 100, 18)
      ..quadraticBezierTo(166, 20, 168, 86)
      ..close();
    _shape(canvas, hat, _red);
    for (final x in const [70.0, 100.0, 130.0]) {
      canvas.drawLine(Offset(x, 30), Offset(x, 72), _stroke(3, Pop.ink, .35));
    }
    final band = RRect.fromRectAndRadius(const Rect.fromLTWH(26, 70, 148, 22), const Radius.circular(11));
    canvas.drawRRect(band, _fill(Pop.white));
    canvas.drawRRect(band, _stroke(_outline));
    canvas.drawCircle(const Offset(100, 16), 13, _fill(Pop.white));
    canvas.drawCircle(const Offset(100, 16), 13, _stroke(_outline));
  }

  /// 下雪：头顶堆了一层雪，像个雪人头
  void _snowCap(Canvas canvas) {
    final cap = Path()
      ..moveTo(34, 74)
      ..quadraticBezierTo(34, 42, 60, 38)
      ..quadraticBezierTo(70, 18, 96, 24)
      ..quadraticBezierTo(120, 10, 138, 30)
      ..quadraticBezierTo(166, 36, 166, 74)
      ..quadraticBezierTo(100, 56, 34, 74)
      ..close();
    _shape(canvas, cap, Pop.white);
    canvas.drawArc(const Rect.fromLTWH(54, 30, 40, 26), math.pi * 1.1, math.pi * 0.35, false, _stroke(3, _frost));
  }

  /// 雷阵雨：头顶一圈尖尖的头发（发色）
  void _frizz(Canvas canvas) {
    final path = Path();
    const n = 9;
    for (var i = 0; i <= n * 2; i++) {
      final a = math.pi * (1.05 + 0.9 * i / (n * 2));
      final r = i.isEven ? 66.0 : 92.0;
      final p = Offset(100 + math.cos(a) * r * 1.08, 100 + math.sin(a) * r);
      i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    }
    path.close();
    _shape(canvas, path, preset.hair == Pop.ink ? const Color(0xFF2A2A30) : preset.hair);
  }

  /// 大风：几缕头发被吹到右边（发色）
  void _blownHair(Canvas canvas) {
    final strands = Path()
      ..moveTo(150, 62)
      ..quadraticBezierTo(176, 48, 198, 58)
      ..moveTo(158, 80)
      ..quadraticBezierTo(182, 74, 198, 88)
      ..moveTo(140, 48)
      ..quadraticBezierTo(164, 30, 190, 36);
    canvas.drawPath(strands, _stroke(11));
    canvas.drawPath(strands, _stroke(6, preset.hair == Pop.ink ? const Color(0xFF3A3A44) : preset.hair));
  }

  /// 冰雹：头上被砸了个包，冒几颗星星
  void _bump(Canvas canvas, Color skin) {
    if (t == WeatherTemp.freezing) return; // 戴着帽子，砸不着
    canvas.drawCircle(const Offset(132, 36), 12, _fill(Color.lerp(skin, _red, 0.25)!));
    canvas.drawCircle(const Offset(132, 36), 12, _stroke(4));
    canvas.drawArc(Rect.fromCircle(center: const Offset(132, 36), radius: 6), math.pi * 1.1, math.pi * 0.5, false, _stroke(2.5, Pop.white));
    for (final (o, r) in const [(Offset(156, 22), 6.0), (Offset(112, 12), 5.0), (Offset(160, 46), 4.0)]) {
      final star = Path();
      for (var i = 0; i < 8; i++) {
        final a = -math.pi / 2 + i * math.pi / 4;
        final rr = i.isEven ? r : r * 0.4;
        final p = o + Offset(math.cos(a) * rr, math.sin(a) * rr);
        i == 0 ? star.moveTo(p.dx, p.dy) : star.lineTo(p.dx, p.dy);
      }
      star.close();
      canvas.drawPath(star, _fill(Pop.yellow));
      canvas.drawPath(star, _stroke(2));
    }
  }

  void _eyes(Canvas canvas) {
    final ink = Pop.ink;
    switch (c) {
      case WeatherCond.sunny:
        // 墨镜
        for (final x in const [74.0, 126.0]) {
          final lens = RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(x, 112), width: 40, height: 28), const Radius.circular(10));
          canvas.drawRRect(lens, _fill(ink));
          canvas.drawLine(Offset(x - 12, 106), Offset(x - 4, 106), _stroke(3, Pop.white));
        }
        canvas.drawLine(const Offset(94, 108), const Offset(106, 108), _stroke(4.5));
        canvas.drawLine(const Offset(54, 106), const Offset(36, 100), _stroke(4.5));
        canvas.drawLine(const Offset(146, 106), const Offset(164, 100), _stroke(4.5));
      case WeatherCond.dust || WeatherCond.hail:
        // 眯成 > < （沙子迷眼、被砸疼了）
        for (final (x, dir) in const [(74.0, 1.0), (126.0, -1.0)]) {
          canvas.drawPath(
            Path()
              ..moveTo(x - dir * 9, 102)
              ..lineTo(x + dir * 8, 112)
              ..lineTo(x - dir * 9, 122),
            _stroke(5),
          );
        }
      case WeatherCond.fog || WeatherCond.wind:
        // 眯着眼使劲看
        for (final x in const [74.0, 126.0]) {
          canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(x, 114), width: 24, height: 7), const Radius.circular(3.5)), _fill(ink));
          canvas.drawLine(Offset(x - 13, 106), Offset(x + 13, 108), _stroke(3));
        }
      default:
        // 和狗 App 一样又大又亮的眼睛
        for (final x in const [74.0, 126.0]) {
          _oval(canvas, Offset(x, 112), 11, 13.5, _fill(ink));
          canvas.drawCircle(Offset(x + 4, 106.5), 4.5, _fill(Pop.white));
          canvas.drawCircle(Offset(x - 3.5, 117.5), 2, _fill(Pop.white));
        }
        PresetArt.lashes(canvas, preset);
    }
  }

  void _mouth(Canvas canvas) {
    if (c == WeatherCond.smog) return; // 戴着口罩
    // 小鼻子
    canvas.drawPath(
      Path()
        ..moveTo(97, 123)
        ..quadraticBezierTo(100, 127, 103, 123),
      _stroke(3),
    );
    switch (c) {
      case WeatherCond.sunny || WeatherCond.snow:
        // 张嘴笑
        final mouth = Path()
          ..moveTo(90, 132)
          ..quadraticBezierTo(100, 150, 110, 132)
          ..close();
        canvas.drawPath(mouth, _fill(_mouthRed));
        canvas.save();
        canvas.clipPath(mouth);
        _oval(canvas, const Offset(100, 143), 6, 4, _fill(_tongue));
        canvas.restore();
        canvas.drawPath(mouth, _stroke(3.5));
      case WeatherCond.cloudy:
        canvas.drawPath(
          Path()
            ..moveTo(90, 136)
            ..quadraticBezierTo(100, 144, 110, 136),
          _stroke(4),
        );
      case WeatherCond.heavyRain || WeatherCond.dust:
        canvas.drawPath(
          Path()
            ..moveTo(88, 143)
            ..quadraticBezierTo(100, 132, 112, 143),
          _stroke(4),
        );
      case WeatherCond.thunder || WeatherCond.hail || WeatherCond.wind:
        _oval(canvas, const Offset(100, 141), c == WeatherCond.wind ? 9 : 7, 9, _fill(_mouthRed));
        _oval(canvas, const Offset(100, 141), c == WeatherCond.wind ? 9 : 7, 9, _stroke(3.5));
      case WeatherCond.humid:
        canvas.drawPath(
          Path()
            ..moveTo(86, 140)
            ..quadraticBezierTo(91, 134, 96, 140)
            ..quadraticBezierTo(101, 146, 106, 140)
            ..quadraticBezierTo(111, 134, 114, 140),
          _stroke(3.5),
        );
      case WeatherCond.sleet:
        // 冻得牙打颤
        final teeth = RRect.fromRectAndRadius(const Rect.fromLTWH(86, 132, 28, 14), const Radius.circular(5));
        canvas.drawRRect(teeth, _fill(Pop.white));
        canvas.drawRRect(teeth, _stroke(3.5));
        canvas.drawPath(
          Path()
            ..moveTo(88, 139)
            ..lineTo(93, 135)
            ..lineTo(98, 143)
            ..lineTo(103, 135)
            ..lineTo(108, 143)
            ..lineTo(112, 139),
          _stroke(2.5),
        );
      case WeatherCond.fog:
        canvas.drawCircle(const Offset(100, 140), 4.5, _stroke(3.5));
      case WeatherCond.lightRain || WeatherCond.serious || WeatherCond.smog:
        canvas.drawLine(const Offset(90, 139), const Offset(110, 139), _stroke(4));
    }
  }

  /// 脸上的东西：口罩、沙子、汗和水、雾里的问号
  void _faceExtras(Canvas canvas, Color skin) {
    switch (c) {
      case WeatherCond.smog:
        for (final s in const [-1.0, 1.0]) {
          canvas.drawLine(Offset(100 + s * 30, 124), Offset(100 + s * 66, 110), _stroke(3));
        }
        final mask = RRect.fromRectAndRadius(const Rect.fromLTWH(68, 114, 64, 40), const Radius.circular(14));
        canvas.drawRRect(mask, _fill(Pop.white));
        canvas.drawRRect(mask, _stroke(4.5));
        for (final y in const [128.0, 140.0]) {
          canvas.drawLine(Offset(78, y), Offset(122, y), _stroke(2.5, Pop.ink, .45));
        }
      case WeatherCond.dust:
        for (final (x, y, r) in const [(52.0, 108.0, 4.0), (148.0, 100.0, 3.5), (62.0, 146.0, 3.5), (138.0, 148.0, 4.0), (100.0, 156.0, 3.0), (90.0, 96.0, 3.0), (118.0, 124.0, 3.0)]) {
          canvas.drawCircle(Offset(x, y), r, _fill(_dust));
        }
      case WeatherCond.heavyRain:
        // 落汤鸡：头上脸上都是水
        for (final (x, y, s) in const [(58.0, 66.0, 6.0), (142.0, 58.0, 6.5), (152.0, 120.0, 5.0), (48.0, 116.0, 5.0)]) {
          _teardrop(canvas, Offset(x, y), s, _drop);
        }
      case WeatherCond.humid:
        // 回南天：整个人在“出水”
        for (final (x, y, s) in const [(156.0, 92.0, 6.0), (44.0, 100.0, 5.5), (92.0, 172.0, 5.0), (114.0, 178.0, 4.5), (60.0, 60.0, 5.0)]) {
          _teardrop(canvas, Offset(x, y), s, _drop);
        }
      case WeatherCond.fog:
        // 头旁边一个问号：看不清
        canvas.drawPath(
          Path()
            ..moveTo(158, 40)
            ..quadraticBezierTo(160, 26, 172, 28)
            ..quadraticBezierTo(184, 32, 178, 44)
            ..quadraticBezierTo(170, 50, 170, 58),
          _stroke(5),
        );
        canvas.drawCircle(const Offset(170, 68), 3.5, _fill(Pop.ink));
      case WeatherCond.sleet:
        // 冻得发抖
        for (final s in const [-1.0, 1.0]) {
          for (final y in const [150.0, 164.0]) {
            canvas.drawLine(Offset(100 + s * 66, y), Offset(100 + s * 76, y - 6), _stroke(3));
          }
        }
      default:
        break;
    }
    if (t == WeatherTemp.hot && !_serious && c != WeatherCond.humid) {
      _teardrop(canvas, const Offset(156, 92), 6, _drop);
      _teardrop(canvas, const Offset(44, 104), 5, _drop);
    }
  }

  /// 手里拿的：左手是节气道具（没有就是热天的冰棍），右手是扇子（热）或者被吹翻的伞（大雨）
  void _hands(Canvas canvas, Color skin) {
    if (_serious) return;
    final term = _termShown;
    var left = false;
    if (term != null) {
      SolarTermArt.prop(canvas, term, const Offset(52, 164), 1.05);
      left = true;
    } else if (t == WeatherTemp.hot) {
      _icePop(canvas);
      left = true;
    }
    var right = false;
    if (t == WeatherTemp.warm && c != WeatherCond.heavyRain) {
      _fan(canvas);
      right = true;
    } else if (c == WeatherCond.heavyRain) {
      _flippedUmbrella(canvas);
      right = true;
    }
    for (final (on, x) in [(left, 58.0), (right, 142.0)]) {
      if (!on) continue;
      canvas.drawCircle(Offset(x, 186), 10, _fill(skin));
      canvas.drawCircle(Offset(x, 186), 10, _stroke(4));
    }
  }

  /// 冰棍：粉色，咬了一口，化得往下滴
  void _icePop(Canvas canvas) {
    final stick = RRect.fromRectAndRadius(const Rect.fromLTWH(48, 168, 8, 20), const Radius.circular(3));
    canvas.drawRRect(stick, _fill(const Color(0xFFE8C07A)));
    canvas.drawRRect(stick, _stroke(3));
    final pop = Path()
      ..moveTo(40, 172)
      ..lineTo(40, 146)
      ..quadraticBezierTo(40, 136, 52, 136)
      ..lineTo(56, 136)
      ..arcToPoint(const Offset(64, 144), radius: const Radius.circular(6), clockwise: false)
      ..lineTo(64, 172)
      ..close();
    _shape(canvas, pop, const Color(0xFFFF9EC7), outline: 4);
    _teardrop(canvas, const Offset(42, 182), 3.5, const Color(0xFFFF9EC7));
  }

  /// 扇子：右手一把黄扇子
  void _fan(Canvas canvas) {
    const center = Offset(146, 184);
    final fan = Path()
      ..moveTo(center.dx, center.dy)
      ..arcTo(Rect.fromCircle(center: center, radius: 34), math.pi * 1.15, math.pi * 0.55, false)
      ..close();
    _shape(canvas, fan, Pop.yellow, outline: 4);
    for (var i = 1; i < 5; i++) {
      final a = math.pi * (1.15 + 0.55 * i / 5);
      canvas.drawLine(center, center + Offset(math.cos(a) * 32, math.sin(a) * 32), _stroke(2.5));
    }
  }

  /// 大雨：伞被吹翻了，举在身子右边（人缩到 0.86 以后两边各空出一块）
  void _flippedUmbrella(Canvas canvas) {
    canvas.drawLine(const Offset(186, 140), const Offset(146, 186), _stroke(4));
    final canopy = Path()
      ..moveTo(160, 112)
      ..quadraticBezierTo(184, 150, 212, 116)
      ..quadraticBezierTo(200, 124, 192, 118)
      ..quadraticBezierTo(182, 126, 172, 118)
      ..quadraticBezierTo(166, 122, 160, 112)
      ..close();
    _shape(canvas, canopy, _rainBlue, outline: 3.5);
  }

  @override
  bool shouldRepaint(covariant _WeatherAvatarPainter old) => super.shouldRepaint(old) || old.preset != preset;
}

/// 极简 SVG path 解析：只支持设计稿里用到的绝对坐标命令 M L H V Q Z。
Path _svgPath(String d) {
  final path = Path();
  final tokens = RegExp(r'[MLHVQZ]|-?\d*\.?\d+').allMatches(d).map((m) => m.group(0)!).toList();
  var i = 0;
  var cmd = 'M';
  var x = 0.0, y = 0.0;
  double n() => double.parse(tokens[i++]);

  while (i < tokens.length) {
    if (RegExp(r'^[MLHVQZ]$').hasMatch(tokens[i])) {
      cmd = tokens[i++];
      if (cmd == 'Z') {
        path.close();
        continue;
      }
    }
    switch (cmd) {
      case 'M':
        x = n();
        y = n();
        path.moveTo(x, y);
        cmd = 'L'; // M 后面连着的坐标按 L 处理
      case 'L':
        x = n();
        y = n();
        path.lineTo(x, y);
      case 'H':
        x = n();
        path.lineTo(x, y);
      case 'V':
        y = n();
        path.lineTo(x, y);
      case 'Q':
        final cx = n(), cy = n();
        x = n();
        y = n();
        path.quadraticBezierTo(cx, cy, x, y);
      default:
        i++;
    }
  }
  return path;
}

/// 导入了照片形象（[PhotoSticker] 贴纸）的人在“什么鬼天气”里的样子：贴纸代替代码画的人，穿戴和天气照常叠加。
///
/// 和 [WeatherAvatar] 一样画在 200x200 的画布上：背景 → 贴纸（大风时被吹歪）→ 贴纸上的穿戴 → 前景天气。
/// 贴纸缩到 160x160，左右居中、底边贴着画布底，头顶上留出画雨云、伞的地方。
/// 照片里的衣服没法换，衣服档改成看得出冷热的穿戴：热了冒汗，冷了围围巾，冻成狗再戴毛线帽。
/// 穿戴按对齐模板的五官位置画（照片对齐后五官离模板只差几个像素），和 [PhotoDogAvatar] 一样；
/// 现在是代码画的示意，美术按 288 的对齐模板画好素材后，每一层换成图片即可。
class PhotoWeatherAvatar extends StatelessWidget {
  const PhotoWeatherAvatar({
    super.key,
    required this.sticker,
    required this.temp,
    required this.cond,
    this.size = 220,
    this.solarTerm,
  });

  /// [PhotoSticker.toImage] 得到的 320x320 贴纸
  final ui.Image sticker;
  final WeatherTemp temp;
  final WeatherCond cond;
  final double size;

  /// 节气道具，画在左下角（严肃模式不拿）
  final SolarTerm? solarTerm;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '照片卡通形象，天气：${_condNames[cond]}',
      image: true,
      child: SizedBox.square(
        dimension: size,
        child: CustomPaint(painter: _PhotoWeatherPainter(sticker, temp, cond, solarTerm)),
      ),
    );
  }
}

class _PhotoWeatherPainter extends _WeatherLayers {
  _PhotoWeatherPainter(this.sticker, super.t, super.c, super.term);

  final ui.Image sticker;

  /// 贴纸在 200 画布里的左上角和缩放：缩成 160x160，左右居中，底边贴着画布底
  static const _left = 20.0;
  static const _top = 40.0;
  static const _scale = 160 / PhotoSticker.canvasSize;

  /// 半张脸的宽度按 75 像素算（288 头像里），穿戴的大小和位置都从它推，和 PhotoDogAvatar 一样
  static const _h = 75.0;

  /// 下面这些都是贴纸画布（320）里的坐标
  static const _origin = Offset(PhotoSticker.offsetX + 0.0, PhotoSticker.offsetY + 0.0);
  static final _leftEye = _origin + PhotoSticker.leftEye;
  static final _rightEye = _origin + PhotoSticker.rightEye;
  static final _cx = (_leftEye.dx + _rightEye.dx) / 2;
  static final _eyeY = (_leftEye.dy + _rightEye.dy) / 2;
  static final _nose = _origin + PhotoSticker.nose;
  static final _mouthY = _origin.dy + (PhotoSticker.leftMouth.dy + PhotoSticker.rightMouth.dy) / 2;

  /// 以两眼中点为原点、半脸宽为单位的坐标
  Offset _at(double x, double y) => Offset(_cx + x * _h, _eyeY + y * _h);

  @override
  void paint(Canvas canvas, Size size) {
    _c = canvas;
    canvas.clipRect(Offset.zero & size);
    canvas.scale(size.width / 200, size.height / 200);

    _background();
    // 严肃模式举着伞：伞画在人后面，伞柄被头挡住，看起来是举在头顶
    if (_serious) _umbrella();

    canvas.save();
    _windTilt(canvas);
    canvas.translate(_left, _top);
    canvas.scale(_scale);
    _sticker(canvas);
    _tempWear();
    if (!_serious) _weatherWear();
    canvas.restore();

    // 节气道具：拿在左下角
    final term = _termShown;
    if (term != null) SolarTermArt.prop(canvas, term, const Offset(36, 170), 0.9);

    _foreground();
  }

  /// 贴纸带硬阴影，和 PhotoDogAvatar 一样
  void _sticker(Canvas canvas) {
    const quality = FilterQuality.medium;
    canvas.drawImage(
      sticker,
      const Offset(7, 7),
      Paint()
        ..colorFilter = const ColorFilter.mode(Pop.ink, BlendMode.srcIn)
        ..filterQuality = quality,
    );
    canvas.drawImage(sticker, Offset.zero, Paint()..filterQuality = quality);
  }

  Paint _ink(double width, [Color color = Pop.ink]) => _stroke(width, color);

  void _rounded(Offset center, double w, double h, double r, Color fill) {
    final rr = RRect.fromRectAndRadius(Rect.fromCenter(center: center, width: w, height: h), Radius.circular(r));
    _c.drawRRect(rr, _fill(fill));
    _c.drawRRect(rr, _ink(6));
  }

  /// 水滴：尖朝上，[s] 是底下圆的半径
  void _teardrop(Offset p, double s, Color fill) {
    final drop = Path()
      ..moveTo(p.dx, p.dy - 1.7 * s)
      ..quadraticBezierTo(p.dx + 1.2 * s, p.dy - 0.2 * s, p.dx + s, p.dy + 0.3 * s)
      ..arcToPoint(Offset(p.dx - s, p.dy + 0.3 * s), radius: Radius.circular(s))
      ..quadraticBezierTo(p.dx - 1.2 * s, p.dy - 0.2 * s, p.dx, p.dy - 1.7 * s)
      ..close();
    _c.drawPath(drop, _fill(fill));
    _c.drawPath(drop, _ink(4));
  }

  /// 按体感温度的穿戴：热了冒汗；冷了围黄围巾；冻成狗围得更高，再戴红毛线帽、眉毛结霜。严肃模式也照常穿
  void _tempWear() {
    final cold = t == WeatherTemp.cold || t == WeatherTemp.freezing;
    if (cold) {
      // 围巾围在下巴下面，冻成狗时围到下巴
      final top = t == WeatherTemp.freezing ? _mouthY + 0.38 * _h : _mouthY + 0.47 * _h;
      final band = RRect.fromRectAndRadius(
        Rect.fromLTRB(_cx - 1.1 * _h, top, _cx + 1.1 * _h, top + 0.5 * _h),
        Radius.circular(0.18 * _h),
      );
      _c.drawRRect(band, _fill(Pop.yellow));
      _c.drawRRect(band, _ink(6));
    }
    if (t == WeatherTemp.freezing) {
      final hat = Path()
        ..moveTo(_at(-1.05, -0.62).dx, _at(-1.05, -0.62).dy)
        ..quadraticBezierTo(_at(-1.0, -1.8).dx, _at(-1.0, -1.8).dy, _at(0, -1.82).dx, _at(0, -1.82).dy)
        ..quadraticBezierTo(_at(1.0, -1.8).dx, _at(1.0, -1.8).dy, _at(1.05, -0.62).dx, _at(1.05, -0.62).dy)
        ..close();
      _c.drawPath(hat, _fill(_red));
      _c.drawPath(hat, _ink(6));
      _rounded(_at(0, -0.66), 2.3 * _h, 0.34 * _h, 0.17 * _h, Colors.white);
      _c.drawCircle(_at(0, -1.86), 0.2 * _h, _fill(Colors.white));
      _c.drawCircle(_at(0, -1.86), 0.2 * _h, _ink(6));
      // 眉毛结霜
      for (final e in [_leftEye, _rightEye]) {
        final frost = Path()
          ..moveTo(e.dx - 0.26 * _h, e.dy - 0.3 * _h)
          ..quadraticBezierTo(e.dx, e.dy - 0.42 * _h, e.dx + 0.26 * _h, e.dy - 0.3 * _h);
        _c.drawPath(frost, _ink(7, _frost));
      }
    }
    if ((t == WeatherTemp.hot || c == WeatherCond.humid) && !_serious) {
      _teardrop(_at(0.95, -0.72), 0.12 * _h, _drop);
      _teardrop(_at(-1.0, -0.42), 0.1 * _h, _drop);
    }
  }

  /// 按天气的遭罪效果（严肃模式不画）
  void _weatherWear() {
    switch (c) {
      case WeatherCond.sunny:
        // 戴墨镜
        for (final e in [_leftEye, _rightEye]) {
          final lens = RRect.fromRectAndRadius(Rect.fromCenter(center: e, width: 0.68 * _h, height: 0.42 * _h), Radius.circular(0.14 * _h));
          _c.drawRRect(lens, _fill(Pop.ink));
          _c.drawLine(e + Offset(-0.2 * _h, -0.07 * _h), e + Offset(-0.06 * _h, -0.07 * _h), _ink(4, Colors.white));
        }
        _c.drawLine(_leftEye + const Offset(0.34 * _h, -0.06 * _h), _rightEye + const Offset(-0.34 * _h, -0.06 * _h), _ink(6));
        _c.drawLine(_leftEye + const Offset(-0.34 * _h, -0.08 * _h), _leftEye + const Offset(-0.58 * _h, -0.14 * _h), _ink(5));
        _c.drawLine(_rightEye + const Offset(0.34 * _h, -0.08 * _h), _rightEye + const Offset(0.58 * _h, -0.14 * _h), _ink(5));
      case WeatherCond.smog:
        // 戴口罩，盖住鼻子和嘴
        final center = Offset(_cx, (_nose.dy + _mouthY) / 2 + 0.1 * _h);
        for (final side in [-1.0, 1.0]) {
          _c.drawLine(center + Offset(side * 0.74 * _h, -0.22 * _h), _at(side * 1.08, 0.04), _ink(4));
        }
        _rounded(center, 1.5 * _h, 0.86 * _h, 0.3 * _h, Colors.white);
        for (final dy in [-0.12, 0.12]) {
          _c.drawLine(center + Offset(-0.52 * _h, dy * _h), center + Offset(0.52 * _h, dy * _h), _ink(3, Pop.ink.withAlpha(110)));
        }
      case WeatherCond.dust:
        // 满脸沙子
        for (final (x, y, r) in const [(-0.62, -0.5, 5.0), (0.52, -0.74, 4.0), (-0.32, 0.62, 4.5), (0.64, 0.46, 5.0), (0.08, 0.98, 4.0), (-0.88, 0.2, 4.0), (0.92, -0.08, 4.5), (0.24, -0.3, 3.5), (-0.2, -1.1, 4.0)]) {
          _c.drawCircle(_at(x, y), r, _fill(_dust));
        }
      case WeatherCond.heavyRain:
        // 落汤鸡：头上脸上都是水
        for (final (x, y, s) in const [(-0.72, -1.02, 0.12), (0.78, -1.12, 0.13), (0.42, 0.62, 0.1), (-0.55, 0.42, 0.1)]) {
          _teardrop(_at(x, y), s * _h, _drop);
        }
      case WeatherCond.thunder:
        // 被劈得冒烟
        for (final (x, y, r) in const [(-0.55, -1.55, 0.24), (-0.18, -1.82, 0.18), (0.55, -1.62, 0.22), (0.9, -1.35, 0.14)]) {
          _c.drawCircle(_at(x, y), r * _h, _fill(_gray, .8));
        }
      case WeatherCond.snow:
        // 头顶堆了雪（冻成狗时戴着帽子，雪就不画了）
        if (t != WeatherTemp.freezing) {
          Offset p(double x, double y) => _at(x, y);
          final cap = Path()
            ..moveTo(p(-0.98, -0.95).dx, p(-0.98, -0.95).dy)
            ..quadraticBezierTo(p(-0.95, -1.45).dx, p(-0.95, -1.45).dy, p(-0.48, -1.42).dx, p(-0.48, -1.42).dy)
            ..quadraticBezierTo(p(-0.25, -1.78).dx, p(-0.25, -1.78).dy, p(0.18, -1.58).dx, p(0.18, -1.58).dy)
            ..quadraticBezierTo(p(0.62, -1.74).dx, p(0.62, -1.74).dy, p(0.72, -1.32).dx, p(0.72, -1.32).dy)
            ..quadraticBezierTo(p(1.04, -1.22).dx, p(1.04, -1.22).dy, p(0.98, -0.95).dx, p(0.98, -0.95).dy)
            ..quadraticBezierTo(p(0, -1.16).dx, p(0, -1.16).dy, p(-0.98, -0.95).dx, p(-0.98, -0.95).dy)
            ..close();
          _c.drawPath(cap, _fill(Colors.white));
          _c.drawPath(cap, _ink(6));
        }
      case WeatherCond.wind:
        // 头发被吹得往右飘
        final hair = Path()
          ..moveTo(_at(0.9, -1.05).dx, _at(0.9, -1.05).dy)
          ..quadraticBezierTo(_at(1.3, -1.3).dx, _at(1.3, -1.3).dy, _at(1.75, -1.18).dx, _at(1.75, -1.18).dy)
          ..moveTo(_at(0.98, -0.82).dx, _at(0.98, -0.82).dy)
          ..quadraticBezierTo(_at(1.4, -0.92).dx, _at(1.4, -0.92).dy, _at(1.78, -0.7).dx, _at(1.78, -0.7).dy)
          ..moveTo(_at(0.8, -1.28).dx, _at(0.8, -1.28).dy)
          ..quadraticBezierTo(_at(1.1, -1.6).dx, _at(1.1, -1.6).dy, _at(1.55, -1.58).dx, _at(1.55, -1.58).dy);
        _c.drawPath(hair, _ink(12));
      case WeatherCond.hail:
        // 被冰雹砸了个包（戴着毛线帽时砸不着）
        if (t != WeatherTemp.freezing) {
          final bump = _at(0.62, -1.42);
          _c.drawCircle(bump, 0.2 * _h, _fill(const Color(0xFFFFB4A2)));
          _c.drawCircle(bump, 0.2 * _h, _ink(6));
          for (final (x, y) in const [(1.05, -1.7), (0.2, -1.95), (1.12, -1.2)]) {
            _c.drawCircle(_at(x, y), 0.07 * _h, _fill(Pop.yellow));
            _c.drawCircle(_at(x, y), 0.07 * _h, _ink(3));
          }
        }
      case WeatherCond.sleet:
        // 冻得发抖：脸两边几道抖动线
        for (final side in [-1.0, 1.0]) {
          for (final y in [-0.2, 0.25]) {
            _c.drawLine(_at(side * 1.2, y), _at(side * 1.42, y - 0.12), _ink(5));
          }
        }
      case WeatherCond.fog:
        // 头旁边一个问号：雾大看不清
        final q = Path()
          ..moveTo(_at(1.05, -1.35).dx, _at(1.05, -1.35).dy)
          ..quadraticBezierTo(_at(1.08, -1.72).dx, _at(1.08, -1.72).dy, _at(1.32, -1.68).dx, _at(1.32, -1.68).dy)
          ..quadraticBezierTo(_at(1.56, -1.6).dx, _at(1.56, -1.6).dy, _at(1.42, -1.36).dx, _at(1.42, -1.36).dy)
          ..quadraticBezierTo(_at(1.28, -1.24).dx, _at(1.28, -1.24).dy, _at(1.28, -1.08).dx, _at(1.28, -1.08).dy);
        _c.drawPath(q, _ink(8));
        _c.drawCircle(_at(1.28, -0.9), 0.07 * _h, _fill(Pop.ink));
      case WeatherCond.cloudy || WeatherCond.lightRain || WeatherCond.humid || WeatherCond.serious:
        break;
    }
  }

  @override
  bool shouldRepaint(covariant _PhotoWeatherPainter old) => super.shouldRepaint(old) || old.sticker != sticker;
}
