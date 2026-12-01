import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pop_ui/pop_ui.dart';

import '../../core/app_state.dart';
import '../../core/screen_time_channel.dart';

/// iPhone 按类别判定犬种（2026-11-27）：苹果不告诉 App 你用的是哪类 App，
/// 分别选出你刷短视频、玩游戏、聊天办公的 App，iPhone 也能按刷法变柯基、边牧、社畜柴犬和串串。
/// 选的是系统给的不透明令牌，只留在手机上；每类用到哪个时长档也只在手机上用来判犬种，不上传
Future<void> showBreedCategoriesSheet(BuildContext context) => showModalBottomSheet<void>(
      context: context,
      backgroundColor: Pop.white,
      isScrollControlled: true,
      builder: (_) => const BreedCategoriesSheet(),
    );

class BreedCategoriesSheet extends StatelessWidget {
  const BreedCategoriesSheet({super.key});

  Future<void> _run(BuildContext context, Future<void> Function() action) async {
    try {
      await action();
    } on PlatformException catch (e) {
      if (!context.mounted) return;
      final text = e.code == 'not_authorized' ? '先在“今天”页开启屏幕使用时间' : (e.message ?? '没弄成，稍后再试');
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final picked = state.screenTime?.breedCategories ?? const <String, int>{};
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('让 iPhone 也能变别的狗', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
            const SizedBox(height: 8),
            const Text(
              '苹果不告诉我们你用的是哪类 App。分别选出来，iPhone 也能按你怎么刷变柯基、边牧、社畜柴犬和串串。'
              '选的 App 只留在手机上，每类刷了多久也只在手机上用来判犬种，不上传。',
              style: TextStyle(fontSize: 14, color: Pop.muted, height: 1.55),
            ),
            const SizedBox(height: 14),
            for (final c in BreedCategory.values)
              _CategoryRow(
                category: c,
                count: picked[c.name] ?? 0,
                onPick: () => _run(context, () => state.pickBreedCategory(c)),
                onClear: () => _run(context, () => state.clearBreedCategory(c)),
              ),
            const SizedBox(height: 10),
            const Text('哈士奇要知道你几点刷、吉娃娃要知道拿起手机几次，iPhone 拿不到，这两种只能在安卓上变。',
                style: TextStyle(fontSize: 12.5, color: Pop.muted, height: 1.5)),
          ],
        ),
      ),
    );
  }
}

class _CategoryRow extends StatelessWidget {
  const _CategoryRow({required this.category, required this.count, required this.onPick, required this.onClear});

  final BreedCategory category;
  final int count;
  final VoidCallback onPick;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
      decoration: Pop.card(shadow: false, radius: 14, color: count > 0 ? Pop.softYellow : Pop.white),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(category.label, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
                const SizedBox(height: 2),
                Text(count > 0 ? '选了 $count 样' : category.hint,
                    style: const TextStyle(fontSize: 12.5, color: Pop.muted)),
              ],
            ),
          ),
          if (count > 0)
            TextButton(onPressed: onClear, child: const Text('清掉', style: TextStyle(color: Pop.muted))),
          TextButton(
            onPressed: onPick,
            child: Text(count > 0 ? '改' : '去选', style: const TextStyle(fontWeight: FontWeight.w900, color: Pop.ink)),
          ),
        ],
      ),
    );
  }
}
