import 'package:avatar_engine/avatar_engine.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:pop_ui/pop_ui.dart';

import '../../core/app_state.dart';
import '../../widgets/common.dart';
import '../../widgets/weather_avatars.dart';
import '../settings/import_avatar_sheet.dart';

/// 引导页：挑一张脸（和“再玩我是狗”同一套 7 张预设，默认呆毛，以后在设置里也能换），
/// 玩过“再玩我是狗”的可以顺手导入形象（可选）。不要定位权限，选城市那页可以手动搜，也可以点“用我的位置”（只要区县级）。
class WelcomePage extends StatelessWidget {
  const WelcomePage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('什么\n鬼天气', style: TextStyle(fontSize: 52, height: 1.05, fontWeight: FontWeight.w900)),
              const SizedBox(height: 12),
              const Text('天气准不准？准。\n嘴毒不毒？你说了算。',
                  style: TextStyle(fontSize: 17, height: 1.5, fontWeight: FontWeight.w700, color: Pop.muted)),
              const Spacer(),
              const Center(child: MyWeatherAvatar(temp: WeatherTemp.warm, cond: WeatherCond.lightRain, size: 200)),
              const SizedBox(height: 4),
              const Center(child: Text('出门前看一眼，省得淋成这样', style: TextStyle(fontWeight: FontWeight.w700))),
              const SizedBox(height: 10),
              // 挑一张脸：导入了形象的就不显示（照片形象优先）
              if (AppScope.of(context).avatar == null) const _FacePicker(),
              Center(
                child: TextButton(
                  onPressed: () async {
                    if (await showImportAvatarSheet(context) == true && context.mounted) showToast(context, '导入好了');
                  },
                  child: Text(
                    AppScope.of(context).avatar == null ? '玩过「再玩我是狗」？导入你的形象' : '换一个导出码重新导入',
                    style: const TextStyle(color: Pop.ink, fontWeight: FontWeight.w700, decoration: TextDecoration.underline),
                  ),
                ),
              ),
              const Spacer(),
              PopButton(
                label: '选个城市，开始',
                onPressed: () => context.push('/city-search?onboarding=1'),
              ),
              const SizedBox(height: 12),
              const Text('不用注册就能看。定位只要大致位置，用一次就停，不记录你去过哪。',
                  textAlign: TextAlign.center, style: PopText.small),
            ],
          ),
        ),
      ),
    );
  }
}

/// 一排 7 张脸，点一下就换
class _FacePicker extends StatelessWidget {
  const _FacePicker();

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return SizedBox(
      height: 62,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          for (final p in AvatarPreset.values)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Semantics(
                button: true,
                selected: state.avatarPreset == p,
                label: p.label,
                excludeSemantics: true,
                child: GestureDetector(
                  onTap: () => state.setAvatarPreset(p),
                  child: Container(
                    width: 58,
                    decoration: BoxDecoration(
                      color: state.avatarPreset == p ? Pop.softYellow : Pop.white,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: state.avatarPreset == p ? Pop.ink : Pop.gray, width: state.avatarPreset == p ? 2.5 : 1.5),
                    ),
                    child: WeatherAvatar(temp: WeatherTemp.mild, cond: WeatherCond.cloudy, preset: p, size: 56),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
