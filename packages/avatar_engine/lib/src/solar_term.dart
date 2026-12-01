import 'dart:math' as math;

import 'package:flutter/painting.dart';
import 'package:pop_ui/pop_ui.dart';

/// 二十四节气（“什么鬼天气”的节气限定造型，2026-12-01）：节气那天，天气形象手里拿着节气的小东西。
/// 哪天是节气由服务端按北京时间算（backends/shenme_tianqi_api 的 config/weather.php solar_terms），
/// [name] 和那边的 key 一致（Flutter 测试会对一遍）。道具是代码画的，和形象同一套画法（平涂 + 墨线）。
enum SolarTerm {
  lichun('立春', '春卷'),
  yushui('雨水', '嫩芽'),
  jingzhe('惊蛰', '梨'),
  chunfen('春分', '竖蛋'),
  qingming('清明', '青团'),
  guyu('谷雨', '新茶'),
  lixia('立夏', '立夏蛋'),
  xiaoman('小满', '麦穗'),
  mangzhong('芒种', '青梅'),
  xiazhi('夏至', '凉面'),
  xiaoshu('小暑', '莲蓬'),
  dashu('大暑', '西瓜'),
  liqiu('立秋', '鸡腿'),
  chushu('处暑', '鸭子'),
  bailu('白露', '露水'),
  qiufen('秋分', '桂花'),
  hanlu('寒露', '菊花'),
  shuangjiang('霜降', '柿子'),
  lidong('立冬', '饺子'),
  xiaoxue('小雪', '腊肠'),
  daxue('大雪', '雪球'),
  dongzhi('冬至', '汤圆'),
  xiaohan('小寒', '糖葫芦'),
  dahan('大寒', '灯笼');

  const SolarTerm(this.label, this.prop);

  /// 节气的名字
  final String label;

  /// 手里拿的是什么
  final String prop;

  /// 服务端给的 key 认不出来时是 null
  static SolarTerm? byName(String? name) {
    for (final t in values) {
      if (t.name == name) return t;
    }
    return null;
  }
}

/// 节气道具的画法：以 [center] 为中心、大约 40x40（[scale] = 1）的一个小东西
abstract final class SolarTermArt {
  static const _green = Color(0xFF5DBB63);
  static const _greenDark = Color(0xFF2E8B57);
  static const _gold = Color(0xFFF2B33D);
  static const _red = Color(0xFFE5484D);
  static const _brown = Color(0xFFB8743A);
  static const _cream = Color(0xFFFFF4E6);
  static const _blue = Color(0xFF8BD3FF);
  static const _orange = Color(0xFFFF9F43);
  static const _outline = 3.0;

  static Paint _fill(Color c) => Paint()
    ..color = c
    ..style = PaintingStyle.fill
    ..isAntiAlias = true;

  static Paint _stroke(double w, [Color c = Pop.ink]) => Paint()
    ..color = c
    ..style = PaintingStyle.stroke
    ..strokeWidth = w
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..isAntiAlias = true;

  /// 先填色再描墨线
  static void _shape(Canvas c, Path p, Color fill, [double outline = _outline]) {
    c.drawPath(p, _fill(fill));
    c.drawPath(p, _stroke(outline));
  }

  static void _circle(Canvas c, Offset o, double r, Color fill) {
    c.drawCircle(o, r, _fill(fill));
    c.drawCircle(o, r, _stroke(_outline));
  }

  static Path _oval(Offset o, double w, double h) => Path()..addOval(Rect.fromCenter(center: o, width: w, height: h));

  /// 叶子：从 [from] 长向 [to]，[bulge] 是叶子胖瘦
  static Path _leaf(Offset from, Offset to, [double bulge = 0.45]) {
    final mid = (from + to) / 2;
    final d = to - from;
    final n = Offset(-d.dy, d.dx) * bulge;
    return Path()
      ..moveTo(from.dx, from.dy)
      ..quadraticBezierTo(mid.dx + n.dx, mid.dy + n.dy, to.dx, to.dy)
      ..quadraticBezierTo(mid.dx - n.dx, mid.dy - n.dy, from.dx, from.dy)
      ..close();
  }

  /// 碗：碗口在 y = -2，碗底在 y = 16
  static void _bowl(Canvas c, Color soup, void Function() inside) {
    c.drawPath(_oval(const Offset(0, -2), 40, 10), _fill(soup));
    inside();
    final bowl = Path()
      ..moveTo(-20, -2)
      ..quadraticBezierTo(-18, 16, 0, 17)
      ..quadraticBezierTo(18, 16, 20, -2)
      ..quadraticBezierTo(0, 4, -20, -2)
      ..close();
    _shape(c, bowl, Pop.white);
    c.drawLine(const Offset(-12, 8), const Offset(12, 8), _stroke(2.5, _red));
  }

  static void prop(Canvas canvas, SolarTerm term, Offset center, [double scale = 1]) {
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.scale(scale);
    final c = canvas;
    switch (term) {
      case SolarTerm.lichun:
        // 春卷：金黄的一卷，斜着拿
        c.rotate(-0.5);
        _shape(c, Path()..addRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(-20, -8, 40, 16), const Radius.circular(8))), _gold);
        for (final x in const [-8.0, 4.0]) {
          c.drawLine(Offset(x, -7), Offset(x + 5, 7), _stroke(2.5));
        }
      case SolarTerm.yushui:
        // 嫩芽：两片叶子，顶着一滴雨
        c.drawLine(const Offset(0, 18), const Offset(0, -2), _stroke(4, _greenDark));
        c.drawLine(const Offset(0, 18), const Offset(0, -2), _stroke(1.5, _green));
        _shape(c, _leaf(const Offset(0, 2), const Offset(-18, -8)), _green);
        _shape(c, _leaf(const Offset(0, -2), const Offset(16, -14)), _green);
        _shape(c, Path()
          ..moveTo(8, -24)
          ..quadraticBezierTo(14, -16, 8, -12)
          ..quadraticBezierTo(2, -16, 8, -24)
          ..close(), _blue);
      case SolarTerm.jingzhe:
        // 梨：上小下大，带梗和一片叶子
        final pear = Path()
          ..moveTo(0, -16)
          ..cubicTo(8, -16, 7, -6, 12, 2)
          ..cubicTo(18, 12, 10, 20, 0, 20)
          ..cubicTo(-10, 20, -18, 12, -12, 2)
          ..cubicTo(-7, -6, -8, -16, 0, -16)
          ..close();
        _shape(c, pear, const Color(0xFFD8E36A));
        c.drawLine(const Offset(0, -16), const Offset(2, -23), _stroke(3, _brown));
        _shape(c, _leaf(const Offset(2, -20), const Offset(14, -24), 0.4), _green);
      case SolarTerm.chunfen:
        // 竖蛋：立起来的鸡蛋，旁边两道“稳住”的线
        _shape(c, _oval(const Offset(0, 2), 24, 32), _cream);
        for (final s in const [-1.0, 1.0]) {
          c.drawLine(Offset(s * 17, -8), Offset(s * 22, -12), _stroke(2.5));
          c.drawLine(Offset(s * 18, 2), Offset(s * 24, 2), _stroke(2.5));
        }
      case SolarTerm.qingming:
        // 青团：圆圆的绿团子
        _circle(c, const Offset(0, 2), 16, const Color(0xFF7CC576));
        c.drawArc(Rect.fromCircle(center: const Offset(0, 2), radius: 10), math.pi * 1.1, math.pi * 0.4, false,
            _stroke(3, const Color(0xFFB9E6B0)));
      case SolarTerm.guyu:
        // 新茶：一杯绿茶冒着热气
        final cup = Path()
          ..moveTo(-15, -8)
          ..lineTo(15, -8)
          ..lineTo(12, 16)
          ..quadraticBezierTo(0, 20, -12, 16)
          ..close();
        _shape(c, cup, Pop.white);
        c.drawPath(_oval(const Offset(0, -8), 30, 7), _fill(const Color(0xFF9ACD5A)));
        c.drawPath(_oval(const Offset(0, -8), 30, 7), _stroke(2.5));
        for (final x in const [-5.0, 5.0]) {
          c.drawPath(Path()
            ..moveTo(x, -14)
            ..quadraticBezierTo(x - 4, -19, x, -23)
            ..quadraticBezierTo(x + 4, -27, x, -31), _stroke(2.5));
        }
      case SolarTerm.lixia:
        // 立夏蛋：红网兜兜着一颗蛋
        c.drawLine(const Offset(0, -12), const Offset(0, -24), _stroke(2.5, _red));
        _shape(c, _oval(const Offset(0, 4), 26, 32), _cream);
        for (final y in const [-4.0, 4.0, 12.0]) {
          c.drawLine(Offset(-11, y), Offset(11, y), _stroke(2, _red));
        }
        for (final x in const [-6.0, 0.0, 6.0]) {
          c.drawLine(Offset(x, -12), Offset(x * 0.6, 19), _stroke(2, _red));
        }
      case SolarTerm.xiaoman:
        // 麦穗
        c.rotate(0.25);
        c.drawLine(const Offset(0, 22), const Offset(0, -22), _stroke(3, _brown));
        for (var i = 0; i < 4; i++) {
          final y = -16.0 + i * 8;
          _shape(c, _oval(Offset(-5, y), 9, 13), _gold, 2.5);
          _shape(c, _oval(Offset(5, y + 3), 9, 13), _gold, 2.5);
        }
      case SolarTerm.mangzhong:
        // 青梅：两颗，挂一片叶子
        _circle(c, const Offset(-8, 6), 11, const Color(0xFFA6D96A));
        _circle(c, const Offset(8, 2), 11, const Color(0xFF8CCB56));
        _shape(c, _leaf(const Offset(2, -8), const Offset(16, -20), 0.4), _greenDark);
      case SolarTerm.xiazhi:
        // 凉面：一碗面，插着筷子
        c.drawLine(const Offset(4, -2), const Offset(16, -26), _stroke(3, _brown));
        c.drawLine(const Offset(10, -2), const Offset(22, -24), _stroke(3, _brown));
        _bowl(c, const Color(0xFFFFE08A), () {
          for (final x in const [-10.0, -3.0, 4.0]) {
            c.drawPath(Path()
              ..moveTo(x, -4)
              ..quadraticBezierTo(x + 3, -1, x + 1, 2), _stroke(2.5, _gold));
          }
        });
      case SolarTerm.xiaoshu:
        // 莲蓬：倒圆锥，上面一个个莲子
        final pod = Path()
          ..moveTo(-18, -10)
          ..quadraticBezierTo(0, -18, 18, -10)
          ..quadraticBezierTo(8, 6, 3, 10)
          ..lineTo(-3, 10)
          ..quadraticBezierTo(-8, 6, -18, -10)
          ..close();
        c.drawLine(const Offset(0, 10), const Offset(0, 24), _stroke(4, _greenDark));
        _shape(c, pod, const Color(0xFF8FCB6B));
        for (final o in const [Offset(-8, -10), Offset(0, -12), Offset(8, -10), Offset(-4, -5), Offset(4, -5)]) {
          c.drawCircle(o, 2.5, _fill(_greenDark));
        }
      case SolarTerm.dashu:
        // 西瓜：一牙，红瓤绿皮黑籽
        final slice = Path()
          ..moveTo(-20, -4)
          ..quadraticBezierTo(0, 26, 20, -4)
          ..close();
        c.drawPath(slice, _fill(const Color(0xFFFF6B6B)));
        c.drawPath(Path()
          ..moveTo(-20, -4)
          ..quadraticBezierTo(0, 26, 20, -4), _stroke(6, _greenDark));
        c.drawPath(slice, _stroke(_outline));
        for (final o in const [Offset(-7, 2), Offset(0, 6), Offset(7, 2)]) {
          c.drawCircle(o, 2, _fill(Pop.ink));
        }
      case SolarTerm.liqiu:
        // 鸡腿（贴秋膘）
        c.rotate(-0.6);
        _shape(c, _oval(const Offset(-4, 0), 28, 22), _brown);
        c.drawLine(const Offset(9, 0), const Offset(20, 0), _stroke(9));
        c.drawLine(const Offset(9, 0), const Offset(20, 0), _stroke(4, _cream));
        _circle(c, const Offset(22, -3), 3.5, _cream);
        _circle(c, const Offset(22, 3), 3.5, _cream);
        c.drawArc(Rect.fromCircle(center: const Offset(-6, -2), radius: 7), math.pi * 1.1, math.pi * 0.5, false,
            _stroke(2.5, const Color(0xFFE3A869)));
      case SolarTerm.chushu:
        // 鸭子（处暑吃鸭）：一只黄色小鸭
        _shape(c, _oval(const Offset(-2, 8), 34, 20), Pop.yellow);
        _circle(c, const Offset(8, -8), 10, Pop.yellow);
        _shape(c, Path()
          ..moveTo(16, -8)
          ..lineTo(24, -6)
          ..lineTo(16, -3)
          ..close(), _orange, 2.5);
        c.drawCircle(const Offset(9, -10), 2, _fill(Pop.ink));
        c.drawPath(Path()
          ..moveTo(-10, 6)
          ..quadraticBezierTo(-4, 12, 4, 6), _stroke(2.5));
      case SolarTerm.bailu:
        // 露水：叶子上一颗露珠
        _shape(c, _leaf(const Offset(-18, 14), const Offset(18, -12), 0.5), _green);
        c.drawLine(const Offset(-14, 11), const Offset(12, -8), _stroke(2, _greenDark));
        _circle(c, const Offset(-2, -10), 6, _blue);
        c.drawCircle(const Offset(-4, -12), 1.8, _fill(Pop.white));
      case SolarTerm.qiufen:
        // 桂花：一枝，叶子间一簇簇小黄花
        c.drawLine(const Offset(-14, 20), const Offset(12, -18), _stroke(3, _brown));
        _shape(c, _leaf(const Offset(-6, 8), const Offset(-20, -2), 0.4), _greenDark, 2.5);
        _shape(c, _leaf(const Offset(4, -4), const Offset(18, 2), 0.4), _greenDark, 2.5);
        for (final o in const [Offset(-2, 0), Offset(4, -10), Offset(8, -16), Offset(-6, 8), Offset(10, -6)]) {
          c.drawCircle(o, 3.5, _fill(_orange));
          c.drawCircle(o, 3.5, _stroke(1.8));
        }
      case SolarTerm.hanlu:
        // 菊花：一圈黄花瓣
        for (var i = 0; i < 12; i++) {
          c.save();
          c.rotate(i * math.pi / 6);
          _shape(c, _oval(const Offset(0, -11), 7, 16), _gold, 2.2);
          c.restore();
        }
        _circle(c, Offset.zero, 6, _orange);
      case SolarTerm.shuangjiang:
        // 柿子：扁扁的橙色，顶着四瓣绿蒂
        _shape(c, _oval(const Offset(0, 4), 38, 30), _orange);
        for (var i = 0; i < 4; i++) {
          c.save();
          c.translate(0, -10);
          c.rotate(i * math.pi / 2 + math.pi / 4);
          _shape(c, _oval(const Offset(0, -5), 6, 11), _greenDark, 2);
          c.restore();
        }
      case SolarTerm.lidong:
        // 饺子：白白的月牙，捏出一道道花边
        final dumpling = Path()
          ..moveTo(-20, 8)
          ..quadraticBezierTo(-18, -16, 0, -16)
          ..quadraticBezierTo(18, -16, 20, 8)
          ..quadraticBezierTo(0, 16, -20, 8)
          ..close();
        _shape(c, dumpling, _cream);
        for (final x in const [-9.0, -3.0, 3.0, 9.0]) {
          c.drawLine(Offset(x, -14), Offset(x * 0.8, -7), _stroke(2.2));
        }
      case SolarTerm.xiaoxue:
        // 腊肠：两节，中间扎着绳
        for (final o in const [Offset(-9, -4), Offset(9, 4)]) {
          c.save();
          c.translate(o.dx, o.dy);
          c.rotate(0.45);
          _shape(c, Path()..addRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset.zero, width: 22, height: 12), const Radius.circular(6))),
              const Color(0xFFB23A48));
          c.drawCircle(const Offset(-3, -1), 1.5, _fill(Pop.white));
          c.drawCircle(const Offset(4, 2), 1.5, _fill(Pop.white));
          c.restore();
        }
        c.drawLine(const Offset(-1, -2), const Offset(1, 2), _stroke(3, _cream));
      case SolarTerm.daxue:
        // 雪球
        _circle(c, Offset.zero, 17, Pop.white);
        c.drawArc(Rect.fromCircle(center: Offset.zero, radius: 11), math.pi * 0.1, math.pi * 0.6, false, _stroke(3, _blue));
        for (final o in const [Offset(-6, -6), Offset(5, -9), Offset(-9, 4)]) {
          c.drawCircle(o, 1.6, _fill(_blue));
        }
      case SolarTerm.dongzhi:
        // 汤圆：一碗白白的汤圆
        _bowl(c, const Color(0xFFFFF1D6), () {
          for (final o in const [Offset(-8, -5), Offset(2, -7), Offset(10, -4)]) {
            c.drawCircle(o, 5.5, _fill(Pop.white));
            c.drawCircle(o, 5.5, _stroke(2.2));
          }
        });
      case SolarTerm.xiaohan:
        // 糖葫芦：一串红果子
        c.rotate(0.3);
        c.drawLine(const Offset(0, 26), const Offset(0, -24), _stroke(3, _brown));
        for (var i = 0; i < 4; i++) {
          final o = Offset(0, -16.0 + i * 10);
          _circle(c, o, 6.5, _red);
          c.drawCircle(o + const Offset(-2, -2), 1.6, _fill(Pop.white));
        }
      case SolarTerm.dahan:
        // 灯笼：红灯笼，黄穗子
        c.drawLine(const Offset(0, -24), const Offset(0, -16), _stroke(2.5));
        _shape(c, Path()..addRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(-8, -18, 16, 5), const Radius.circular(2))), _gold, 2.2);
        _shape(c, _oval(const Offset(0, 0), 32, 28), _red);
        c.drawPath(_oval(const Offset(0, 0), 14, 28), _stroke(2));
        _shape(c, Path()..addRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(-8, 13, 16, 5), const Radius.circular(2))), _gold, 2.2);
        for (final x in const [-3.0, 0.0, 3.0]) {
          c.drawLine(Offset(x, 18), Offset(x, 26), _stroke(2.2, _gold));
        }
    }
    canvas.restore();
  }
}
