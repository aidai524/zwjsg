import 'dart:ui' as ui;

import 'package:avatar_engine/avatar_engine.dart';
import 'package:flutter/widgets.dart';

import '../core/app_state.dart';

/// 用户自己的天气形象：导入了“再玩我是狗”的形象，就用照片贴纸叠天气图层；没导入就用代码画的 Q 版人（挑的那张预设脸）。
/// [solarTerm] 是服务端给的节气（今天是节气才有），形象手里拿着节气的小东西
class MyWeatherAvatar extends StatelessWidget {
  const MyWeatherAvatar({super.key, required this.temp, required this.cond, this.size = 220, this.solarTerm});

  final WeatherTemp temp;
  final WeatherCond cond;
  final double size;
  final SolarTerm? solarTerm;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final sticker = state.avatar;
    return sticker == null
        ? WeatherAvatar(temp: temp, cond: cond, size: size, preset: state.avatarPreset, solarTerm: solarTerm)
        : PhotoWeatherAvatar(sticker: sticker, temp: temp, cond: cond, size: size, solarTerm: solarTerm);
  }
}

/// 关心群里别人的天气形象：TA 导入过形象就下载下来叠天气图层；没导入、还没下载好、下载不到时用 TA 挑的预设脸
class MemberWeatherAvatar extends StatefulWidget {
  const MemberWeatherAvatar({
    super.key,
    required this.avatarUrl,
    required this.temp,
    required this.cond,
    this.size = 72,
    this.preset,
  });

  final String? avatarUrl;
  final WeatherTemp temp;
  final WeatherCond cond;
  final double size;

  /// TA 挑的预设脸（服务端只给名字）；认不出来就是呆毛
  final String? preset;

  @override
  State<MemberWeatherAvatar> createState() => _MemberWeatherAvatarState();
}

class _MemberWeatherAvatarState extends State<MemberWeatherAvatar> {
  Future<ui.Image?>? _sticker;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _load();
  }

  @override
  void didUpdateWidget(MemberWeatherAvatar old) {
    super.didUpdateWidget(old);
    if (old.avatarUrl != widget.avatarUrl) _load();
  }

  void _load() {
    final url = widget.avatarUrl;
    // 同一个地址只下载一次，见 AppState.memberAvatar
    _sticker = url == null ? null : AppScope.read(context).memberAvatar(url);
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<ui.Image?>(
      future: _sticker,
      builder: (_, snap) {
        final sticker = snap.data;
        return sticker == null
            ? WeatherAvatar(
                temp: widget.temp,
                cond: widget.cond,
                size: widget.size,
                preset: AvatarPreset.byName(widget.preset) ?? AvatarPreset.fallback,
              )
            : PhotoWeatherAvatar(sticker: sticker, temp: widget.temp, cond: widget.cond, size: widget.size);
      },
    );
  }
}
