import 'package:avatar_engine/avatar_engine.dart' show BreedArt, BreedPortrait;
import 'package:flutter/widgets.dart';
import 'package:pop_ui/pop_ui.dart';

import '../core/app_state.dart';
import '../core/breeds.dart';

/// 一种狗的形象（图鉴、犬种详情、解锁动画）：犬种自己的画（avatar_engine 的 [BreedPortrait]，2026-11-27），
/// 头顶留着你挑的那张预设形象的记号（用拍照形象的人是默认的呆毛）。[silhouette]：还没解锁，只给看个剪影。
/// 犬种 key 和 [BreedArt] 的名字一一对应（test/breeds_test.dart 会对一遍）
class BreedImage extends StatelessWidget {
  const BreedImage({super.key, required this.breed, required this.size, this.silhouette = false});

  final Breed breed;
  final double size;
  final bool silhouette;

  @override
  Widget build(BuildContext context) {
    final image = BreedPortrait(
      breed: BreedArt.byName(breed.key) ?? BreedArt.corgi,
      size: size,
      preset: AppScope.of(context).avatarPreset,
    );
    if (!silhouette) return image;
    return Opacity(
      opacity: 0.22,
      child: ColorFiltered(colorFilter: const ColorFilter.mode(Pop.ink, BlendMode.srcIn), child: image),
    );
  }
}
