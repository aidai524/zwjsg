import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:pop_ui/pop_ui.dart';

import '../../core/api_client.dart';
import '../../core/app_state.dart';
import '../../core/models.dart';
import '../../widgets/common.dart';

/// 投稿吐槽（2026-12-01，需求文档第二版的“用户投稿文案，审核后入库”）：
/// 登录后投，一天最多 10 条，一条不超过 30 字；管理后台审核通过了才会出现在首页和早安播报里。
/// 吐槽一律是人写的（我们写的或者用户投的），不用 AI 生成，也不改写预报结论
class QuipSubmitPage extends StatefulWidget {
  const QuipSubmitPage({super.key});

  @override
  State<QuipSubmitPage> createState() => _QuipSubmitPageState();
}

class _QuipSubmitPageState extends State<QuipSubmitPage> {
  final _text = TextEditingController();
  QuipMeta? _meta;
  String? _metaError;
  String? _trigger;
  int _level = 1;
  bool _sending = false;
  List<QuipSubmission>? _mine;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final state = AppScope.read(context);
    try {
      final meta = await state.api.quipMeta();
      if (!mounted) return;
      setState(() {
        _meta = meta;
        _metaError = null;
        _trigger ??= meta.triggers.firstOrNull?.$1;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _metaError = e.message);
    }
    if (!state.isLoggedIn) return;
    try {
      final mine = await state.api.mySubmissions();
      if (mounted) setState(() => _mine = mine);
    } on ApiException {
      // 看不到投过的不影响投新的
    }
  }

  Future<void> _submit() async {
    final trigger = _trigger;
    final text = _text.text.trim();
    if (trigger == null || text.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      final sent = await AppScope.read(context).api.submitQuip(trigger: trigger, level: _level, text: text);
      if (!mounted) return;
      _text.clear();
      setState(() => _mine = [sent, ...?_mine]);
      showToast(context, '投上了，审核通过就会出现');
    } on ApiException catch (e) {
      if (mounted) showToast(context, e.message);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final meta = _meta;
    return Scaffold(
      appBar: AppBar(title: const Text('投稿吐槽')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Text('写一句天气吐槽，审核通过后，遇到这种天气时会出现在首页和早安播报里。', style: TextStyle(height: 1.5, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: Pop.card(color: Pop.gray, shadow: false, radius: 14),
            child: const Text(
              '规矩：一句不超过 30 字，先说天气再抖机灵；不拿身材、长相、性别、地域、收入开玩笑，不碰政治和时事；'
              '可以吐槽下雨，不能把小雨说成暴雨。投稿是你写的，我们会审核，不会改你的字。',
              style: TextStyle(fontSize: 13, height: 1.6),
            ),
          ),
          const SizedBox(height: 20),
          if (!state.isLoggedIn) ...[
            const Text('登录后才能投稿：审核结果会记在你的账号上。', style: PopText.bodyMuted),
            const SizedBox(height: 12),
            PopButton(label: '去登录', onPressed: () => context.push('/login')),
          ] else if (meta == null) ...[
            if (_metaError == null)
              const Center(child: CircularProgressIndicator(color: Pop.ink))
            else
              Row(children: [
                Expanded(child: Text(_metaError!, style: const TextStyle(color: Pop.danger))),
                TextButton(onPressed: _load, child: const Text('重试')),
              ]),
          ] else ...[
            const Text('什么天气', style: TextStyle(fontWeight: FontWeight.w900)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final (key, name) in meta.triggers)
                  ChoiceChip(label: Text(name), selected: key == _trigger, onSelected: (_) => setState(() => _trigger = key)),
              ],
            ),
            const SizedBox(height: 16),
            const Text('哪一档', style: TextStyle(fontWeight: FontWeight.w900)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                for (final (i, name) in meta.levels.indexed)
                  ChoiceChip(label: Text(name), selected: i == _level, onSelected: (_) => setState(() => _level = i)),
              ],
            ),
            const SizedBox(height: 16),
            Container(
              decoration: Pop.card(shadow: false),
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: TextField(
                controller: _text,
                maxLength: meta.maxLength,
                maxLines: 2,
                minLines: 1,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(hintText: '比如：出门三秒，一身是汗', border: InputBorder.none),
              ),
            ),
            const SizedBox(height: 12),
            PopButton(
              label: _sending ? '正在投…' : '投稿',
              onPressed: _sending || _text.text.trim().isEmpty ? null : _submit,
            ),
            const SizedBox(height: 6),
            Text('一天最多投 ${meta.dailyCap} 条', textAlign: TextAlign.center, style: PopText.small),
          ],
          if (state.isLoggedIn && (_mine?.isNotEmpty ?? false)) ...[
            const SizedBox(height: 28),
            const Text('我投过的', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
            const SizedBox(height: 8),
            for (final q in _mine!)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(q.text, style: const TextStyle(fontWeight: FontWeight.w800)),
                subtitle: Text('${q.triggerName} · ${meta?.levels.elementAtOrNull(q.level) ?? ''}'),
                trailing: Chip2(q.statusLabel),
              ),
          ],
        ],
      ),
    );
  }
}
