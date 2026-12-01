import 'package:avatar_engine/avatar_engine.dart';
import 'package:flutter/material.dart';
import 'package:pop_ui/pop_ui.dart';

import '../../core/app_state.dart';
import '../../core/dex.dart';
import '../../widgets/weather_avatars.dart';

/// 天气图鉴（2026-12-01，需求文档第二版的“收集”）：经历过的天气一格一格点亮。
/// 常驻城市或临时城市（人在那儿）遇到了，打开 App 看一眼就解锁；没解锁的是剪影和解锁条件。
/// 记录先存手机上，登录后备份到服务端，换手机能找回
class DexPage extends StatelessWidget {
  const DexPage({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final unlocked = state.dexUnlocks;
    return Scaffold(
      appBar: AppBar(title: Text('天气图鉴 ${unlocked.length} / ${kDex.length}')),
      body: GridView.builder(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 3,
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          childAspectRatio: 0.72,
        ),
        itemCount: kDex.length,
        itemBuilder: (_, i) {
          final e = kDex[i];
          final u = unlocked[e.key];
          return Semantics(
            button: true,
            label: u == null ? '${e.name}，还没解锁：${e.how(state.tempUnit)}' : '${e.name}，${u.date} 在${u.city ?? '某地'}解锁',
            excludeSemantics: true,
            child: GestureDetector(
              onTap: () => _detail(context, e),
              child: Container(
                padding: const EdgeInsets.fromLTRB(6, 8, 6, 8),
                decoration: Pop.card(color: u == null ? Pop.gray : Pop.white, shadow: u != null, radius: 16),
                child: Column(
                  children: [
                    Expanded(child: _DexArt(entry: e, unlocked: u != null)),
                    Text(u == null ? '？？？' : e.name,
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w900)),
                    Text(u == null ? '还没遇到' : '${u.date.substring(5).replaceFirst('-', '月')}日',
                        style: const TextStyle(fontSize: 11, color: Pop.muted)),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  void _detail(BuildContext context, DexEntry e) {
    final state = AppScope.read(context);
    final u = state.dexUnlocks[e.key];
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Pop.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(height: 160, child: _DexArt(entry: e, unlocked: u != null)),
              const SizedBox(height: 8),
              Text(u == null ? '？？？' : e.name, style: PopText.h2),
              const SizedBox(height: 6),
              Text(u == null ? '怎么解锁：${e.how(state.tempUnit)}' : '${u.date} 在${u.city ?? '某地'}遇到的',
                  textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w700)),
              if (u != null) ...[
                const SizedBox(height: 4),
                Text(e.how(state.tempUnit), textAlign: TextAlign.center, style: PopText.small),
              ],
              const SizedBox(height: 8),
              const Text('常驻城市或临时城市遇到了，打开 App 看一眼就解锁', textAlign: TextAlign.center, style: PopText.small),
            ],
          ),
        ),
      ),
    );
  }
}

/// 图鉴的画：解锁了是你在那种天气里的样子，没解锁是剪影
class _DexArt extends StatelessWidget {
  const _DexArt({required this.entry, required this.unlocked});

  final DexEntry entry;
  final bool unlocked;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (_, c) {
      final art = MyWeatherAvatar(temp: entry.temp, cond: entry.cond, size: c.biggest.shortestSide);
      if (unlocked) return Center(child: art);
      return Center(
        child: Opacity(
          opacity: 0.22,
          child: ColorFiltered(colorFilter: const ColorFilter.mode(Pop.ink, BlendMode.srcIn), child: art),
        ),
      );
    });
  }
}

/// 解锁了新的一项：弹一下（严肃模式时不弹，先攒着）
Future<void> showDexUnlocked(BuildContext context, String key) async {
  final e = dexEntry(key);
  final state = AppScope.read(context);
  if (e == null) {
    await state.dexCelebrated(key);
    return;
  }
  await showDialog<void>(
    context: context,
    builder: (c) => AlertDialog(
      backgroundColor: Pop.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24), side: const BorderSide(color: Pop.ink, width: 3)),
      title: const Text('解锁天气图鉴', textAlign: TextAlign.center),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            height: 150,
            child: WeatherAvatar(temp: e.temp, cond: e.cond, size: 150, preset: state.avatarPreset),
          ),
          Text(e.name, style: PopText.h2),
          const SizedBox(height: 4),
          Text(e.how(state.tempUnit), textAlign: TextAlign.center, style: PopText.small),
        ],
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('收下了'))],
    ),
  );
  await state.dexCelebrated(key);
}
