import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gossiplog/features/photobooth/snowfall.dart';
import 'package:gossiplog/features/photobooth/strip_composer.dart';

Future<ui.Image> _solid(Color c) async {
  final recorder = ui.PictureRecorder();
  Canvas(recorder)
      .drawRect(const Rect.fromLTWH(0, 0, 400, 300), Paint()..color = c);
  final p = recorder.endRecording();
  final img = await p.toImage(400, 300);
  p.dispose();
  return img;
}

Future<ByteData> _rgba(Uint8List png) async {
  final codec = await ui.instantiateImageCodec(png);
  final img = (await codec.getNextFrame()).image;
  final data = (await img.toByteData(format: ui.ImageByteFormat.rawRgba))!;
  img.dispose();
  return data;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final date = DateTime(2026, 12, 25);

  test('같은 시드면 같은 입자, 다른 시드면 다른 입자', () {
    final a = snowParticles(7, 40);
    final b = snowParticles(7, 40);
    final c = snowParticles(8, 40);
    expect(a, hasLength(40));
    expect([for (final p in a) p.x], [for (final p in b) p.x]);
    expect([for (final p in a) p.x], isNot([for (final p in c) p.x]));
    for (final p in a) {
      expect(p.x, inInclusiveRange(0, 1));
      expect(p.y, inInclusiveRange(0, 1));
    }
  });

  test('미리보기 입자 수는 모바일에서 가볍게 그릴 만큼만', () {
    expect(previewSnowCount, lessThanOrEqualTo(80));
  });

  group('합성에 뿌리는 눈', () {
    late List<ui.Image> shots;
    setUpAll(() async {
      final s = await _solid(const Color(0xFF203040));
      shots = [s, s, s, s];
    });

    test('같은 시드로 다시 합성하면 같은 배치(같은 바이트)', () async {
      final a = await composeStrip(shots,
          const StripStyle(format: StripFormat.strip, snowSeed: 1225), date);
      final b = await composeStrip(shots,
          const StripStyle(format: StripFormat.strip, snowSeed: 1225), date);
      expect(a, b);
    });

    test('눈을 끄면 다르고, 시드가 다르면 배치가 다르다', () async {
      final none = await composeStrip(
          shots, const StripStyle(format: StripFormat.strip), date);
      final a = await composeStrip(shots,
          const StripStyle(format: StripFormat.strip, snowSeed: 1225), date);
      final b = await composeStrip(shots,
          const StripStyle(format: StripFormat.strip, snowSeed: 77), date);
      expect(a, isNot(none));
      expect(a, isNot(b));
    });

    test('눈은 칸 안에만 내리고 칸 밖 종이·배경은 그대로다', () async {
      final none = await _rgba(await composeStrip(
          shots, const StripStyle(format: StripFormat.strip), date));
      final snow = await _rgba(await composeStrip(shots,
          const StripStyle(format: StripFormat.strip, snowSeed: 1225), date));
      final cells = [for (var i = 0; i < 4; i++) StripFormat.strip.cellRect(i)];
      var insideChanged = 0;
      for (var y = 0; y < 3600; y += 3) {
        for (var x = 0; x < 1200; x += 3) {
          final i = (y * 1200 + x) * 4;
          final same = none.getUint32(i) == snow.getUint32(i);
          final inCell =
              cells.any((c) => c.inflate(-1).contains(Offset(x + .5, y + .5)));
          if (!inCell && !same) {
            // 칸 테두리(안티에일리어싱)는 허용
            final nearCell =
                cells.any((c) => c.inflate(6).contains(Offset(x + .5, y + .5)));
            expect(nearCell, isTrue, reason: '칸 밖 ($x,$y)이 바뀌었다');
          }
          if (inCell && !same) insideChanged++;
        }
      }
      expect(insideChanged, greaterThan(500));
    });
  });

  group('SnowfallOverlay', () {
    testWidgets('움직임 줄이기가 꺼져 있으면 계속 내린다', (tester) async {
      await tester.pumpWidget(const SizedBox(
          width: 300, height: 200, child: SnowfallOverlay(seed: 3)));
      await tester.pump(const Duration(milliseconds: 16));
      expect(tester.binding.hasScheduledFrame, isTrue);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('움직임 줄이기면 멈춘 눈을 그리고 프레임을 요청하지 않는다', (tester) async {
      await tester.pumpWidget(const MediaQuery(
        data: MediaQueryData(disableAnimations: true),
        child:
            SizedBox(width: 300, height: 200, child: SnowfallOverlay(seed: 3)),
      ));
      await tester.pump();
      expect(find.byKey(const Key('photobooth-snowfall')), findsOneWidget);
      expect(tester.binding.hasScheduledFrame, isFalse);
    });
  });
}
