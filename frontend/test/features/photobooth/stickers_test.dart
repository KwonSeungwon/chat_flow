import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gossiplog/features/photobooth/knit_patterns.dart';
import 'package:gossiplog/features/photobooth/photo_filter.dart';
import 'package:gossiplog/features/photobooth/stickers.dart';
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

class _Px {
  _Px(this.data);
  final ByteData data;
  List<int> at(Offset o) {
    final i = (o.dy.round() * 1200 + o.dx.round()) * 4;
    return [data.getUint8(i), data.getUint8(i + 1), data.getUint8(i + 2)];
  }
}

Future<_Px> _decode(Uint8List png) async {
  final codec = await ui.instantiateImageCodec(png);
  final img = (await codec.getNextFrame()).image;
  final data = (await img.toByteData(format: ui.ImageByteFormat.rawRgba))!;
  img.dispose();
  return _Px(data);
}

bool _isNoseRed(List<int> p) => p[0] > 150 && p[1] < 90 && p[2] < 110;

/// 칸 정규 좌표(0..1)를 한 줄 형식(1200x3600) 픽셀로.
Offset _inCell(int cell, double nx, double ny) {
  final c = StripFormat.strip.cellRect(cell);
  return Offset(c.left + nx * c.width, c.top + ny * c.height);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final date = DateTime(2026, 12, 25);
  const gray = Color(0xFF8A9099);

  test('새해 스티커 여섯 가지가 앞, 별·하트는 늘 보이고, 크리스마스 여섯 가지는 지난 시즌 + 내 이미지', () {
    expect(StickerKind.values.map((k) => k.label), [
      '복주머니',
      '2027',
      '불꽃',
      '파티 모자',
      '크래커',
      '해',
      '별',
      '하트',
      '루돌프 코',
      '산타 모자',
      '사슴뿔',
      '리본',
      '눈사람',
      '선물상자',
      '내 이미지',
    ]);
    expect(StickerKind.presets, hasLength(14));
    expect(StickerKind.presets, isNot(contains(StickerKind.myImage)));
    expect(StickerKind.current, StickerKind.values.take(8));
    expect(StickerKind.past, [
      StickerKind.rudolphNose,
      StickerKind.santaHat,
      StickerKind.antlers,
      StickerKind.ribbon,
      StickerKind.snowman,
      StickerKind.gift,
    ]);
  });

  test('새해 스티커는 그린 자리에 색이 들어가고 상자 밖으로 넘치지 않는다', () async {
    const box = Rect.fromLTWH(20, 20, 200, 200);
    for (final k in StickerKind.current) {
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      final h = box.width * k.aspect;
      paintSticker(canvas, k, Rect.fromLTWH(box.left, box.top, box.width, h));
      final pic = recorder.endRecording();
      final img = await pic.toImage(240, 20 + h.ceil() + 20);
      final d = (await img.toByteData(format: ui.ImageByteFormat.rawRgba))!;
      var inside = 0, outside = 0;
      for (var y = 0; y < img.height; y++) {
        for (var x = 0; x < img.width; x++) {
          final a = d.getUint8((y * img.width + x) * 4 + 3);
          if (a < 40) continue;
          final inBox = x >= box.left - 4 &&
              x <= box.right + 4 &&
              y >= box.top - 4 &&
              y <= box.top + h + 4;
          inBox ? inside++ : outside++;
        }
      }
      img.dispose();
      expect(inside / (box.width * h), greaterThan(0.15),
          reason: '${k.label}: 비어 있지 않다');
      expect(outside, lessThan(40), reason: '${k.label}: 상자 밖으로 넘치지 않는다');
    }
  });

  test('새 스티커도 그린 자리에 색이 들어간다', () async {
    final s = await _solid(gray);
    for (final k in [
      StickerKind.snowman,
      StickerKind.heart,
      StickerKind.gift
    ]) {
      final px = await _decode(await composeStrip(
          [s, s, s, s],
          StripStyle(format: StripFormat.strip, stickers: [
            PlacedSticker(
                id: 1,
                kind: k,
                cell: 1,
                center: const Offset(0.5, 0.5),
                width: 0.4)
          ]),
          date));
      final v = px.at(_inCell(1, 0.5, 0.5));
      final far = px.at(_inCell(1, 0.08, 0.1));
      expect(v, isNot(far), reason: '${k.name}: 가운데가 회색 바탕과 달라야 한다');
    }
  });

  test('PlacedSticker는 크기와 위치를 칸 안 범위로 묶는다', () {
    const s = PlacedSticker(
        id: 1, kind: StickerKind.star, cell: 0, center: Offset(0.5, 0.5));
    final moved = s.moveBy(const Offset(3, -2));
    expect(moved.center, const Offset(1, 0));
    expect(s.scaleBy(100).width, PlacedSticker.maxWidth);
    expect(s.scaleBy(0.001).width, PlacedSticker.minWidth);
  });

  group('합성에 스티커를 칸 좌표로 그린다', () {
    late List<ui.Image> shots;
    setUpAll(() async {
      final s = await _solid(gray);
      shots = [s, s, s, s];
    });

    const nose = PlacedSticker(
        id: 1,
        kind: StickerKind.rudolphNose,
        cell: 2,
        center: Offset(0.3, 0.6),
        width: 0.2);

    test('스티커 자리에 스티커 색이 들어가고, 다른 칸에는 없다', () async {
      final px = await _decode(await composeStrip(shots,
          const StripStyle(format: StripFormat.strip, stickers: [nose]), date));
      expect(_isNoseRed(px.at(_inCell(2, 0.3, 0.6))), isTrue);
      expect(_isNoseRed(px.at(_inCell(1, 0.3, 0.6))), isFalse);
      expect(_isNoseRed(px.at(_inCell(2, 0.7, 0.6))), isFalse);
    });

    test('프레임·필터를 바꿔 다시 합성해도 같은 칸 위치에 그대로 있다', () async {
      final px = await _decode(await composeStrip(
          shots,
          const StripStyle(
              pattern: BoothPattern.dots,
              format: StripFormat.strip,
              filter: PhotoFilter.mono,
              effectSeed: 9,
              stickers: [nose]),
          date));
      expect(_isNoseRed(px.at(_inCell(2, 0.3, 0.6))), isTrue,
          reason: '스티커는 필터를 먹지 않는다');
    });

    test('사진을 좌우로 뒤집어 합성해도 스티커는 화면에 보이는 자리 그대로', () async {
      final px = await _decode(await composeStrip(shots,
          const StripStyle(format: StripFormat.strip, stickers: [nose]), date,
          mirror: true));
      expect(_isNoseRed(px.at(_inCell(2, 0.3, 0.6))), isTrue);
      expect(_isNoseRed(px.at(_inCell(2, 0.7, 0.6))), isFalse);
    });

    test('스티커는 칸 안쪽 그늘·테두리보다 위에 그린다(화면 오버레이와 같은 순서)', () async {
      // 칸 위쪽 26px에는 종이에 끼운 듯한 그늘이 깔린다. 그 띠에 걸친 스티커가 어두워지면 안 된다.
      final c = StripFormat.strip.cellRect(0);
      PlacedSticker at(double y) => PlacedSticker(
          id: 3,
          kind: StickerKind.rudolphNose,
          cell: 0,
          center: Offset(0.5, y / c.height),
          width: 0.15);
      final top = await _decode(await composeStrip(shots,
          StripStyle(format: StripFormat.strip, stickers: [at(20)]), date));
      final mid = await _decode(await composeStrip(shots,
          StripStyle(format: StripFormat.strip, stickers: [at(300)]), date));
      final inShade = top.at(Offset(c.center.dx, c.top + 8));
      final open = mid.at(Offset(c.center.dx, c.top + 288));
      expect(_isNoseRed(inShade), isTrue, reason: '$inShade');
      for (var k = 0; k < 3; k++) {
        expect((inShade[k] - open[k]).abs(), lessThan(6),
            reason: '그늘 띠 안에서도 같은 코 색: $inShade vs $open');
      }
    });

    test('칸 가장자리에 걸친 스티커는 칸 밖으로 넘치지 않는다', () async {
      const edge = PlacedSticker(
          id: 2,
          kind: StickerKind.rudolphNose,
          cell: 0,
          center: Offset(0.5, 1),
          width: 0.4);
      final px = await _decode(await composeStrip(shots,
          const StripStyle(format: StripFormat.strip, stickers: [edge]), date));
      expect(_isNoseRed(px.at(_inCell(0, 0.5, 0.97))), isTrue);
      final below = StripFormat.strip.cellRect(0).bottom + 12;
      expect(
          _isNoseRed(
              px.at(Offset(StripFormat.strip.cellRect(0).center.dx, below))),
          isFalse);
    });
  });

  group('내 이미지 스티커', () {
    late List<ui.Image> shots;
    late ui.Image mine;
    setUpAll(() async {
      final s = await _solid(gray);
      shots = [s, s, s, s];
      // 왼쪽 절반 불투명 자홍, 오른쪽 절반 투명(투명 PNG 캐릭터 같은 경우).
      final r = ui.PictureRecorder();
      Canvas(r).drawRect(const Rect.fromLTWH(0, 0, 50, 100),
          Paint()..color = const Color(0xFFFF00FF));
      final p = r.endRecording();
      mine = await p.toImage(100, 100);
      p.dispose();
    });

    bool isMagenta(List<int> p) => p[0] > 200 && p[1] < 60 && p[2] > 200;

    PlacedSticker placed({int cell = 1}) => PlacedSticker(
        id: 5,
        kind: StickerKind.myImage,
        image: mine,
        cell: cell,
        center: const Offset(0.5, 0.5),
        width: 0.4);

    test('크기 비율은 이미지 비율을 따른다', () async {
      final r = ui.PictureRecorder();
      Canvas(r).drawRect(const Rect.fromLTWH(0, 0, 10, 20), Paint());
      final p = r.endRecording();
      final tall = await p.toImage(10, 20);
      p.dispose();
      final s = PlacedSticker(
          id: 1,
          kind: StickerKind.myImage,
          image: tall,
          cell: 0,
          center: const Offset(0.5, 0.5),
          width: 0.2);
      final size = s.sizeIn(StripLayout.cells[0]);
      expect(size.height, closeTo(size.width * 2, 0.001));
      tall.dispose();
    });

    test('이미지가 칸 좌표 자리에 들어가고 투명한 곳은 사진이 비친다', () async {
      final px = await _decode(await composeStrip(shots,
          StripStyle(format: StripFormat.strip, stickers: [placed()]), date));
      // 스티커 폭은 칸 폭의 0.4 → 칸 x 0.3..0.7. 왼쪽 절반(0.3..0.5)만 불투명.
      expect(isMagenta(px.at(_inCell(1, 0.4, 0.5))), isTrue);
      final clear = px.at(_inCell(1, 0.6, 0.5));
      expect(isMagenta(clear), isFalse, reason: '투명한 오른쪽은 회색 사진: $clear');
      expect((clear[0] - 0x8A).abs() < 12, isTrue, reason: '$clear');
      expect(isMagenta(px.at(_inCell(0, 0.4, 0.5))), isFalse);
    });

    test('배경지·필터를 바꿔 다시 합성해도 같은 자리에 있다', () async {
      final px = await _decode(await composeStrip(
          shots,
          StripStyle(
              pattern: BoothPattern.tartan,
              format: StripFormat.strip,
              filter: PhotoFilter.mono,
              effectSeed: 3,
              stickers: [placed()]),
          date));
      expect(isMagenta(px.at(_inCell(1, 0.4, 0.5))), isTrue,
          reason: '스티커는 필터를 먹지 않는다');
    });

    test('얼굴에 맞추면 얼굴 바깥쪽 옆에 얼굴만 한 크기로 놓는다(둘이 나란히 서도 가운데서 겹치지 않게)', () {
      const left = Rect.fromLTWH(0.2, 0.3, 0.2, 0.4);
      const right = Rect.fromLTWH(0.6, 0.3, 0.2, 0.4);
      final a = placeOnFace(StickerKind.myImage, 2, left, id: 1, image: mine);
      final b = placeOnFace(StickerKind.myImage, 2, right, id: 2, image: mine);
      expect(a.image, same(mine));
      expect(a.center.dx, lessThan(left.left), reason: '왼쪽 사람은 왼쪽 바깥');
      expect(b.center.dx, greaterThan(right.right), reason: '오른쪽 사람은 오른쪽 바깥');
      expect(a.width, inInclusiveRange(left.width * 0.6, left.width * 1.2));
      // 칸 가장자리에 붙은 얼굴은 바깥 여백이 모자라 안쪽에 놓는다.
      const edge = Rect.fromLTWH(0.02, 0.3, 0.25, 0.4);
      final c = placeOnFace(StickerKind.myImage, 2, edge, id: 3, image: mine);
      expect(c.center.dx, greaterThan(edge.right));
    });

    test('같은 이미지를 쓴 스티커끼리만 같다고 본다', () async {
      final r = ui.PictureRecorder();
      Canvas(r).drawRect(const Rect.fromLTWH(0, 0, 10, 10), Paint());
      final p = r.endRecording();
      final other = await p.toImage(100, 100);
      p.dispose();
      final a = placed();
      expect(a, placed());
      expect(
          a,
          isNot(PlacedSticker(
              id: 5,
              kind: StickerKind.myImage,
              image: other,
              cell: 1,
              center: const Offset(0.5, 0.5),
              width: 0.4)));
      expect(a.moveBy(const Offset(0.1, 0)).image, same(mine));
      other.dispose();
    });
  });

  group('얼굴 위치에 맞춰 놓기', () {
    // 칸 정규 좌표의 얼굴(가운데, 칸 폭의 30%).
    const face = Rect.fromLTWH(0.35, 0.3, 0.3, 0.4);

    test('루돌프 코는 얼굴 가운데 아래쪽, 얼굴보다 작게', () {
      final s = placeOnFace(StickerKind.rudolphNose, 1, face, id: 7);
      expect(s.cell, 1);
      expect(s.id, 7);
      expect(s.center.dx, closeTo(0.5, 0.01));
      expect(s.center.dy, inExclusiveRange(face.center.dy, face.bottom));
      expect(s.width, lessThan(face.width * 0.5));
    });

    test('산타 모자·사슴뿔·별은 머리 위, 얼굴보다 넓거나 비슷하게', () {
      for (final k in [StickerKind.santaHat, StickerKind.antlers]) {
        final s = placeOnFace(k, 0, face, id: 1);
        expect(s.center.dy, lessThan(face.top + face.height * 0.2),
            reason: k.name);
        expect(s.width, greaterThan(face.width), reason: k.name);
      }
      final star = placeOnFace(StickerKind.star, 0, face, id: 1);
      expect(star.center.dy, lessThan(face.top));
    });

    test('하트는 볼, 눈사람·선물상자는 얼굴 옆에 얼굴보다 작게', () {
      final h = placeOnFace(StickerKind.heart, 0, face, id: 1);
      expect(h.center.dy, inExclusiveRange(face.center.dy, face.bottom));
      expect(h.width, lessThan(face.width * 0.5));
      for (final k in [StickerKind.snowman, StickerKind.gift]) {
        final s = placeOnFace(k, 0, face, id: 1);
        expect(s.center.dx,
            isNot(inInclusiveRange(face.left + 0.02, face.right - 0.02)),
            reason: '${k.name}: 얼굴을 가리지 않게 옆에');
        expect(s.width, lessThan(face.width * 1.2), reason: k.name);
      }
    });

    test('새해 스티커: 2027·파티 모자는 머리 위, 복주머니·크래커는 얼굴 옆 아래, 불꽃·해는 머리 옆 위', () {
      for (final k in [StickerKind.badge2027, StickerKind.partyHat]) {
        final s = placeOnFace(k, 0, face, id: 1);
        expect(s.center.dy, lessThan(face.top), reason: k.name);
      }
      for (final k in [StickerKind.luckyPouch, StickerKind.cracker]) {
        final s = placeOnFace(k, 0, face, id: 1);
        expect(s.center.dx,
            isNot(inInclusiveRange(face.left + 0.02, face.right - 0.02)),
            reason: '${k.name}: 얼굴을 가리지 않게 옆에');
        expect(s.center.dy, greaterThan(face.center.dy), reason: k.name);
        expect(s.width, lessThan(face.width * 1.2), reason: k.name);
      }
      for (final k in [StickerKind.firework, StickerKind.sun]) {
        final s = placeOnFace(k, 0, face, id: 1);
        expect(s.center.dx,
            isNot(inInclusiveRange(face.left + 0.02, face.right - 0.02)),
            reason: '${k.name}: 얼굴 옆');
        expect(s.center.dy, lessThan(face.center.dy), reason: k.name);
      }
    });

    test('리본은 머리 옆 위', () {
      final s = placeOnFace(StickerKind.ribbon, 0, face, id: 1);
      expect(s.center.dx, greaterThan(face.center.dx));
      expect(s.center.dy, lessThan(face.center.dy));
    });
  });
}
