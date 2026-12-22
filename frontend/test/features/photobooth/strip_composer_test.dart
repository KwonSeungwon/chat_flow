import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gossiplog/features/photobooth/stickers.dart';
import 'package:gossiplog/features/photobooth/strip_composer.dart';

/// 단색 사각형(선택적으로 다른 색 띠)을 그린 원본 사진을 만든다.
Future<ui.Image> _shot(int w, int h, Color fill,
    {Rect? band, Color bandColor = const Color(0xFF00FF00)}) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawRect(
      Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()), Paint()..color = fill);
  if (band != null) canvas.drawRect(band, Paint()..color = bandColor);
  final picture = recorder.endRecording();
  final image = await picture.toImage(w, h);
  picture.dispose();
  return image;
}

class _Decoded {
  final int width;
  final int height;
  final ByteData rgba;
  _Decoded(this.width, this.height, this.rgba);

  Color at(double x, double y) {
    final i = (y.round() * width + x.round()) * 4;
    return Color.fromARGB(rgba.getUint8(i + 3), rgba.getUint8(i),
        rgba.getUint8(i + 1), rgba.getUint8(i + 2));
  }
}

Future<_Decoded> _decode(Uint8List png) async {
  // PNG 시그니처
  expect(png.sublist(0, 8), [137, 80, 78, 71, 13, 10, 26, 10]);
  final codec = await ui.instantiateImageCodec(png);
  final frame = await codec.getNextFrame();
  final image = frame.image;
  final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
  final d = _Decoded(image.width, image.height, data!);
  image.dispose();
  return d;
}

bool _close(Color a, Color b) =>
    ((a.r - b.r).abs() + (a.g - b.g).abs() + (a.b - b.b).abs()) < 0.08;

const _red = Color(0xFFFF0000);
const _blue = Color(0xFF0000FF);
const _green = Color(0xFF00FF00);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final date = DateTime(2026, 12, 25);

  test('네 장이면 1200x3600 PNG를 만든다', () async {
    final shots = [for (var i = 0; i < 4; i++) await _shot(400, 300, _red)];
    final png = await composeStrip(shots, XmasFrame.snowNight, date);
    final d = await _decode(png);
    expect(d.width, 1200);
    expect(d.height, 3600);
  });

  test('네 장이 아니면 ArgumentError', () async {
    final three = [for (var i = 0; i < 3; i++) await _shot(40, 30, _red)];
    expect(() => composeStrip(three, XmasFrame.santaRed, date),
        throwsArgumentError);
    final five = [for (var i = 0; i < 5; i++) await _shot(40, 30, _red)];
    expect(() => composeStrip(five, XmasFrame.santaRed, date),
        throwsArgumentError);
  });

  test('칸은 네 개, 모두 같은 크기·같은 비율이고 스트립 안에 겹치지 않게 놓인다', () {
    final cells = StripLayout.cells;
    expect(cells, hasLength(4));
    for (var i = 0; i < 4; i++) {
      expect(cells[i].width / cells[i].height,
          closeTo(StripLayout.cellAspect, 1e-9));
      expect(cells[i].left, greaterThanOrEqualTo(0));
      expect(cells[i].right, lessThanOrEqualTo(1200));
      if (i > 0) expect(cells[i].top, greaterThan(cells[i - 1].bottom));
    }
    expect(cells.last.bottom, lessThan(3600 - 200)); // 아래에 문구 자리
  });

  group('coverSrcRect: 찌그러뜨리지 않고 가운데를 잘라 채운다', () {
    test('16:9 가로 원본', () {
      final r = coverSrcRect(const Size(1600, 900), const Size(4, 3));
      expect(r.width / r.height, closeTo(4 / 3, 1e-9));
      expect(r.height, 900);
      expect(r.left, 200);
      expect(r.top, 0);
    });
    test('3:4 세로 원본', () {
      final r = coverSrcRect(const Size(900, 1200), const Size(4, 3));
      expect(r.width / r.height, closeTo(4 / 3, 1e-9));
      expect(r.width, 900);
      expect(r.top, closeTo((1200 - 675) / 2, 1e-9));
    });
  });

  test('가로 원본: 양 끝 띠는 잘려 나가고 칸은 가운데로 꽉 찬다', () async {
    // 1600x900 원본, 왼쪽 150px만 초록. 4:3 칸이면 왼쪽 200px이 잘리므로 초록이 안 보여야 한다.
    final shot =
        await _shot(1600, 900, _red, band: const Rect.fromLTWH(0, 0, 150, 900));
    final png =
        await composeStrip([shot, shot, shot, shot], XmasFrame.snowWhite, date);
    final d = await _decode(png);
    for (final c in StripLayout.cells) {
      expect(_close(d.at(c.left + 4, c.center.dy), _red), isTrue,
          reason: '칸 왼쪽 끝이 빨강이어야 한다');
      expect(_close(d.at(c.center.dx, c.top + 4), _red), isTrue);
      expect(_close(d.at(c.right - 4, c.center.dy), _red), isTrue);
      expect(_close(d.at(c.center.dx, c.bottom - 4), _red), isTrue);
    }
  });

  test('세로 원본: 위 띠는 잘려 나간다', () async {
    final shot =
        await _shot(900, 1600, _red, band: const Rect.fromLTWH(0, 0, 900, 300));
    final png =
        await composeStrip([shot, shot, shot, shot], XmasFrame.snowNight, date);
    final d = await _decode(png);
    final c = StripLayout.cells[1];
    expect(_close(d.at(c.center.dx, c.top + 4), _red), isTrue);
    expect(_close(d.at(c.center.dx, c.top + 4), _green), isFalse);
  });

  test('mirror: 칸 안에서 좌우를 뒤집는다(미리보기와 같은 방향)', () async {
    // 왼쪽 절반 빨강, 오른쪽 절반 파랑인 4:3 원본.
    final shot = await _shot(400, 300, _red,
        band: const Rect.fromLTWH(200, 0, 200, 300), bandColor: _blue);
    final shots = [shot, shot, shot, shot];
    final plain =
        await _decode(await composeStrip(shots, XmasFrame.santaRed, date));
    final mirrored = await _decode(
        await composeStrip(shots, XmasFrame.santaRed, date, mirror: true));
    final c = StripLayout.cells[2];
    final left = Offset(c.left + c.width * 0.25, c.center.dy);
    expect(_close(plain.at(left.dx, left.dy), _red), isTrue);
    expect(_close(mirrored.at(left.dx, left.dy), _blue), isTrue);
  });

  group('하단 문구', () {
    test('비었거나 공백뿐이면 기본 문구', () {
      expect(normalizeCaption(''), defaultCaption);
      expect(normalizeCaption('   '), defaultCaption);
      expect(defaultCaption, 'Merry Christmas');
    });

    test('앞뒤 공백을 지우고 글자(grapheme) 기준으로 상한에서 자른다', () {
      expect(normalizeCaption('  우리의 첫 크리스마스 '), '우리의 첫 크리스마스');
      final family = '👨‍👩‍👧' * (captionMaxChars + 5);
      final cut = normalizeCaption(family);
      expect(cut, '👨‍👩‍👧' * captionMaxChars, reason: '이모지 묶음을 쪼개지 않는다');
      expect(normalizeCaption('가' * 40), '가' * captionMaxChars);
    });

    test('짧은 문구는 기본 크기, 긴 문구는 줄여서 프레임 폭 안에 넣는다', () async {
      // 실제 합성과 같은 한글 글꼴로 잰다.
      final font =
          await rootBundle.load('assets/google_fonts/NotoSansKR-Bold.ttf');
      await (FontLoader('CaptionTestFont')..addFont(Future.value(font))).load();
      const ff = 'CaptionTestFont';
      expect(
          captionFontSize(defaultCaption, fontFamily: ff), captionBaseFontSize,
          reason: '기본 문구는 지금까지와 같은 크기');
      final long = 'W' * captionMaxChars;
      final size = captionFontSize(long, fontFamily: ff);
      expect(size, lessThan(captionBaseFontSize));
      expect(captionWidth(long, size, fontFamily: ff),
          lessThanOrEqualTo(StripLayout.captionMaxWidth));
      final hangul = '메' * captionMaxChars;
      expect(
          captionWidth(hangul, captionFontSize(hangul, fontFamily: ff),
              fontFamily: ff),
          lessThanOrEqualTo(StripLayout.captionMaxWidth));
    });

    test('문구를 넣어 합성해도 1200x3600, 문구가 다르면 결과가 달라진다', () async {
      final shots = [for (var i = 0; i < 4; i++) await _shot(400, 300, _red)];
      final a = await composeStrip(shots, XmasFrame.snowWhite, date);
      final b = await composeStrip(shots, XmasFrame.snowWhite, date,
          caption: '우리의 첫 크리스마스 WWWWWWWWW');
      final d = await _decode(b);
      expect(d.width, 1200);
      expect(d.height, 3600);
      expect(a, isNot(b));
    });
  });

  group('배경지 7종', () {
    test('이름과 순서', () {
      expect(XmasFrame.values.map((f) => f.label), [
        '눈 오는 밤',
        '산타 레드',
        '스노우 화이트',
        '눈사람',
        '하트',
        '몽글 친구들',
        '크레용 낙서',
      ]);
    });

    // WCAG 상대 휘도 대비.
    double contrast(Color a, Color b) {
      double lum(Color c) {
        double ch(double v) => v <= 0.03928
            ? v / 12.92
            : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
        return 0.2126 * ch(c.r) + 0.7152 * ch(c.g) + 0.0722 * ch(c.b);
      }

      final la = lum(a), lb = lum(b);
      return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
    }

    for (final f in XmasFrame.values) {
      test('${f.label}: 1200x3600, 문구 띠 바탕과 문구·날짜 대비', () async {
        final shots = [for (var i = 0; i < 4; i++) await _shot(400, 300, _red)];
        final d = await _decode(await composeStrip(shots, f, date,
            snowSeed: 1225, caption: '우리 둘의 첫 크리스마스 이브 기념사진'));
        expect(d.width, 1200);
        expect(d.height, 3600);
        // 문구 줄 위아래(글자가 없는 띠)에서 바탕색을 여러 점 모아 가운뎃값을 쓴다.
        // 장식이 한두 점에 걸려도 결과가 흔들리지 않는다.
        final top = StripLayout.captionTop;
        final samples = <Color>[
          for (var x = 300.0; x <= 900; x += 25) ...[
            d.at(x, top + 22),
            d.at(x, 3588),
          ],
        ]..sort((a, b) => contrast(a, const Color(0xFF000000))
            .compareTo(contrast(b, const Color(0xFF000000))));
        final backdrop = samples[samples.length ~/ 2];
        expect(contrast(f.ink, backdrop), greaterThanOrEqualTo(4.5),
            reason: '${f.label} 문구 $backdrop');
        expect(contrast(f.subInk, backdrop), greaterThanOrEqualTo(3),
            reason: '${f.label} 날짜·gossiplog $backdrop');
      });
    }
  });

  group('내 이미지 배경지', () {
    double contrast(Color a, Color b) {
      double lum(Color c) {
        double ch(double v) => v <= 0.03928
            ? v / 12.92
            : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
        return 0.2126 * ch(c.r) + 0.7152 * ch(c.g) + 0.0722 * ch(c.b);
      }

      final la = lum(a), lb = lum(b);
      return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
    }

    test('1200x3600에 cover로 깐다(찌그러뜨리지 않고 가운데를 잘라 채운다)', () async {
      // 600x600 정사각형: 초록 | 빨강(200..300) | 파랑(300..400) | 초록.
      // 1:3 스트립에 cover면 가운데 200..400만 보여 왼쪽은 빨강, 오른쪽은 파랑이고 초록은 없다.
      final r = ui.PictureRecorder();
      final c = Canvas(r);
      c.drawRect(const Rect.fromLTWH(0, 0, 600, 600), Paint()..color = _green);
      c.drawRect(const Rect.fromLTWH(200, 0, 100, 600), Paint()..color = _red);
      c.drawRect(const Rect.fromLTWH(300, 0, 100, 600), Paint()..color = _blue);
      final p = r.endRecording();
      final bg = await p.toImage(600, 600);
      p.dispose();
      final shots = [for (var i = 0; i < 4; i++) await _shot(400, 300, _red)];
      final d = await _decode(await composeStrip(shots, XmasFrame.heart, date,
          backdrop: bg));
      expect([d.width, d.height], [1200, 3600]);
      for (final y in [50.0, 1800.0, 3000.0]) {
        expect(_close(d.at(30, y), _red), isTrue, reason: '왼쪽 여백 y=$y ${d.at(30, y)}');
        expect(_close(d.at(1170, y), _blue), isTrue,
            reason: '오른쪽 여백 y=$y ${d.at(1170, y)}');
      }
      bg.dispose();
    });

    for (final (name, fill) in [
      ('밝은 이미지', const Color(0xFFFFFFFF)),
      ('어두운 이미지', const Color(0xFF000000)),
      ('노란 이미지', const Color(0xFFFFE45C)),
    ]) {
      test('$name: 문구 판 위 문구 4.5:1·날짜 3:1, 칸 테두리는 흰색', () async {
        final bg = await _shot(900, 1600, fill);
        final shots = [for (var i = 0; i < 4; i++) await _shot(400, 300, _red)];
        final d = await _decode(await composeStrip(
            shots, XmasFrame.snowWhite, date,
            backdrop: bg, caption: '우리 둘의 첫 크리스마스 이브 기념사진'));
        final top = StripLayout.captionTop;
        // 판 안에서 글자가 없는 위·아래 줄을 모아 가운뎃값을 쓴다.
        final samples = <Color>[
          for (var x = 300.0; x <= 900; x += 25) ...[
            d.at(x, top + 26),
            d.at(x, 3566),
          ],
        ]..sort((a, b) => contrast(a, const Color(0xFF000000))
            .compareTo(contrast(b, const Color(0xFF000000))));
        final panel = samples[samples.length ~/ 2];
        expect(contrast(myBackdropInk, panel), greaterThanOrEqualTo(4.5),
            reason: '$name 문구 $panel');
        expect(contrast(myBackdropSubInk, panel), greaterThanOrEqualTo(3),
            reason: '$name 날짜 $panel');
        // 칸 왼쪽 테두리(칸 가운데 높이) — 사진(빨강)과 배경 사이 흰 선.
        final cell = StripLayout.cells[1];
        final line = d.at(cell.left, cell.center.dy);
        expect(line.r > 0.9 && line.g > 0.9 && line.b > 0.9, isTrue,
            reason: '$name 칸 테두리 $line');
        bg.dispose();
      });
    }

    test('사진·필터·눈·스티커 위치는 배경지와 상관없이 그대로', () async {
      final bg = await _shot(300, 900, const Color(0xFF223344));
      final shots = [for (var i = 0; i < 4; i++) await _shot(400, 300, _red)];
      final d = await _decode(
          await composeStrip(shots, XmasFrame.snowNight, date, backdrop: bg));
      final c = StripLayout.cells[2].center;
      expect(_close(d.at(c.dx, c.dy), _red), isTrue);
      bg.dispose();
    });

    test('StripStyle: 배경지 이미지는 같은 핸들일 때만 같고, 스티커를 빼도 남는다', () async {
      final a = await _shot(10, 30, _red), b = await _shot(10, 30, _red);
      expect(StripStyle(backdrop: a), StripStyle(backdrop: a));
      expect(StripStyle(backdrop: a), isNot(StripStyle(backdrop: b)));
      expect(StripStyle(backdrop: a), isNot(const StripStyle()));
      expect(StripStyle(backdrop: a).withoutStickers().backdrop, same(a));
      final cloned = StripStyle(backdrop: a).withClonedImages();
      expect(cloned.backdrop!.isCloneOf(a), isTrue);
      cloned.disposeImages();
      expect(a.debugDisposed, isFalse);
      a.dispose();
      b.dispose();
    });

    test('clone 도중 놓인 이미지를 만나면 앞서 만든 clone을 놓아주고 다시 던진다', () async {
      final ok = await _shot(10, 10, _red);
      final gone = await _shot(10, 10, _red);
      gone.dispose();
      PlacedSticker mine(int id, ui.Image img) => PlacedSticker(
          id: id,
          kind: StickerKind.myImage,
          image: img,
          cell: 0,
          center: const Offset(0.5, 0.5));
      final style = StripStyle(stickers: [mine(1, ok), mine(2, gone)]);
      expect(style.withClonedImages, throwsA(anything));
      expect(ok.debugGetOpenHandleStackTraces(), hasLength(1),
          reason: '먼저 만든 clone이 남지 않는다');
      ok.dispose();
    });
  });

  test('날짜 문구는 YYYY.MM.DD', () {
    expect(stripDateLabel(DateTime(2026, 12, 5)), '2026.12.05');
  });

  // 눈으로 확인할 PNG. XMAS_PREVIEW_DIR가 있을 때만 쓴다.
  final outDir = Platform.environment['XMAS_PREVIEW_DIR'];
  test('배경지 7종 미리보기 PNG 저장',
      skip: outDir == null ? 'XMAS_PREVIEW_DIR 미설정' : null, () async {
    final font =
        await rootBundle.load('assets/google_fonts/NotoSansKR-Bold.ttf');
    await (FontLoader('XmasPreviewFont')..addFont(Future.value(font))).load();
    // 사람이 서 있는 듯한 원본 대신 색 그라데이션 칸 네 개(가로·세로 섞어서).
    Future<ui.Image> grad(int w, int h, Color a, Color b) async {
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      final rect = Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble());
      canvas.drawRect(
          rect,
          Paint()
            ..shader =
                ui.Gradient.linear(rect.topLeft, rect.bottomRight, [a, b]));
      canvas.drawCircle(
          rect.center, h / 4, Paint()..color = const Color(0xCCFFFFFF));
      final p = recorder.endRecording();
      final img = await p.toImage(w, h);
      p.dispose();
      return img;
    }

    final shots = [
      await grad(1280, 720, const Color(0xFFE6B8A2), const Color(0xFF7A9CC6)),
      await grad(720, 1280, const Color(0xFFB7D3C0), const Color(0xFF5E7F9E)),
      await grad(1200, 900, const Color(0xFFF2D7A0), const Color(0xFFB06A6A)),
      await grad(900, 1200, const Color(0xFFCFC3E8), const Color(0xFF6C7FA8)),
    ];
    for (final f in XmasFrame.values) {
      final png =
          await composeStrip(shots, f, date, fontFamily: 'XmasPreviewFont');
      File('$outDir/${f.name}.png').writeAsBytesSync(png);
      final long = await composeStrip(shots, f, date,
          fontFamily: 'XmasPreviewFont', caption: '우리 둘의 첫 크리스마스 이브 기념사진');
      File('$outDir/${f.name}-caption.png').writeAsBytesSync(long);
    }
  });
}
