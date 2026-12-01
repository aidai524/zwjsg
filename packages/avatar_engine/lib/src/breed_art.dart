import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:pop_ui/pop_ui.dart';

import 'avatar_preset.dart';

/// 犬种形象（2026-11-27）：图鉴、解锁动画里每种狗一张，不再借用变狗阶段的图。
/// 都是“变成这种狗的你”：头型、墨线、大眼睛和默认形象同一套画法，按犬种换毛色、耳朵、斑纹，
/// 再配一个跟梗对应的道具；头顶留着用户那张预设形象的记号（呆毛、丸子、星星发夹……），认得出是自己。
/// 名字和狗 App 的犬种 key 一致（lib/core/breeds.dart）
enum BreedArt {
  /// 柯基：腿短，停不下来（捧着放短视频的手机，脚下速度线）
  corgi,

  /// 哈士奇：半夜不睡的拆家狗（月亮、黑眼圈、飞起来的枕头毛）
  husky,

  /// 吉娃娃：焦虑到发抖（大耳朵、汗珠、抖动线、一直响的手机）
  chihuahua,

  /// 社畜柴犬：下班还在回消息（工牌、“收到”的消息气泡）
  shiba,

  /// 边牧：太聪明了，全用在游戏上（黑白毛、一只耳朵折着、手柄）
  collie,

  /// 串串：血统不纯，爱好很杂（花斑、两只耳朵不一样、短视频游戏聊天三样都沾）
  mutt,

  /// 金毛寻回犬：每天叼回一点自己（嘴里叼着一个小人）
  retriever,

  /// 狼：自由的野狼，不认主人（没有项圈，背后一轮满月）
  wolf,

  /// 立flag犬（元旦）：新年第一天，flag 就倒了（派对帽、倒下的小旗）
  flag,

  /// 旺财（春节）：守着手机看家（红围巾、铜钱、红包）
  wangcai,

  /// 单身狗（七夕）：一枝玫瑰、一颗裂开的心
  single,

  /// 天狗（中秋）：月亮被咬了一口
  tiangou;

  static BreedArt? byName(String? name) {
    for (final b in values) {
      if (b.name == name) return b;
    }
    return null;
  }
}

/// 一种狗的毛色
class _Coat {
  const _Coat({
    required this.fur,
    required this.light,
    required this.dark,
    this.ear,
  });

  /// 大面积的毛
  final Color fur;

  /// 嘴筒、肚皮、白斑
  final Color light;

  /// 深色的斑和花纹
  final Color dark;

  /// 耳朵（不给就和 [dark] 一样）
  final Color? ear;

  /// 耳朵里面的粉色
  Color get earInner => const Color(0xFFF0A98A);

  Color get earColor => ear ?? dark;
}

enum _Ears { floppy, pointed, huge, collie, mutt, fluffy }

/// 犬种形象。[preset] 是用户挑的那张预设形象（用了拍照形象的人，传默认的呆毛）
class BreedPortrait extends StatelessWidget {
  const BreedPortrait({super.key, required this.breed, this.size = 200, this.preset = AvatarPreset.fallback});

  final BreedArt breed;
  final double size;
  final AvatarPreset preset;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(dimension: size, child: CustomPaint(painter: BreedArtPainter(breed, preset)));
  }
}

class BreedArtPainter extends CustomPainter {
  BreedArtPainter(this.breed, [this.preset = AvatarPreset.fallback]);

  final BreedArt breed;
  final AvatarPreset preset;

  static const _outline = 5.0;
  static const _cream = Color(0xFFFFF4E6);
  static const _white = Color(0xFFFFFFFF);
  static const _blush = Color(0xFFFF8FA8);
  static const _blushLine = Color(0xFFF06A8C);
  static const _tongue = Color(0xFFFF6F8E);
  static const _screen = Color(0xFF8BE0FF);
  static const _red = Color(0xFFE5484D);
  static const _gold = Color(0xFFF2B51E);
  static const _moon = Color(0xFFFFE9A3);

  static const _coats = <BreedArt, _Coat>{
    BreedArt.corgi: _Coat(fur: Color(0xFFE89A4B), light: _white, dark: Color(0xFFC86F2B)),
    BreedArt.husky: _Coat(fur: Color(0xFF8D97AA), light: _white, dark: Color(0xFF5E6779)),
    BreedArt.chihuahua: _Coat(fur: Color(0xFFE9C08A), light: Color(0xFFFFF0D8), dark: Color(0xFFC9925A)),
    BreedArt.shiba: _Coat(fur: Color(0xFFE0873D), light: Color(0xFFFFF1DE), dark: Color(0xFFB8632A)),
    BreedArt.collie: _Coat(fur: Color(0xFF2E2E34), light: _white, dark: Color(0xFF1B1B1F), ear: Color(0xFF2E2E34)),
    BreedArt.mutt: _Coat(fur: Color(0xFFF3E2C4), light: _white, dark: Color(0xFF8A5A33), ear: Color(0xFF8A5A33)),
    BreedArt.retriever: _Coat(fur: Color(0xFFEBB65A), light: Color(0xFFFFE8BE), dark: Color(0xFFC98E34)),
    BreedArt.wolf: _Coat(fur: Color(0xFF6F7C93), light: Color(0xFFE6EAF1), dark: Color(0xFF4B556A)),
    BreedArt.flag: _Coat(fur: Color(0xFFE3A869), light: _cream, dark: Color(0xFFB8743A), ear: Color(0xFFA8652E)),
    BreedArt.wangcai: _Coat(fur: Color(0xFFF0B643), light: Color(0xFFFFF0CC), dark: Color(0xFFC98A1E)),
    BreedArt.single: _Coat(fur: Color(0xFFE3A869), light: _cream, dark: Color(0xFFB8743A), ear: Color(0xFFA8652E)),
    BreedArt.tiangou: _Coat(fur: Color(0xFFE9E6EF), light: _white, dark: Color(0xFF9C97AE)),
  };

  static const _ears = <BreedArt, _Ears>{
    BreedArt.corgi: _Ears.pointed,
    BreedArt.husky: _Ears.pointed,
    BreedArt.chihuahua: _Ears.huge,
    BreedArt.shiba: _Ears.pointed,
    BreedArt.collie: _Ears.collie,
    BreedArt.mutt: _Ears.mutt,
    BreedArt.retriever: _Ears.fluffy,
    BreedArt.wolf: _Ears.pointed,
    BreedArt.flag: _Ears.floppy,
    BreedArt.wangcai: _Ears.floppy,
    BreedArt.single: _Ears.floppy,
    BreedArt.tiangou: _Ears.floppy,
  };

  _Coat get _coat => _coats[breed]!;

  Paint _fill(Color c) => Paint()
    ..color = c
    ..style = PaintingStyle.fill
    ..isAntiAlias = true;

  Paint _stroke(Color c, double w) => Paint()
    ..color = c
    ..style = PaintingStyle.stroke
    ..strokeWidth = w
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..isAntiAlias = true;

  void _shape(Canvas c, Path p, Color fill, {double outline = _outline}) {
    c.drawPath(p, _fill(fill));
    c.drawPath(p, _stroke(Pop.ink, outline));
  }

  void _ellipse(Canvas c, Offset center, double rx, double ry, Paint p, {double rotateDeg = 0}) {
    c.save();
    c.translate(center.dx, center.dy);
    if (rotateDeg != 0) c.rotate(rotateDeg * math.pi / 180);
    c.drawOval(Rect.fromCenter(center: Offset.zero, width: rx * 2, height: ry * 2), p);
    c.restore();
  }

  Path _mirror(Path left) => left.transform(Float64List.fromList([-1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 200, 0, 0, 1]));

  static final _headRect = Rect.fromCenter(center: const Offset(100, 98), width: 140, height: 128);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    canvas.scale(size.width / 200, size.height / 200);
    final coat = _coat;

    _behind(canvas);
    _body(canvas, coat);
    _neck(canvas);
    // 竖着的耳朵画在头后面，只露出头顶上那一截
    _earsBack(canvas, coat);

    // 头：和默认形象一样的团子脸，斑纹画在头里面
    final head = Path()..addOval(_headRect);
    canvas.drawPath(head, _fill(coat.fur));
    canvas.save();
    canvas.clipPath(head);
    _markings(canvas, coat);
    canvas.restore();
    canvas.drawPath(head, _stroke(Pop.ink, _outline));

    // 嘴筒
    final muzzle = Path()..addOval(Rect.fromCenter(center: const Offset(100, 134), width: 68, height: 46));
    _shape(canvas, muzzle, coat.light, outline: 3.5);

    // 头顶一撮毛和预设形象的记号：认得出是你。呆毛那张的一撮毛就是狗毛，跟着犬种的深色毛走
    if (breed != BreedArt.flag) {
      if (preset == AvatarPreset.ahoge) {
        final tuft = Path()
          ..moveTo(70, 44)
          ..quadraticBezierTo(100, 26, 130, 44)
          ..quadraticBezierTo(118, 60, 100, 56)
          ..quadraticBezierTo(82, 60, 70, 44)
          ..close();
        canvas.save();
        canvas.clipPath(head);
        canvas.drawPath(tuft, _fill(coat.dark));
        canvas.restore();
      } else {
        PresetArt.dogTuft(canvas, preset);
      }
    }
    PresetArt.mark(canvas, preset, 5, capped: breed == BreedArt.flag);

    // 垂着的耳朵画在头前面
    _earsFront(canvas, coat);
    _blushes(canvas);
    _eyes(canvas);
    _noseAndMouth(canvas);
    _front(canvas, coat);
  }

  // MARK: 身子

  void _body(Canvas c, _Coat coat) {
    final body = Path()
      ..moveTo(38, 208)
      ..cubicTo(38, 174, 64, 160, 100, 160)
      ..cubicTo(136, 160, 162, 174, 162, 208)
      ..close();
    _shape(c, body, coat.fur);
    _ellipse(c, const Offset(100, 200), 30, 22, _fill(coat.light));
    if (breed == BreedArt.mutt) {
      // 花斑也长到身上
      _ellipse(c, const Offset(140, 190), 13, 10, _fill(coat.dark), rotateDeg: -20);
      _ellipse(c, const Offset(58, 196), 9, 7, _fill(const Color(0xFF2E2E34)));
    }
  }

  /// 脖子上：项圈、工牌、围巾、领结；狼不戴（不认主人）
  void _neck(Canvas c) {
    switch (breed) {
      case BreedArt.wolf || BreedArt.tiangou || BreedArt.flag:
        return;
      case BreedArt.wangcai:
        // 红围巾，垂下来一角
        final scarf = Path()
          ..moveTo(62, 162)
          ..quadraticBezierTo(100, 186, 138, 162)
          ..lineTo(140, 174)
          ..quadraticBezierTo(100, 198, 60, 174)
          ..close();
        _shape(c, scarf, _red, outline: 3.5);
        final tail = Path()
          ..moveTo(122, 176)
          ..lineTo(136, 204)
          ..lineTo(118, 202)
          ..close();
        _shape(c, tail, _red, outline: 3.5);
        return;
      case BreedArt.single:
        // 领结：打扮好了也没人约
        final left = Path()
          ..moveTo(100, 172)
          ..lineTo(80, 160)
          ..lineTo(80, 184)
          ..close();
        _shape(c, left, _red, outline: 3.5);
        _shape(c, _mirror(left), _red, outline: 3.5);
        c.drawCircle(const Offset(100, 172), 6, _fill(_red));
        c.drawCircle(const Offset(100, 172), 6, _stroke(Pop.ink, 3.5));
        return;
      case BreedArt.shiba:
        // 工牌：蓝挂绳，白卡片
        c.drawPath(
            Path()
              ..moveTo(74, 162)
              ..lineTo(96, 190)
              ..moveTo(126, 162)
              ..lineTo(104, 190),
            _stroke(Pop.ink, 8));
        c.drawPath(
            Path()
              ..moveTo(74, 162)
              ..lineTo(96, 190)
              ..moveTo(126, 162)
              ..lineTo(104, 190),
            _stroke(Pop.rareBlue, 4));
        final card = RRect.fromRectAndRadius(const Rect.fromLTWH(86, 186, 28, 20), const Radius.circular(4));
        c.drawRRect(card, _fill(_white));
        c.drawRRect(card, _stroke(Pop.ink, 3));
        c.drawRect(const Rect.fromLTWH(90, 190, 8, 9), _fill(Pop.yellow));
        c.drawLine(const Offset(101, 192), const Offset(110, 192), _stroke(Pop.ink, 2));
        c.drawLine(const Offset(101, 198), const Offset(108, 198), _stroke(Pop.ink, 2));
        return;
      default:
        // 红项圈挂黄牌子
        final collar = Path()
          ..moveTo(66, 165)
          ..quadraticBezierTo(100, 182, 134, 165);
        c.drawPath(collar, _stroke(Pop.ink, 15));
        c.drawPath(collar, _stroke(_red, 9));
        c.drawCircle(const Offset(100, 181), 8.5, _fill(breed == BreedArt.wangcai ? _gold : Pop.yellow));
        c.drawCircle(const Offset(100, 181), 8.5, _stroke(Pop.ink, 3.5));
    }
  }

  // MARK: 斑纹（画在头里面，头的轮廓会裁掉多出来的）

  void _markings(Canvas c, _Coat coat) {
    switch (breed) {
      case BreedArt.corgi:
        // 额头一道白，往下连到两腮
        final blaze = Path()
          ..moveTo(92, 34)
          ..quadraticBezierTo(100, 30, 108, 34)
          ..quadraticBezierTo(104, 70, 112, 96)
          ..quadraticBezierTo(150, 118, 160, 170)
          ..lineTo(40, 170)
          ..quadraticBezierTo(50, 118, 88, 96)
          ..quadraticBezierTo(96, 70, 92, 34)
          ..close();
        c.drawPath(blaze, _fill(coat.light));
      case BreedArt.husky:
        // 白面具：下半张脸白的，额头一个尖，眼睛上面两块白眉
        final mask = Path()
          ..moveTo(30, 108)
          ..quadraticBezierTo(60, 92, 86, 98)
          ..lineTo(100, 66)
          ..lineTo(114, 98)
          ..quadraticBezierTo(140, 92, 170, 108)
          ..lineTo(170, 170)
          ..lineTo(30, 170)
          ..close();
        c.drawPath(mask, _fill(coat.light));
        for (final x in const [76.0, 124.0]) {
          _ellipse(c, Offset(x, 88), 9, 5, _fill(coat.light));
        }
      case BreedArt.shiba:
        // 柴犬的“里白”：两腮、嘴边奶白，眼睛上面两个白点
        _ellipse(c, const Offset(60, 132), 30, 24, _fill(coat.light));
        _ellipse(c, const Offset(140, 132), 30, 24, _fill(coat.light));
        for (final x in const [80.0, 120.0]) {
          _ellipse(c, Offset(x, 90), 7, 5, _fill(coat.light));
        }
      case BreedArt.collie:
        // 黑脸中间一道白，往下是白嘴筒
        final blaze = Path()
          ..moveTo(95, 30)
          ..lineTo(105, 30)
          ..quadraticBezierTo(108, 80, 116, 112)
          ..lineTo(84, 112)
          ..quadraticBezierTo(92, 80, 95, 30)
          ..close();
        c.drawPath(blaze, _fill(coat.light));
        _ellipse(c, const Offset(100, 140), 50, 30, _fill(coat.light));
      case BreedArt.mutt:
        // 花斑：左眼一圈棕色，右边脑门一块黑，脸上几个点
        _ellipse(c, const Offset(72, 108), 24, 22, _fill(coat.dark), rotateDeg: -10);
        _ellipse(c, const Offset(140, 60), 30, 22, _fill(const Color(0xFF2E2E34)), rotateDeg: 20);
        for (final (o, r) in const [(Offset(150, 120), 5.0), (Offset(46, 80), 4.0), (Offset(160, 96), 3.5)]) {
          c.drawCircle(o, r, _fill(coat.dark));
        }
      case BreedArt.retriever:
        // 浅色的脸颊，额头几撮卷毛
        _ellipse(c, const Offset(100, 132), 56, 34, _fill(coat.light));
        for (final x in const [86.0, 100.0, 114.0]) {
          c.drawArc(Rect.fromCenter(center: Offset(x, 52), width: 14, height: 12), 0.2, 2.6, false, _stroke(coat.dark, 3));
        }
      case BreedArt.wolf:
        // 浅色的两腮，额头一道深色
        final cheeks = Path()
          ..moveTo(30, 116)
          ..quadraticBezierTo(70, 104, 88, 120)
          ..lineTo(100, 140)
          ..lineTo(112, 120)
          ..quadraticBezierTo(130, 104, 170, 116)
          ..lineTo(170, 170)
          ..lineTo(30, 170)
          ..close();
        c.drawPath(cheeks, _fill(coat.light));
        final stripe = Path()
          ..moveTo(90, 34)
          ..lineTo(110, 34)
          ..lineTo(100, 78)
          ..close();
        c.drawPath(stripe, _fill(coat.dark));
      case BreedArt.chihuahua:
        _ellipse(c, const Offset(100, 136), 48, 30, _fill(coat.light));
      case BreedArt.tiangou:
        // 银白的毛，两腮白一圈
        _ellipse(c, const Offset(100, 138), 52, 30, _fill(coat.light));
      case BreedArt.flag || BreedArt.wangcai || BreedArt.single:
        // 和默认形象一样：右眼一圈深色毛
        _ellipse(c, const Offset(127, 110), 21, 19, _fill(coat.dark), rotateDeg: 12);
    }
  }

  // MARK: 耳朵

  void _earsBack(Canvas c, _Coat coat) {
    switch (_ears[breed]!) {
      case _Ears.pointed:
        _pointedEar(c, coat.fur, coat.earInner, left: true);
        _pointedEar(c, coat.fur, coat.earInner, left: false);
      case _Ears.huge:
        _hugeEar(c, coat, left: true);
        _hugeEar(c, coat, left: false);
      case _Ears.collie:
        _pointedEar(c, coat.fur, const Color(0xFF55555E), left: true);
        _foldedEarBase(c, coat.fur);
      case _Ears.mutt:
        _pointedEar(c, const Color(0xFF2E2E34), coat.earInner, left: false);
      case _Ears.floppy || _Ears.fluffy:
        break;
    }
  }

  void _earsFront(Canvas c, _Coat coat) {
    switch (_ears[breed]!) {
      case _Ears.floppy:
        _floppyEar(c, coat.earColor, coat.earInner, left: true);
        _floppyEar(c, coat.earColor, coat.earInner, left: false);
      case _Ears.fluffy:
        _fluffyEar(c, coat, left: true);
        _fluffyEar(c, coat, left: false);
      case _Ears.collie:
        _foldedEarFlap(c);
      case _Ears.mutt:
        _floppyEar(c, coat.dark, coat.earInner, left: true);
      case _Ears.pointed || _Ears.huge:
        break;
    }
  }

  /// 和默认形象一样的大垂耳
  void _floppyEar(Canvas c, Color color, Color inner, {required bool left}) {
    final ear = Path()
      ..moveTo(48, 58)
      ..cubicTo(20, 60, 8, 102, 20, 136)
      ..cubicTo(28, 156, 52, 146, 54, 122)
      ..cubicTo(56, 100, 62, 76, 48, 58)
      ..close();
    final inside = Path()
      ..moveTo(44, 74)
      ..cubicTo(28, 80, 22, 108, 28, 128)
      ..cubicTo(34, 140, 46, 134, 47, 118)
      ..cubicTo(48, 102, 52, 86, 44, 74)
      ..close();
    _shape(c, left ? ear : _mirror(ear), color);
    c.drawPath(left ? inside : _mirror(inside), _fill(inner));
  }

  /// 金毛：耳朵毛茸茸的，下沿是一圈波浪
  void _fluffyEar(Canvas c, _Coat coat, {required bool left}) {
    final ear = Path()
      ..moveTo(50, 56)
      ..cubicTo(22, 58, 10, 96, 16, 128)
      ..quadraticBezierTo(18, 142, 28, 140)
      ..quadraticBezierTo(32, 150, 42, 144)
      ..quadraticBezierTo(50, 150, 54, 138)
      ..cubicTo(58, 110, 64, 78, 50, 56)
      ..close();
    _shape(c, left ? ear : _mirror(ear), coat.dark);
    final wave = Path()
      ..moveTo(26, 100)
      ..quadraticBezierTo(30, 108, 26, 116)
      ..moveTo(38, 104)
      ..quadraticBezierTo(42, 112, 38, 120);
    c.drawPath(left ? wave : _mirror(wave), _stroke(coat.fur, 3));
  }

  /// 竖起来的三角耳
  void _pointedEar(Canvas c, Color color, Color inner, {required bool left}) {
    final ear = Path()
      ..moveTo(42, 72)
      ..quadraticBezierTo(30, 40, 38, 14)
      ..quadraticBezierTo(62, 24, 84, 42)
      ..close();
    final inside = Path()
      ..moveTo(48, 62)
      ..quadraticBezierTo(42, 44, 45, 28)
      ..quadraticBezierTo(60, 36, 72, 46)
      ..close();
    _shape(c, left ? ear : _mirror(ear), color);
    c.drawPath(left ? inside : _mirror(inside), _fill(inner));
  }

  /// 吉娃娃：又大又往两边支的耳朵
  void _hugeEar(Canvas c, _Coat coat, {required bool left}) {
    final ear = Path()
      ..moveTo(48, 70)
      ..quadraticBezierTo(14, 52, 2, 14)
      ..quadraticBezierTo(46, 14, 80, 40)
      ..close();
    final inside = Path()
      ..moveTo(50, 60)
      ..quadraticBezierTo(26, 46, 18, 24)
      ..quadraticBezierTo(46, 26, 68, 44)
      ..close();
    _shape(c, left ? ear : _mirror(ear), coat.fur);
    c.drawPath(left ? inside : _mirror(inside), _fill(coat.earInner));
  }

  /// 边牧：右耳竖着（画在头后面）……
  void _foldedEarBase(Canvas c, Color color) {
    final base = Path()
      ..moveTo(42, 72)
      ..quadraticBezierTo(36, 50, 46, 32)
      ..quadraticBezierTo(66, 30, 84, 42)
      ..close();
    _shape(c, _mirror(base), color);
  }

  /// ……耳尖往前折下来，盖在脑门上
  void _foldedEarFlap(Canvas c) {
    final flap = Path()
      ..moveTo(46, 34)
      ..quadraticBezierTo(30, 44, 32, 62)
      ..quadraticBezierTo(50, 54, 64, 38)
      ..close();
    _shape(c, _mirror(flap), const Color(0xFF45454D), outline: 3.5);
  }

  // MARK: 脸

  void _blushes(Canvas c) {
    for (final cx in const [54.0, 146.0]) {
      _ellipse(c, Offset(cx, 134), 12, 7, _fill(_blush.withValues(alpha: 0.9)));
      for (var i = 0; i < 3; i++) {
        final x = cx - 7 + i * 6;
        c.drawLine(Offset(x, 137), Offset(x + 4, 131), _stroke(_blushLine, 2));
      }
    }
  }

  void _eyes(Canvas c) {
    final ink = Pop.ink;
    for (final x in const [74.0, 126.0]) {
      switch (breed) {
        case BreedArt.wolf:
          // 狼：眼睛眯一点，酷
          _ellipse(c, Offset(x, 112), 11, 11, _fill(ink));
          c.drawCircle(Offset(x + 4, 108), 3.5, _fill(Pop.white));
          final lid = Path()
            ..moveTo(x - 14, 104)
            ..quadraticBezierTo(x, 98, x + 14, 106);
          c.drawPath(lid, _stroke(ink, 5));
        case BreedArt.husky:
          // 哈士奇：冰蓝色的眼睛，熬夜的黑眼圈
          _ellipse(c, Offset(x, 112), 11, 13.5, _fill(const Color(0xFF7FC8F0)));
          _ellipse(c, Offset(x, 112), 11, 13.5, _stroke(ink, 3));
          _ellipse(c, Offset(x, 113), 5, 6.5, _fill(ink));
          c.drawCircle(Offset(x + 3.5, 107), 3.2, _fill(Pop.white));
          c.drawArc(Rect.fromCenter(center: Offset(x, 122), width: 22, height: 10), 0.3, 2.5, false,
              _stroke(const Color(0xFF6E5A8C), 2.5));
        case BreedArt.chihuahua:
          // 吉娃娃：眼睛瞪得更大，水汪汪
          _ellipse(c, Offset(x, 112), 13, 15.5, _fill(ink));
          c.drawCircle(Offset(x + 4.5, 105.5), 5.5, _fill(Pop.white));
          c.drawCircle(Offset(x - 4, 118), 2.6, _fill(Pop.white));
          c.drawCircle(Offset(x + 5, 117), 1.8, _fill(Pop.white));
        default:
          _ellipse(c, Offset(x, 112), 11, 13.5, _fill(ink));
          c.drawCircle(Offset(x + 4, 106.5), 4.5, _fill(Pop.white));
          c.drawCircle(Offset(x - 3.5, 117.5), 2, _fill(Pop.white));
      }
    }
    if (breed == BreedArt.shiba) {
      // 社畜：眼袋
      for (final x in const [74.0, 126.0]) {
        c.drawArc(Rect.fromCenter(center: Offset(x, 124), width: 20, height: 8), 0.3, 2.5, false,
            _stroke(const Color(0xFF9A5A2A), 2.5));
      }
    }
    PresetArt.brows(c, preset, 5);
  }

  void _noseAndMouth(Canvas c) {
    final ink = Pop.ink;
    final nose = Path()
      ..moveTo(87, 119)
      ..quadraticBezierTo(100, 111, 113, 119)
      ..quadraticBezierTo(113, 126, 100, 131)
      ..quadraticBezierTo(87, 126, 87, 119)
      ..close();
    c.drawPath(nose, _fill(ink));
    _ellipse(c, const Offset(95, 118), 4.5, 2.6, _fill(Pop.white));
    switch (breed) {
      case BreedArt.wolf:
        // 歪嘴一笑
        c.drawPath(
            Path()
              ..moveTo(100, 130)
              ..lineTo(100, 135)
              ..quadraticBezierTo(110, 142, 118, 132),
            _stroke(ink, 4));
      case BreedArt.retriever:
        // 嘴里叼着一个小人（叼回来的自己）
        c.drawPath(
            Path()
              ..moveTo(100, 130)
              ..lineTo(100, 135)
              ..quadraticBezierTo(92, 143, 85, 136)
              ..moveTo(100, 135)
              ..quadraticBezierTo(108, 143, 115, 136),
            _stroke(ink, 4));
        _tinyHuman(c, const Offset(100, 149));
      case BreedArt.tiangou:
        // 张嘴“啊呜”，嘴边掉着月亮渣
        final mouth = Path()..addOval(Rect.fromCenter(center: const Offset(100, 141), width: 18, height: 14));
        _shape(c, mouth, const Color(0xFFB5304A), outline: 3.5);
        for (final (o, r) in const [(Offset(119, 150), 3.5), (Offset(126, 143), 2.6), (Offset(82, 151), 3.0)]) {
          c.drawCircle(o, r, _fill(_moon));
          c.drawCircle(o, r, _stroke(Pop.ink, 2));
        }
      case BreedArt.chihuahua:
        // 抿着嘴，抖
        c.drawPath(
            Path()
              ..moveTo(88, 140)
              ..quadraticBezierTo(94, 135, 100, 140)
              ..quadraticBezierTo(106, 145, 112, 140),
            _stroke(ink, 4));
      default:
        c.drawPath(
            Path()
              ..moveTo(100, 130)
              ..lineTo(100, 135)
              ..quadraticBezierTo(92, 143, 85, 136)
              ..moveTo(100, 135)
              ..quadraticBezierTo(108, 143, 115, 136),
            _stroke(ink, 4));
        if (breed == BreedArt.corgi || breed == BreedArt.collie || breed == BreedArt.mutt) {
          // 开心得吐舌头
          final tongue = Path()
            ..moveTo(93, 139)
            ..lineTo(107, 139)
            ..lineTo(107, 149)
            ..arcToPoint(const Offset(93, 149), radius: const Radius.circular(7))
            ..close();
          _shape(c, tongue, _tongue, outline: 3);
        }
    }
  }

  /// 金毛嘴里叼的小人：穿亮黄卫衣的你（默认形象就是黄卫衣），被叼回来了，挥着手
  void _tinyHuman(Canvas c, Offset at) {
    final arms = Path()
      ..moveTo(at.dx - 7, at.dy + 10)
      ..lineTo(at.dx - 15, at.dy + 2)
      ..moveTo(at.dx + 7, at.dy + 10)
      ..lineTo(at.dx + 15, at.dy + 2);
    c.drawPath(arms, _stroke(Pop.ink, 6));
    c.drawPath(arms, _stroke(Pop.yellow, 2.5));
    final legs = Path()
      ..moveTo(at.dx - 4, at.dy + 18)
      ..lineTo(at.dx - 5, at.dy + 26)
      ..moveTo(at.dx + 4, at.dy + 18)
      ..lineTo(at.dx + 5, at.dy + 26);
    c.drawPath(legs, _stroke(Pop.ink, 4.5));
    final hoodie = RRect.fromRectAndRadius(Rect.fromCenter(center: at + const Offset(0, 13), width: 17, height: 14), const Radius.circular(5));
    c.drawRRect(hoodie, _fill(Pop.yellow));
    c.drawRRect(hoodie, _stroke(Pop.ink, 3));
    c.drawCircle(at, 7.5, _fill(const Color(0xFFFFD9B8)));
    c.drawCircle(at, 7.5, _stroke(Pop.ink, 3));
    c.drawCircle(at + const Offset(-2.5, 0.5), 1.3, _fill(Pop.ink));
    c.drawCircle(at + const Offset(2.5, 0.5), 1.3, _fill(Pop.ink));
  }

  // MARK: 背后和前面的道具

  /// 画在狗身后的：月亮、星星
  void _behind(Canvas c) {
    switch (breed) {
      case BreedArt.wolf:
        // 背后一轮满月，几道风
        c.drawCircle(const Offset(150, 46), 34, _fill(_moon));
        c.drawCircle(const Offset(150, 46), 34, _stroke(Pop.ink, 4));
        for (final (o, r) in const [(Offset(140, 36), 5.0), (Offset(160, 58), 4.0)]) {
          c.drawCircle(o, r, _fill(const Color(0xFFF2D77E)));
        }
        for (final y in const [150.0, 162.0]) {
          c.drawLine(Offset(6, y), Offset(28, y - 4), _stroke(Pop.ink, 3.5));
        }
      case BreedArt.husky:
        // 半夜：弯月和星星
        final moon = Path.combine(
          PathOperation.difference,
          Path()..addOval(Rect.fromCircle(center: const Offset(182, 44), radius: 15)),
          Path()..addOval(Rect.fromCircle(center: const Offset(190, 37), radius: 12)),
        );
        _shape(c, moon, _moon, outline: 3.5);
        _star(c, const Offset(22, 28), 8, _moon);
      case BreedArt.tiangou:
        // 中秋的月亮，被咬了一口
        final moon = Path()..addOval(Rect.fromCircle(center: const Offset(160, 32), radius: 26));
        final bite = Path()
          ..addOval(Rect.fromCircle(center: const Offset(187, 24), radius: 10))
          ..addOval(Rect.fromCircle(center: const Offset(185, 42), radius: 8));
        final bitten = Path.combine(PathOperation.difference, moon, bite);
        _shape(c, bitten, _moon, outline: 4);
        for (final (o, r) in const [(Offset(150, 24), 4.5), (Offset(162, 44), 3.5)]) {
          c.drawCircle(o, r, _fill(const Color(0xFFF2D77E)));
        }
      default:
        break;
    }
  }

  /// 画在最前面的：手机、手柄、旗子、玫瑰……
  void _front(Canvas c, _Coat coat) {
    switch (breed) {
      case BreedArt.corgi:
        _phone(c, const Offset(62, 170), play: true);
        _paws(c, coat);
        // 停不下来：脚下速度线
        for (final (a, b) in const [(Offset(150, 186), Offset(176, 186)), (Offset(156, 196), Offset(186, 196))]) {
          c.drawLine(a, b, _stroke(Pop.ink, 3.5));
        }
      case BreedArt.husky:
        // 拆家：枕头毛在飞
        for (final (o, deg) in const [(Offset(30, 170), -30.0), (Offset(172, 172), 25.0), (Offset(160, 140), 60.0)]) {
          _feather(c, o, deg);
        }
      case BreedArt.chihuahua:
        // 发抖：两边的抖动线，额头一滴汗；手机一直在响
        for (final left in const [true, false]) {
          final x = left ? 14.0 : 186.0;
          final d = left ? 1.0 : -1.0;
          c.drawPath(
              Path()
                ..moveTo(x, 84)
                ..lineTo(x + 6 * d, 92)
                ..lineTo(x, 100)
                ..lineTo(x + 6 * d, 108),
              _stroke(Pop.ink, 3.5));
        }
        final drop = Path()
          ..moveTo(150, 62)
          ..quadraticBezierTo(142, 74, 150, 78)
          ..quadraticBezierTo(158, 74, 150, 62)
          ..close();
        _shape(c, drop, _screen, outline: 3);
        _phone(c, const Offset(140, 172), badge: true);
        _paws(c, coat);
      case BreedArt.shiba:
        // 下班了还在回“收到”
        _bubble(c, const Rect.fromLTWH(136, 14, 56, 34), dots: true);
      case BreedArt.collie:
        _controller(c, const Offset(100, 186));
      case BreedArt.mutt:
        // 三样都沾：短视频、游戏、聊天
        _miniPlay(c, const Offset(28, 40));
        _miniPad(c, const Offset(172, 150));
        _bubble(c, const Rect.fromLTWH(150, 14, 40, 28), dots: true);
      case BreedArt.retriever:
        _sparkle(c, const Offset(150, 150), 7);
        _sparkle(c, const Offset(46, 156), 5);
      case BreedArt.flag:
        // 派对帽 + 倒下的小旗
        final hat = Path()
          ..moveTo(78, 36)
          ..lineTo(100, -4)
          ..lineTo(122, 36)
          ..close();
        _shape(c, hat, Pop.yellow, outline: 4);
        for (final y in const [14.0, 26.0]) {
          c.drawLine(Offset(100 - (36 - y) * 0.5, y), Offset(100 + (36 - y) * 0.5, y), _stroke(_red, 4));
        }
        c.drawCircle(const Offset(100, -2), 6, _fill(_red));
        // 手里的小旗：杆子折了，旗子耷拉下来
        final pole = Path()
          ..moveTo(164, 204)
          ..lineTo(171, 146)
          ..lineTo(196, 164);
        c.drawPath(pole, _stroke(Pop.ink, 9));
        c.drawPath(pole, _stroke(const Color(0xFFC98E34), 4));
        final flag = Path()
          ..moveTo(176, 150)
          ..lineTo(196, 164)
          ..lineTo(178, 192)
          ..close();
        _shape(c, flag, _red, outline: 3);
        for (final (a, b) in const [(Offset(162, 140), Offset(166, 145)), (Offset(173, 136), Offset(173, 142)), (Offset(182, 142), Offset(178, 146))]) {
          c.drawLine(a, b, _stroke(Pop.ink, 3));
        }
        c.drawCircle(const Offset(164, 184), 10, _fill(coat.fur));
        c.drawCircle(const Offset(164, 184), 10, _stroke(Pop.ink, 3.5));
      case BreedArt.wangcai:
        // 铜钱和红包
        _coin(c, const Offset(36, 46));
        final envelope = RRect.fromRectAndRadius(const Rect.fromLTWH(140, 150, 30, 40), const Radius.circular(5));
        c.drawRRect(envelope, _fill(_red));
        c.drawRRect(envelope, _stroke(Pop.ink, 3.5));
        c.drawCircle(const Offset(155, 166), 6, _fill(_gold));
        c.drawCircle(const Offset(155, 166), 6, _stroke(Pop.ink, 2.5));
      case BreedArt.single:
        _rose(c, const Offset(58, 186));
        _brokenHeart(c, const Offset(160, 40));
      case BreedArt.tiangou:
        _phone(c, const Offset(140, 172));
        _paws(c, coat);
      case BreedArt.wolf:
        break;
    }
  }

  void _paws(Canvas c, _Coat coat) {
    for (final o in const [Offset(52, 188), Offset(148, 188)]) {
      c.drawCircle(o, 10, _fill(coat.fur));
      c.drawCircle(o, 10, _stroke(Pop.ink, 3.5));
    }
  }

  /// 亮着屏的手机：[play] 屏幕上一个播放键（短视频），[badge] 角上一个红点（一直响）
  void _phone(Canvas c, Offset at, {bool play = false, bool badge = false}) {
    c.save();
    c.translate(at.dx, at.dy);
    c.rotate((at.dx < 100 ? -14 : 12) * math.pi / 180);
    final phone = RRect.fromRectAndRadius(const Rect.fromLTWH(-15, -26, 30, 48), const Radius.circular(6));
    c.drawRRect(phone, _fill(Pop.ink));
    c.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(-11, -21, 22, 36), const Radius.circular(3)), _fill(_screen));
    if (play) {
      c.drawPath(
          Path()
            ..moveTo(-4, -10)
            ..lineTo(7, -3)
            ..lineTo(-4, 4)
            ..close(),
          _fill(Pop.white));
    }
    if (badge) {
      c.drawCircle(const Offset(14, -26), 8, _fill(_red));
      c.drawCircle(const Offset(14, -26), 8, _stroke(Pop.ink, 2.5));
      for (final (a, b) in const [(Offset(-22, -30), Offset(-28, -36)), (Offset(24, -14), Offset(31, -16))]) {
        c.drawLine(a, b, _stroke(Pop.ink, 3.5));
      }
    }
    c.restore();
  }

  void _feather(Canvas c, Offset at, double deg) {
    c.save();
    c.translate(at.dx, at.dy);
    c.rotate(deg * math.pi / 180);
    final f = Path()
      ..moveTo(0, -14)
      ..quadraticBezierTo(9, 0, 0, 14)
      ..quadraticBezierTo(-9, 0, 0, -14)
      ..close();
    _shape(c, f, _white, outline: 3);
    c.drawLine(const Offset(0, -10), const Offset(0, 12), _stroke(Pop.ink, 2));
    c.restore();
  }

  /// 圆角消息气泡；[dots] 里面三个点（正在输入），不然是空的
  void _bubble(Canvas c, Rect r, {bool dots = false}) {
    final bubble = Path()
      ..addRRect(RRect.fromRectAndRadius(r, const Radius.circular(12)))
      ..moveTo(r.left + 10, r.bottom - 2)
      ..lineTo(r.left + 2, r.bottom + 10)
      ..lineTo(r.left + 20, r.bottom - 2);
    _shape(c, bubble, _white, outline: 3.5);
    if (dots) {
      for (var i = 0; i < 3; i++) {
        c.drawCircle(Offset(r.left + r.width * (0.3 + i * 0.2), r.center.dy), 3.2, _fill(Pop.ink));
      }
    }
  }

  void _controller(Canvas c, Offset at) {
    final pad = Path()
      ..moveTo(at.dx - 36, at.dy - 8)
      ..quadraticBezierTo(at.dx - 36, at.dy - 20, at.dx - 22, at.dy - 20)
      ..lineTo(at.dx + 22, at.dy - 20)
      ..quadraticBezierTo(at.dx + 36, at.dy - 20, at.dx + 36, at.dy - 8)
      ..quadraticBezierTo(at.dx + 40, at.dy + 16, at.dx + 26, at.dy + 16)
      ..quadraticBezierTo(at.dx + 16, at.dy + 16, at.dx + 12, at.dy + 6)
      ..lineTo(at.dx - 12, at.dy + 6)
      ..quadraticBezierTo(at.dx - 16, at.dy + 16, at.dx - 26, at.dy + 16)
      ..quadraticBezierTo(at.dx - 40, at.dy + 16, at.dx - 36, at.dy - 8)
      ..close();
    _shape(c, pad, const Color(0xFF55555E), outline: 4);
    // 十字键和两个按钮
    c.drawRect(Rect.fromCenter(center: at + const Offset(-20, -6), width: 14, height: 5), _fill(Pop.white));
    c.drawRect(Rect.fromCenter(center: at + const Offset(-20, -6), width: 5, height: 14), _fill(Pop.white));
    c.drawCircle(at + const Offset(16, -10), 4, _fill(_red));
    c.drawCircle(at + const Offset(24, -3), 4, _fill(Pop.yellow));
    for (final o in const [Offset(-48, 4), Offset(48, 4)]) {
      c.drawCircle(at + o, 10, _fill(_coat.fur));
      c.drawCircle(at + o, 10, _stroke(Pop.ink, 3.5));
    }
  }

  void _miniPlay(Canvas c, Offset at) {
    final box = RRect.fromRectAndRadius(Rect.fromCenter(center: at, width: 30, height: 24), const Radius.circular(6));
    c.drawRRect(box, _fill(_red));
    c.drawRRect(box, _stroke(Pop.ink, 3));
    c.drawPath(
        Path()
          ..moveTo(at.dx - 4, at.dy - 6)
          ..lineTo(at.dx + 7, at.dy)
          ..lineTo(at.dx - 4, at.dy + 6)
          ..close(),
        _fill(Pop.white));
  }

  void _miniPad(Canvas c, Offset at) {
    final pad = RRect.fromRectAndRadius(Rect.fromCenter(center: at, width: 34, height: 20), const Radius.circular(10));
    c.drawRRect(pad, _fill(const Color(0xFF55555E)));
    c.drawRRect(pad, _stroke(Pop.ink, 3));
    c.drawCircle(at + const Offset(7, -2), 2.6, _fill(Pop.yellow));
    c.drawRect(Rect.fromCenter(center: at + const Offset(-8, 0), width: 9, height: 3), _fill(Pop.white));
    c.drawRect(Rect.fromCenter(center: at + const Offset(-8, 0), width: 3, height: 9), _fill(Pop.white));
  }

  void _coin(Canvas c, Offset at) {
    c.drawCircle(at, 16, _fill(_gold));
    c.drawCircle(at, 16, _stroke(Pop.ink, 3.5));
    c.drawRect(Rect.fromCenter(center: at, width: 10, height: 10), _fill(const Color(0xFFB57E10)));
    c.drawRect(Rect.fromCenter(center: at, width: 10, height: 10), _stroke(Pop.ink, 2.5));
  }

  void _rose(Canvas c, Offset at) {
    c.drawLine(at + const Offset(0, -10), at + const Offset(6, 22), _stroke(Pop.ink, 6));
    c.drawLine(at + const Offset(0, -10), at + const Offset(6, 22), _stroke(const Color(0xFF4CAF50), 3));
    final leaf = Path()
      ..moveTo(at.dx + 3, at.dy + 8)
      ..quadraticBezierTo(at.dx + 16, at.dy + 2, at.dx + 18, at.dy + 12)
      ..quadraticBezierTo(at.dx + 8, at.dy + 14, at.dx + 3, at.dy + 8)
      ..close();
    _shape(c, leaf, const Color(0xFF4CAF50), outline: 2.5);
    c.drawCircle(at + const Offset(0, -16), 11, _fill(_red));
    c.drawCircle(at + const Offset(0, -16), 11, _stroke(Pop.ink, 3.5));
    c.drawArc(Rect.fromCircle(center: at + const Offset(0, -16), radius: 5), 0.5, 4, false, _stroke(Pop.ink, 2));
    c.drawCircle(at + const Offset(-10, 14), 10, _fill(_coat.fur));
    c.drawCircle(at + const Offset(-10, 14), 10, _stroke(Pop.ink, 3.5));
  }

  void _brokenHeart(Canvas c, Offset at) {
    final heart = Path()
      ..moveTo(at.dx, at.dy + 14)
      ..cubicTo(at.dx - 24, at.dy - 2, at.dx - 14, at.dy - 20, at.dx, at.dy - 8)
      ..cubicTo(at.dx + 14, at.dy - 20, at.dx + 24, at.dy - 2, at.dx, at.dy + 14)
      ..close();
    _shape(c, heart, const Color(0xFFFF8FA8), outline: 3.5);
    c.drawPath(
        Path()
          ..moveTo(at.dx, at.dy - 8)
          ..lineTo(at.dx - 4, at.dy - 1)
          ..lineTo(at.dx + 3, at.dy + 4)
          ..lineTo(at.dx, at.dy + 12),
        _stroke(Pop.ink, 3));
  }

  void _sparkle(Canvas c, Offset at, double r) {
    final p = Path()
      ..moveTo(at.dx, at.dy - r * 2)
      ..quadraticBezierTo(at.dx + r * 0.3, at.dy - r * 0.3, at.dx + r * 2, at.dy)
      ..quadraticBezierTo(at.dx + r * 0.3, at.dy + r * 0.3, at.dx, at.dy + r * 2)
      ..quadraticBezierTo(at.dx - r * 0.3, at.dy + r * 0.3, at.dx - r * 2, at.dy)
      ..quadraticBezierTo(at.dx - r * 0.3, at.dy - r * 0.3, at.dx, at.dy - r * 2)
      ..close();
    _shape(c, p, Pop.yellow, outline: 2.5);
  }

  void _star(Canvas c, Offset at, double r, Color fill) {
    final p = Path();
    for (var i = 0; i < 10; i++) {
      final a = -math.pi / 2 + i * math.pi / 5;
      final rr = i.isEven ? r : r * 0.45;
      final pt = at + Offset(math.cos(a) * rr, math.sin(a) * rr);
      i == 0 ? p.moveTo(pt.dx, pt.dy) : p.lineTo(pt.dx, pt.dy);
    }
    p.close();
    _shape(c, p, fill, outline: 2.5);
  }

  @override
  bool shouldRepaint(BreedArtPainter old) => old.breed != breed || old.preset != preset;
}
