import 'dart:async';
import 'dart:math' as math;

import 'package:avatar_engine/avatar_engine.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:pop_ui/pop_ui.dart';
import 'package:series_share/series_share.dart';

import '../../core/app_state.dart';
import '../../core/models.dart';
import '../../core/scene.dart';
import '../../widgets/common.dart';
import '../../widgets/weather_avatars.dart';

/// 晒天气：三种 3:4 的卡，能存相册、发给朋友（卡片包在 RepaintBoundary 里，保存、分享时截成图片）。
/// - 天气卡（需求文档 P1）：形象 + 吐槽 + 当天天气
/// - 异地对比卡（第二版，2026-12-01）：同一个你，在两个城市各是什么样，只写官方数据，不带吐槽
/// - 天气明信片（第二版，2026-12-01）：这个城市此刻的天气和你，加一句自己写的话
/// 严肃模式（黄色及以上预警）下都不生成：预警期间不晒卡；对比的城市也不能是在预警里的。
class WeatherCardPage extends StatefulWidget {
  /// [exporter]、[now] 只在测试里传
  const WeatherCardPage({
    super.key,
    required this.locationId,
    this.exporter = const DefaultCardExporter(appName: '什么鬼天气', filePrefix: 'shenmetianqi'),
    this.now,
  });

  final String locationId;
  final CardExporter exporter;
  final DateTime? now;

  /// 写进图片隐式标识的生成合成服务提供者：先写 App 名，公司和备案号定了再换
  static const aigcProducer = '什么鬼天气';

  @override
  State<WeatherCardPage> createState() => _WeatherCardPageState();
}

/// 晒哪种卡
enum CardKind { weather, compare, postcard }

class _WeatherCardPageState extends State<WeatherCardPage> {
  final GlobalKey _cardKey = GlobalKey();
  final GlobalKey _shareKey = GlobalKey();
  final _message = TextEditingController();
  bool _busy = false;
  bool _saved = false;
  CardKind _kind = CardKind.weather;

  /// 对比卡的另一个城市
  String? _other;

  /// 明信片上那句话最多几个字
  static const maxMessage = 20;

  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  void _pickKind(CardKind k) {
    setState(() {
      _kind = k;
      _saved = false;
    });
  }

  /// 能拿来对比的城市：关注的其他城市里，天气取到了、又不在预警里的
  List<City> _compareCandidates(AppState state) =>
      [for (final c in state.cities) if (c.locationId != widget.locationId) c];

  void _pickOther(City c) {
    setState(() {
      _other = c.locationId;
      _saved = false;
    });
    unawaited(AppScope.read(context).loadWeather(c));
  }

  /// 出错时的提示：浮在两个按钮上面，不挡住按钮
  void _notify(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(msg),
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.fromLTRB(28, 0, 28, 104),
      ));
  }

  /// 导出成功返回 true
  Future<bool> _export(Future<void> Function(Uint8List png) action, {required String failed}) async {
    if (_busy) return false;
    setState(() => _busy = true);
    final aiAvatar = AppScope.read(context).avatar != null;
    try {
      var png = await widget.exporter.capture(_cardKey);
      // 导入的照片形象是 AI 生成的：导出的图片文件里还要写上隐式标识
      if (aiAvatar) png = AigcLabel.embed(png, producer: WeatherCardPage.aigcProducer);
      await action(png);
      if (mounted) unawaited(AppScope.read(context).analytics.record('card_shared'));
      return true;
    } on CardExportException catch (e) {
      _notify(e.message);
    } on PlatformException {
      _notify(failed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    return false;
  }

  /// 存好了就把按钮改成“已保存到相册”，不用弹提示挡住旁边的分享按钮
  Future<void> _save() async {
    if (await _export(widget.exporter.save, failed: '没存上，稍后再试') && mounted) setState(() => _saved = true);
  }

  Future<void> _share() {
    // iPad 的分享面板要从按钮的位置弹出
    final box = _shareKey.currentContext?.findRenderObject() as RenderBox?;
    final origin = box == null ? null : box.localToGlobal(Offset.zero) & box.size;
    return _export((png) => widget.exporter.share(png, origin: origin), failed: '分享面板没打开，稍后再试');
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final city = state.cities.where((c) => c.locationId == widget.locationId).firstOrNull;
    final w = state.weatherOf(widget.locationId);

    final Widget body;
    if (city == null || w == null) {
      body = const _Notice('天气还没加载好，回首页刷新一下再来晒。');
    } else if (w.serious) {
      body = const _Notice('预警期间不生成带吐槽的卡片，注意安全。\n预警原文在首页，可以直接告诉家人。');
    } else {
      final now = widget.now ?? DateTime.now();
      final others = _compareCandidates(state);
      final otherCity = others.where((c) => c.locationId == _other).firstOrNull ?? others.firstOrNull;
      final otherWeather = otherCity == null ? null : state.weatherOf(otherCity.locationId);
      if (otherCity != null && otherWeather == null && state.errorOf(otherCity.locationId) == null) {
        // 对比的城市还没取过天气：取一下（取到了页面会刷新）
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) AppScope.read(context).loadWeather(otherCity);
        });
      }

      Widget card(double width) => switch (_kind) {
            CardKind.weather => WeatherCard(city: city, weather: w, now: now, width: width),
            CardKind.compare => otherCity == null
                ? const _CardHint('再关注一个城市，就能对比两地的天气')
                : otherWeather == null
                    ? const _CardHint('正在取另一个城市的天气…')
                    : otherWeather.serious
                        ? _CardHint('${otherCity.name}正在预警，换个城市对比吧')
                        : CompareCard(
                            a: city, aw: w, b: otherCity, bw: otherWeather, now: now, width: width),
            CardKind.postcard => PostcardCard(city: city, weather: w, now: now, width: width, message: _message.text.trim()),
          };

      body = Column(
        children: [
          _KindSwitch(selected: _kind, onSelect: _pickKind),
          const SizedBox(height: 12),
          if (_kind == CardKind.compare && others.length > 1) ...[
            SizedBox(
              height: 36,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  for (final c in others)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(c.name),
                        selected: c.locationId == otherCity?.locationId,
                        onSelected: (_) => _pickOther(c),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 10),
          ],
          if (_kind == CardKind.postcard) ...[
            TextField(
              controller: _message,
              maxLength: maxMessage,
              onChanged: (_) => setState(() => _saved = false),
              style: const TextStyle(color: Pop.white, fontWeight: FontWeight.w700),
              decoration: InputDecoration(
                hintText: '写一句话（可以不写），比如“这边降温了”',
                hintStyle: TextStyle(color: Pop.white.withAlpha(140)),
                counterStyle: TextStyle(color: Pop.white.withAlpha(160)),
                isDense: true,
                enabledBorder: const UnderlineInputBorder(borderSide: BorderSide(color: Pop.white)),
                focusedBorder: const UnderlineInputBorder(borderSide: BorderSide(color: Pop.yellow, width: 2)),
              ),
            ),
            const SizedBox(height: 6),
          ],
          Expanded(
            child: Center(
              child: AspectRatio(
                aspectRatio: 3 / 4,
                child: RepaintBoundary(
                  key: _cardKey,
                  // 深色底：导出的图片四角是深色，不是透明（发到微信会变黑或变白）
                  child: LayoutBuilder(
                    builder: (_, c) => ColoredBox(color: Pop.ink, child: card(c.maxWidth)),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Pop.white,
                    side: const BorderSide(color: Pop.white, width: Pop.stroke),
                    minimumSize: const Size.fromHeight(54),
                    shape: const StadiumBorder(),
                    textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
                  ),
                  onPressed: _busy ? null : _save,
                  child: Text(_saved ? '已保存到相册' : '保存图片'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: PopButton(key: _shareKey, label: '晒给朋友', height: 54, onPressed: _busy ? null : _share),
              ),
            ],
          ),
        ],
      );
    }

    return Scaffold(
      backgroundColor: Pop.ink,
      appBar: AppBar(
        backgroundColor: Pop.ink,
        systemOverlayStyle: SystemUiOverlayStyle.light,
        foregroundColor: Pop.white,
        title: const Text('晒天气', style: TextStyle(color: Pop.white, fontSize: 16, fontWeight: FontWeight.w900)),
        centerTitle: true,
        leading: IconButton(tooltip: '关闭', icon: const Icon(Icons.close), onPressed: () => context.pop()),
      ),
      body: SafeArea(child: Padding(padding: const EdgeInsets.fromLTRB(28, 4, 28, 24), child: body)),
    );
  }
}

/// 天气卡本身（3:4）：城市和日期、温度、形象和吐槽、四张决策卡的结论、来源。截图用，里面不放按钮。
/// 天气数字照搬数据源（按用户选的温度单位换算），写明“天气服务由和风天气驱动”和实况时间；吐槽是人工写的。
/// 用了导入的照片形象（AI 生成）时，右下角标“AI生成”，文字高度不低于卡片宽的 5%。
class WeatherCard extends StatelessWidget {
  const WeatherCard({super.key, required this.city, required this.weather, required this.now, required this.width});

  final City city;
  final WeatherData weather;
  final DateTime now;

  /// 卡片宽度：AI 标识的字号按它算
  final double width;

  static const _weekdays = ['一', '二', '三', '四', '五', '六', '日'];

  /// 决策卡在天气卡上的短名字
  static const shortTitles = {'umbrella': '伞', 'long_johns': '秋裤', 'car_wash': '洗车', 'laundry': '晾衣'};

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final unit = state.tempUnit;
    final w = weather;
    final obs = w.obsTime == null ? null : DateTime.tryParse(w.obsTime!)?.toLocal();
    final date = '${now.month} 月 ${now.day} 日 周${_weekdays[now.weekday - 1]}${obs == null ? '' : ' · ${hm(obs)} 实况'}';
    final range = w.todayMax == null ? '' : ' · ${unit.deg(w.todayMin!)}～${unit.deg(w.todayMax!)}';

    return Container(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
      decoration: BoxDecoration(
        color: sceneColor(w.cond, w.outfitKey),
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: Pop.ink, width: 6),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(city.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900, height: 1.15)),
                    const SizedBox(height: 2),
                    Text(date, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                  ],
                ),
              ),
              Text(unit.deg(w.temp), style: const TextStyle(fontSize: 46, fontWeight: FontWeight.w900, height: 1)),
            ],
          ),
          const SizedBox(height: 10),
          Expanded(
            child: Container(
              width: double.infinity,
              decoration: BoxDecoration(
                color: Pop.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: Pop.ink, width: Pop.stroke),
              ),
              clipBehavior: Clip.antiAlias,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    flex: 11,
                    child: LayoutBuilder(
                      builder: (_, c) => Align(
                        alignment: Alignment.bottomCenter,
                        child: MyWeatherAvatar(
                          temp: weatherTempFromKey(w.outfitKey),
                          cond: weatherCondFromKey(w.cond),
                          solarTerm: SolarTerm.byName(w.solarTerm),
                          size: math.min(c.maxWidth, c.maxHeight),
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    flex: 9,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(0, 10, 10, 10),
                      child: Center(
                        child: Container(
                          padding: const EdgeInsets.all(10),
                          decoration: Pop.card(radius: 14, shadow: false),
                          child: Text(
                            w.quip ?? w.outfitLabel,
                            maxLines: 5,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 13, height: 1.35, fontWeight: FontWeight.w800),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text('${w.text} · 体感 ${unit.deg(w.feelsLike)}$range',
              maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          Row(
            children: [
              // 卡上还是原来四张（和桌面小组件一样），首页多出来的通勤、跑步不上卡
              for (final (i, key) in shortTitles.keys.indexed) ...[
                if (i > 0) const SizedBox(width: 6),
                Expanded(child: _DecisionChip(title: shortTitles[key]!, decision: w.decision(key))),
              ],
            ],
          ),
          const SizedBox(height: 10),
          // 导入的照片形象是 AI 生成的，右下角标“AI生成”；还没上架，没有下载二维码，先放 App 图标
          CardFooter(width: width),
        ],
      ),
    );
  }
}

/// 决策卡的结论：要行动的（带伞、穿秋裤、洗车、晾衣）用黄底
class _DecisionChip extends StatelessWidget {
  const _DecisionChip({required this.title, required this.decision});

  final String title;
  final Decision decision;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 28,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: decision.isAction ? Pop.yellow : Pop.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Pop.ink, width: 2),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text('$title ${decision.label}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w900)),
      ),
    );
  }
}

/// 三种卡切换：天气卡 / 异地对比 / 明信片
class _KindSwitch extends StatelessWidget {
  const _KindSwitch({required this.selected, required this.onSelect});

  final CardKind selected;
  final ValueChanged<CardKind> onSelect;

  static const _labels = {CardKind.weather: '天气卡', CardKind.compare: '异地对比', CardKind.postcard: '明信片'};

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (final k in CardKind.values) ...[
          if (k != CardKind.weather) const SizedBox(width: 8),
          Expanded(
            child: Semantics(
              button: true,
              selected: k == selected,
              child: GestureDetector(
                onTap: () => onSelect(k),
                child: Container(
                  height: 38,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: k == selected ? Pop.yellow : Colors.transparent,
                    borderRadius: BorderRadius.circular(19),
                    border: Border.all(color: k == selected ? Pop.yellow : Pop.white, width: 2),
                  ),
                  child: Text(_labels[k]!,
                      style: TextStyle(color: k == selected ? Pop.ink : Pop.white, fontWeight: FontWeight.w900)),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// 卡片的位置上还画不出卡时的一句话
class _CardHint extends StatelessWidget {
  const _CardHint(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Text(text, textAlign: TextAlign.center, style: const TextStyle(color: Pop.white, fontSize: 15, fontWeight: FontWeight.w700)),
      ),
    );
  }
}

/// 卡片底下一行：App 名、和风的来源、AI 标识（用了导入的照片形象时）、App 图标。三种卡共用
class CardFooter extends StatelessWidget {
  const CardFooter({super.key, required this.width});

  final double width;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return Container(
      padding: const EdgeInsets.only(top: 10),
      decoration: const BoxDecoration(border: Border(top: BorderSide(color: Pop.ink, width: 2))),
      child: Row(
        children: [
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('什么鬼天气', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
                // 和风要求：用了它的数据就要写明
                Text(QWeatherCredit.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 10)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (state.avatar != null) ...[
            // 导入的照片形象是 AI 生成的：文字高度不低于卡片短边（宽）的 5%
            AiTag(fontSize: math.max(15, width * 0.055)),
            const SizedBox(width: 8),
          ],
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(10), border: Border.all(color: Pop.ink, width: 2)),
            clipBehavior: Clip.antiAlias,
            child: Image.asset('assets/icon/icon_full.png', fit: BoxFit.cover),
          ),
        ],
      ),
    );
  }
}

/// 异地对比卡：同一个你在两个城市各是什么样。只写官方数据（温度、天气、穿什么、带不带伞），不带吐槽
class CompareCard extends StatelessWidget {
  const CompareCard({
    super.key,
    required this.a,
    required this.aw,
    required this.b,
    required this.bw,
    required this.now,
    required this.width,
  });

  final City a;
  final WeatherData aw;
  final City b;
  final WeatherData bw;
  final DateTime now;
  final double width;

  @override
  Widget build(BuildContext context) {
    final unit = AppScope.of(context).tempUnit;
    final gap = (aw.temp - bw.temp).abs();
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(
        color: Pop.paper,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: Pop.ink, width: 6),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('同一个我，两地天气', style: TextStyle(fontSize: width * 0.06, fontWeight: FontWeight.w900, height: 1.1)),
          Text('${now.month} 月 ${now.day} 日 · 两地温差 ${unit.delta(gap)}',
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
          const SizedBox(height: 10),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: _CompareSide(city: a, w: aw)),
                const SizedBox(width: 10),
                Expanded(child: _CompareSide(city: b, w: bw)),
              ],
            ),
          ),
          const SizedBox(height: 10),
          CardFooter(width: width),
        ],
      ),
    );
  }
}

class _CompareSide extends StatelessWidget {
  const _CompareSide({required this.city, required this.w});

  final City city;
  final WeatherData w;

  @override
  Widget build(BuildContext context) {
    final unit = AppScope.of(context).tempUnit;
    final umbrella = w.decision('umbrella');
    return Container(
      decoration: BoxDecoration(
        color: sceneColor(w.cond, w.outfitKey),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Pop.ink, width: Pop.stroke),
      ),
      padding: const EdgeInsets.fromLTRB(10, 10, 10, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(city.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
          Text(unit.deg(w.temp), style: const TextStyle(fontSize: 34, height: 1.05, fontWeight: FontWeight.w900)),
          Text(w.text, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
          Expanded(
            child: LayoutBuilder(
              builder: (_, c) => Align(
                alignment: Alignment.bottomCenter,
                child: MyWeatherAvatar(
                  temp: weatherTempFromKey(w.outfitKey),
                  cond: weatherCondFromKey(w.cond),
                  solarTerm: SolarTerm.byName(w.solarTerm),
                  size: math.min(c.maxWidth, c.maxHeight),
                ),
              ),
            ),
          ),
          Text('穿：${w.outfitLabel}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
          Text('伞：${umbrella.label}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
        ],
      ),
    );
  }
}

/// 天气明信片：这个城市此刻的天气和你，盖个邮戳，可以写一句自己的话（最多 20 字）。不带吐槽
class PostcardCard extends StatelessWidget {
  const PostcardCard({
    super.key,
    required this.city,
    required this.weather,
    required this.now,
    required this.width,
    this.message = '',
  });

  final City city;
  final WeatherData weather;
  final DateTime now;
  final double width;
  final String message;

  @override
  Widget build(BuildContext context) {
    final unit = AppScope.of(context).tempUnit;
    final w = weather;
    final bg = sceneColor(w.cond, w.outfitKey);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: Pop.white, borderRadius: BorderRadius.circular(28), border: Border.all(color: Pop.ink, width: 6)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: Pop.ink, width: Pop.stroke),
              ),
              clipBehavior: Clip.antiAlias,
              child: Stack(
                children: [
                  Positioned(
                    left: 14,
                    top: 12,
                    right: width * 0.3,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('来自${city.name}', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: width * 0.075, fontWeight: FontWeight.w900, height: 1.1)),
                        const SizedBox(height: 4),
                        Text('${unit.deg(w.temp)} · ${w.text} · 体感 ${unit.deg(w.feelsLike)}',
                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
                      ],
                    ),
                  ),
                  // 邮票：右上角，锯齿边
                  Positioned(right: 12, top: 12, child: _Stamp(size: width * 0.2, w: w, now: now)),
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    top: width * 0.24,
                    child: LayoutBuilder(
                      builder: (_, c) => Align(
                        alignment: Alignment.bottomCenter,
                        child: MyWeatherAvatar(
                          temp: weatherTempFromKey(w.outfitKey),
                          cond: weatherCondFromKey(w.cond),
                          solarTerm: SolarTerm.byName(w.solarTerm),
                          size: math.min(c.maxWidth, c.maxHeight),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Container(
            constraints: const BoxConstraints(minHeight: 44),
            padding: const EdgeInsets.symmetric(horizontal: 6),
            decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Pop.ink, width: 1.5))),
            alignment: Alignment.bottomLeft,
            child: Text(
              message.isEmpty ? '${now.month} 月 ${now.day} 日，${city.name}的天气，替你看过了。' : message,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 15, height: 1.4, fontWeight: FontWeight.w800),
            ),
          ),
          const SizedBox(height: 8),
          CardFooter(width: width),
        ],
      ),
    );
  }
}

/// 明信片上的邮票：锯齿边，里面写日期，下面一个圆邮戳
class _Stamp extends StatelessWidget {
  const _Stamp({required this.size, required this.w, required this.now});

  final double size;
  final WeatherData w;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: _StampPainter(),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('${now.month}.${now.day}', style: TextStyle(fontSize: size * 0.24, fontWeight: FontWeight.w900, height: 1)),
              Text(w.text, maxLines: 1, overflow: TextOverflow.clip, style: TextStyle(fontSize: size * 0.15, fontWeight: FontWeight.w800)),
            ],
          ),
        ),
      ),
    );
  }
}

class _StampPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final r = size.width * 0.06;
    // 四边挖一排半圆，当邮票的锯齿
    final holes = Path();
    for (var i = 0; i <= 6; i++) {
      final t = i / 6;
      for (final c in [Offset(size.width * t, 0), Offset(size.width * t, size.height), Offset(0, size.height * t), Offset(size.width, size.height * t)]) {
        holes.addOval(Rect.fromCircle(center: c, radius: r));
      }
    }
    final stamp = Path.combine(PathOperation.difference, Path()..addRect(Offset.zero & size), holes);
    canvas.drawPath(stamp, Paint()..color = Pop.yellow);
    canvas.drawRect((Offset.zero & size).deflate(r * 1.6), Paint()
      ..color = Pop.ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2);
  }

  @override
  bool shouldRepaint(_StampPainter old) => false;
}

class _Notice extends StatelessWidget {
  const _Notice(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Text(text,
          textAlign: TextAlign.center,
          style: const TextStyle(color: Pop.white, fontSize: 16, height: 1.6, fontWeight: FontWeight.w700)),
    );
  }
}
