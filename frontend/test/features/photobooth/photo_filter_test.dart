import 'dart:ui' as ui;
import 'dart:typed_data';

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gossiplog/features/photobooth/photo_filter.dart';
import 'package:gossiplog/features/photobooth/strip_composer.dart';

Future<ui.Image> _solid(Color c, {int w = 400, int h = 300}) async {
  final recorder = ui.PictureRecorder();
  Canvas(recorder).drawRect(
      Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()), Paint()..color = c);
  final p = recorder.endRecording();
  final img = await p.toImage(w, h);
  p.dispose();
  return img;
}

Future<List<int>> _pixel(ui.Image img, Offset at) async {
  final data = (await img.toByteData(format: ui.ImageByteFormat.rawRgba))!;
  final i = (at.dy.round() * img.width + at.dx.round()) * 4;
  return [data.getUint8(i), data.getUint8(i + 1), data.getUint8(i + 2)];
}

Future<ui.Image> _decode(List<int> png) async {
  final codec = await ui.instantiateImageCodec(Uint8List.fromList(png));
  return (await codec.getNextFrame()).image;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('필터는 원본·흑백·촛불·겨울 네 가지, 원본만 색행렬이 없다', () {
    expect(PhotoFilter.values.map((f) => f.label), ['원본', '흑백', '촛불', '겨울']);
    expect(PhotoFilter.original.colorFilter, isNull);
    for (final f in PhotoFilter.values.skip(1)) {
      expect(f.matrix, hasLength(20));
      expect(f.colorFilter, ColorFilter.matrix(f.matrix!));
    }
  });

  test('applyMatrix: 흑백은 r=g=b, 촛불은 붉게, 겨울은 푸르게', () {
    final mono = PhotoFilter.mono.apply(const [200, 40, 40]);
    expect(mono[0], mono[1]);
    expect(mono[1], mono[2]);
    final candle = PhotoFilter.candle.apply(const [128, 128, 128]);
    expect(candle[0], greaterThan(candle[2] + 15));
    final winter = PhotoFilter.winter.apply(const [128, 128, 128]);
    expect(winter[2], greaterThan(winter[0] + 15));
  });

  test('웹 미리보기용 SVG 값은 같은 행렬이고 오프셋만 0..1로 바꾼다', () {
    final m = PhotoFilter.winter.matrix!;
    final values = PhotoFilter.winter.svgMatrixValues
        .split(' ')
        .map(double.parse)
        .toList();
    expect(values, hasLength(20));
    for (var i = 0; i < 20; i++) {
      final expected = i % 5 == 4 ? m[i] / 255 : m[i];
      expect(values[i], closeTo(expected, 1e-6), reason: 'index $i');
    }
  });

  group('합성 결과 픽셀에 필터 색이 들어간다', () {
    final date = DateTime(2026, 12, 25);
    const red = Color(0xFFC83232);

    for (final f in PhotoFilter.values) {
      test(f.label, () async {
        final shot = await _solid(red);
        final png = await composeStrip([shot, shot, shot, shot],
            StripStyle(format: StripFormat.strip, filter: f), date);
        final img = await _decode(png);
        final px = await _pixel(img, StripFormat.strip.cellRect(1).center);
        final want = f.apply(const [200, 50, 50]);
        for (var c = 0; c < 3; c++) {
          expect(px[c], closeTo(want[c], 3), reason: '${f.name} 채널 $c');
        }
        img.dispose();
      });
    }

    test('배경 패턴·종이·문구에는 필터를 먹이지 않는다', () async {
      final shot = await _solid(red);
      Future<List<List<int>>> outside(PhotoFilter f) async {
        final img = await _decode(await composeStrip([shot, shot, shot, shot],
            StripStyle(format: StripFormat.strip, filter: f), date));
        final paper = StripFormat.strip.papers.single.paper;
        // 배경(왼쪽 여백)과 종이 문구 띠.
        final px = [
          await _pixel(img, const Offset(30, 1800)),
          await _pixel(img, Offset(paper.left + 20, paper.bottom - 30)),
        ];
        img.dispose();
        return px;
      }

      expect(
          await outside(PhotoFilter.mono), await outside(PhotoFilter.original));
    });
  });
}
