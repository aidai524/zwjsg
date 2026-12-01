import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:avatar_engine/avatar_engine.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

Future<Uint8List> draw(BreedArt breed, {AvatarPreset preset = AvatarPreset.fallback}) async {
  final recorder = ui.PictureRecorder();
  BreedArtPainter(breed, preset).paint(Canvas(recorder), const Size(120, 120));
  final image = await recorder.endRecording().toImage(120, 120);
  final bytes = (await image.toByteData())!.buffer.asUint8List();
  image.dispose();
  return bytes;
}

void main() {
  test('名字认得回来，认不出来是 null', () {
    for (final b in BreedArt.values) {
      expect(BreedArt.byName(b.name), b);
    }
    expect(BreedArt.byName('poodle'), isNull);
    expect(BreedArt.byName(null), isNull);
  });

  testWidgets('每种狗画出来都不一样；头顶带着预设形象的记号，换一张脸就不一样', (tester) async {
    final result = await tester.runAsync(() async => (
          breeds: [for (final b in BreedArt.values) await draw(b)],
          presets: [for (final p in AvatarPreset.values) await draw(BreedArt.wolf, preset: p)],
        ));
    for (final list in [result!.breeds, result.presets]) {
      for (var a = 0; a < list.length; a++) {
        for (var b = a + 1; b < list.length; b++) {
          expect(listEquals(list[a], list[b]), isFalse, reason: '第 $a 张和第 $b 张一样');
        }
      }
    }
  });

  testWidgets('BreedPortrait 按给的大小画，不传预设是呆毛', (tester) async {
    await tester.pumpWidget(const Directionality(
      textDirection: TextDirection.ltr,
      child: Center(child: BreedPortrait(breed: BreedArt.retriever, size: 90)),
    ));
    expect(tester.getSize(find.byType(BreedPortrait)), const Size(90, 90));
    expect(const BreedPortrait(breed: BreedArt.corgi).preset, AvatarPreset.ahoge);
  });
}
