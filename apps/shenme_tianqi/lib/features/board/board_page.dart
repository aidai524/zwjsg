import 'package:avatar_engine/avatar_engine.dart';
import 'package:flutter/material.dart';
import 'package:pop_ui/pop_ui.dart';

import '../../core/api_client.dart';
import '../../core/app_state.dart';
import '../../core/models.dart';
import '../../core/scene.dart';
import '../../core/temp_unit.dart';
import '../../widgets/common.dart';

/// 全国鬼天气榜（2026-12-01，需求文档第二版的“社交”）：每天早上按官方预报给 50 个城市打“鬼值”，排前 10。
/// 理由照着官方数据写（一天温差、骤升骤降、高温、严寒、降水、风、预警原名），不改写结论；
/// 用了预警，页尾原样显示接口给的来源。不用登录
class BoardPage extends StatefulWidget {
  const BoardPage({super.key});

  @override
  State<BoardPage> createState() => _BoardPageState();
}

class _BoardPageState extends State<BoardPage> {
  late Future<Board> _board;

  @override
  void initState() {
    super.initState();
    final state = AppScope.read(context);
    state.analytics.record('board_opened');
    _board = state.api.board();
  }

  void _reload() => setState(() => _board = AppScope.read(context).api.board());

  @override
  Widget build(BuildContext context) {
    final unit = AppScope.of(context).tempUnit;
    return Scaffold(
      appBar: AppBar(title: const Text('全国鬼天气榜')),
      body: FutureBuilder<Board>(
        future: _board,
        builder: (_, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator(color: Pop.ink));
          }
          final error = snap.error;
          if (error != null) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(error is ApiException ? error.message : '榜单没拉到，稍后再试', textAlign: TextAlign.center),
                    const SizedBox(height: 16),
                    PopButton(label: '再试一次', onPressed: _reload),
                  ],
                ),
              ),
            );
          }
          final board = snap.data!;
          if (board.items.isEmpty) {
            return const Center(child: Text('今天的榜还没出来，早上 7 点半以后再来', style: PopText.bodyMuted));
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
            children: [
              Text(
                board.stale ? '${board.date} 的榜（今天的还没出来）' : '${board.date} · 按官方预报打的“鬼值”',
                style: PopText.small,
              ),
              const SizedBox(height: 10),
              for (final item in board.items) _BoardRow(item: item, unit: unit),
              const SourceNote('鬼值按当天的温差、和昨天比的升降、高温、严寒、降水、大风、天气现象和生效中的预警加分，\n'
                  '每天早上算一次；数据来自气象部门，经和风天气转发'),
              QWeatherCredit(attributions: board.attributions, brand: false),
            ],
          );
        },
      ),
    );
  }
}

class _BoardRow extends StatelessWidget {
  const _BoardRow({required this.item, required this.unit});

  final BoardItem item;
  final TempUnit unit;

  @override
  Widget build(BuildContext context) {
    final top3 = item.rank <= 3;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(10, 8, 12, 8),
      decoration: Pop.card(color: top3 ? Pop.softYellow : Pop.white, shadow: top3, radius: 16),
      child: Row(
        children: [
          SizedBox(
            width: 34,
            child: Text('${item.rank}',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: top3 ? 26 : 20, fontWeight: FontWeight.w900, color: top3 ? Pop.ink : Pop.muted)),
          ),
          Container(
            width: 58,
            height: 58,
            decoration: BoxDecoration(color: sceneColor(item.cond, item.outfit), borderRadius: BorderRadius.circular(12)),
            child: WeatherAvatar(temp: weatherTempFromKey(item.outfit), cond: weatherCondFromKey(item.cond), size: 58),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(item.name,
                          maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
                    ),
                    const SizedBox(width: 6),
                    Text('${item.text} ${unit.deg(item.tempMin)}～${unit.deg(item.tempMax)}', style: PopText.small),
                  ],
                ),
                const SizedBox(height: 2),
                Text(item.reasons.join(' · '), maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            children: [
              Text('${item.score}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
              const Text('鬼值', style: TextStyle(fontSize: 10, color: Pop.muted)),
            ],
          ),
        ],
      ),
    );
  }
}
