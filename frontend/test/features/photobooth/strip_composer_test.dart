import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gossiplog/features/photobooth/knit_patterns.dart';
import 'package:gossiplog/features/photobooth/photo_filter.dart';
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

// WCAG 상대 휘도 대비.
double _contrast(Color a, Color b) {
  double lum(Color c) {
    double ch(double v) => v <= 0.03928
        ? v / 12.92
        : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
    return 0.2126 * ch(c.r) + 0.7152 * ch(c.g) + 0.0722 * ch(c.b);
  }

  final la = lum(a), lb = lum(b);
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final date = DateTime(2026, 12, 25);
  Future<List<ui.Image>> four(Color c, {int w = 400, int h = 300}) async =>
      [for (var i = 0; i < 4; i++) await _shot(w, h, c)];

  group('출력 형식 3종', () {
    test('이름·크기: 스토리 1080x1920, 한 줄 1200x3600, 두 줄 2400x3600', () {
      expect(
          StripFormat.values.map((f) => f.label), ['스토리 9:16', '한 줄', '두 줄']);
      expect(StripFormat.story.size, const Size(1080, 1920));
      expect(StripFormat.strip.size, const Size(1200, 3600));
      expect(StripFormat.twin.size, const Size(2400, 3600));
      expect(const StripStyle().format, StripFormat.story, reason: '기본은 스토리');
    });

    for (final f in StripFormat.values) {
      test('${f.label}: PNG 크기가 형식 크기와 같다', () async {
        final d = await _decode(
            await composeStrip(await four(_red), StripStyle(format: f), date));
        expect([d.width, d.height], [f.size.width, f.size.height]);
      });

      test('${f.label}: 종이는 캔버스 안, 칸은 종이 안에 겹치지 않게 놓인다', () {
        final canvas = Offset.zero & f.size;
        for (final p in f.papers) {
          expect(canvas.contains(p.paper.topLeft), isTrue);
          expect(canvas.contains(p.paper.bottomRight - const Offset(1, 1)),
              isTrue);
          for (var i = 0; i < 4; i++) {
            final cell = p.map(StripLayout.cells[i]);
            expect(p.paper.contains(cell.topLeft), isTrue);
            expect(p.paper.contains(cell.bottomRight), isTrue);
          }
        }
        expect(f.cellRect(0), f.papers.first.map(StripLayout.cells[0]));
      });
    }

    test('스토리: 종이 한 장이 가운데, 배경이 둘레에 보인다', () {
      final p = StripFormat.story.papers.single.paper;
      expect(p.center.dx, closeTo(540, 0.5));
      expect(p.center.dy, closeTo(960, 0.5));
      expect(p.left, greaterThan(200), reason: '양옆에 배경이 넉넉히 보인다');
    });

    test('두 줄: 같은 크기 종이 두 장이 나란히, 한 장씩 한 줄 형식과 같다', () async {
      final papers = StripFormat.twin.papers;
      expect(papers, hasLength(2));
      expect(papers[0].paper.size, papers[1].paper.size);
      expect(papers[1].paper.left - papers[0].paper.left, 1200);
      expect(papers[0].paper, StripFormat.strip.papers.single.paper);
      // 두 장에 같은 사진이 같은 자리에 들어간다.
      final shot = await _shot(400, 300, _red,
          band: const Rect.fromLTWH(200, 0, 200, 300), bandColor: _blue);
      final d = await _decode(await composeStrip([shot, shot, shot, shot],
          const StripStyle(format: StripFormat.twin), date));
      for (var i = 0; i < 4; i++) {
        final a = papers[0].map(StripLayout.cells[i]);
        final b = papers[1].map(StripLayout.cells[i]);
        for (final fx in [0.25, 0.75]) {
          final pa = Offset(a.left + a.width * fx, a.center.dy);
          final pb = Offset(b.left + b.width * fx, b.center.dy);
          expect(d.at(pa.dx, pa.dy), d.at(pb.dx, pb.dy));
        }
      }
    });
  });

  test('네 장이 아니면 ArgumentError', () async {
    final three = [for (var i = 0; i < 3; i++) await _shot(40, 30, _red)];
    expect(() => composeStrip(three, const StripStyle(), date),
        throwsArgumentError);
    final five = [for (var i = 0; i < 5; i++) await _shot(40, 30, _red)];
    expect(() => composeStrip(five, const StripStyle(), date),
        throwsArgumentError);
  });

  test('칸은 네 개, 모두 같은 크기 4:3이고 종이 안에 겹치지 않게, 아래에 문구 자리', () {
    final cells = StripLayout.cells;
    expect(cells, hasLength(4));
    for (var i = 0; i < 4; i++) {
      expect(cells[i].width / cells[i].height,
          closeTo(StripLayout.cellAspect, 1e-9));
      expect(cells[i].left, greaterThanOrEqualTo(0));
      expect(cells[i].right, lessThanOrEqualTo(StripLayout.width));
      if (i > 0) expect(cells[i].top, greaterThan(cells[i - 1].bottom));
    }
    expect(cells.last.bottom, lessThan(StripLayout.height - 300));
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
    const style = StripStyle(format: StripFormat.strip);
    final png = await composeStrip([shot, shot, shot, shot], style, date);
    final d = await _decode(png);
    for (var i = 0; i < 4; i++) {
      final c = style.format.cellRect(i);
      // 위쪽은 종이에 끼운 듯한 옅은 그늘이 있어 조금 더 안쪽을 본다.
      expect(_close(d.at(c.left + 6, c.center.dy), _red), isTrue,
          reason: '칸 왼쪽 끝이 빨강이어야 한다');
      expect(_close(d.at(c.center.dx, c.top + 40), _red), isTrue);
      expect(_close(d.at(c.right - 6, c.center.dy), _red), isTrue);
      expect(_close(d.at(c.center.dx, c.bottom - 6), _red), isTrue);
    }
  });

  test('세로 원본: 위 띠는 잘려 나간다', () async {
    final shot =
        await _shot(900, 1600, _red, band: const Rect.fromLTWH(0, 0, 900, 300));
    const style = StripStyle(format: StripFormat.strip);
    final d = await _decode(
        await composeStrip([shot, shot, shot, shot], style, date));
    final c = style.format.cellRect(1);
    expect(_close(d.at(c.center.dx, c.top + 40), _red), isTrue);
    expect(_close(d.at(c.center.dx, c.top + 40), _green), isFalse);
  });

  test('mirror: 칸 안에서 좌우를 뒤집는다(미리보기와 같은 방향)', () async {
    // 왼쪽 절반 빨강, 오른쪽 절반 파랑인 4:3 원본.
    final shot = await _shot(400, 300, _red,
        band: const Rect.fromLTWH(200, 0, 200, 300), bandColor: _blue);
    final shots = [shot, shot, shot, shot];
    const style = StripStyle();
    final plain = await _decode(await composeStrip(shots, style, date));
    final mirrored =
        await _decode(await composeStrip(shots, style, date, mirror: true));
    final c = style.format.cellRect(2);
    final left = Offset(c.left + c.width * 0.25, c.center.dy);
    expect(_close(plain.at(left.dx, left.dy), _red), isTrue);
    expect(_close(mirrored.at(left.dx, left.dy), _blue), isTrue);
  });

  group('하단 문구', () {
    test('비었거나 공백뿐이면 기본 문구', () {
      expect(normalizeCaption(''), defaultCaption);
      expect(normalizeCaption('   '), defaultCaption);
      expect(defaultCaption, '새해 복 많이 받으세요');
    });

    test('앞뒤 공백을 지우고 글자(grapheme) 기준으로 상한에서 자른다', () {
      expect(normalizeCaption('  우리의 첫 크리스마스 '), '우리의 첫 크리스마스');
      final family = '👨‍👩‍👧' * (captionMaxChars + 5);
      final cut = normalizeCaption(family);
      expect(cut, '👨‍👩‍👧' * captionMaxChars, reason: '이모지 묶음을 쪼개지 않는다');
      expect(normalizeCaption('가' * 40), '가' * captionMaxChars);
    });

    test('짧은 문구는 기본 크기, 긴 문구는 줄여서 종이 폭 안에 넣는다', () async {
      // 실제 합성과 같은 한글 글꼴로 잰다.
      final font =
          await rootBundle.load('assets/google_fonts/NotoSansKR-Bold.ttf');
      await (FontLoader('CaptionTestFont')..addFont(Future.value(font))).load();
      const ff = 'CaptionTestFont';
      // 기본 문구(새해 복 많이 받으세요)는 한글 열 자라 조금 줄지만 크게 보인다.
      final def = captionFontSize(defaultCaption, fontFamily: ff);
      expect(def, greaterThanOrEqualTo(70), reason: '기본 문구는 크게');
      expect(captionWidth(defaultCaption, def, fontFamily: ff),
          lessThanOrEqualTo(StripLayout.captionMaxWidth));
      expect(captionFontSize('Happy 2027', fontFamily: ff), captionBaseFontSize,
          reason: '짧은 문구는 기본 크기');
      final long = 'W' * captionMaxChars;
      final size = captionFontSize(long, fontFamily: ff);
      expect(size, lessThan(captionBaseFontSize));
      expect(captionWidth(long, size, fontFamily: ff),
          lessThanOrEqualTo(StripLayout.captionMaxWidth));
      final hangul = '메' * captionMaxChars;
      final hs = captionFontSize(hangul, fontFamily: ff);
      // 기울인 만큼(글자 높이 × 기울기) 더해도 종이 안에 남는다.
      expect(
          captionWidth(hangul, hs, fontFamily: ff) +
              hs * 1.4 * captionSkew.abs(),
          lessThan(StripLayout.width - 80));
    });

    test('문구가 다르면 결과가 달라진다', () async {
      final shots = await four(_red);
      final a = await composeStrip(shots, const StripStyle(), date);
      final b = await composeStrip(
          shots, const StripStyle(caption: '우리의 첫 크리스마스 WWWWWWWWW'), date);
      expect(a, isNot(b));
    });
  });

  group('한 줄 메모', () {
    test('비면 촬영 날짜(YYYY.MM.DD), 있으면 앞뒤 공백을 지우고 상한에서 자른다', () {
      expect(normalizeMemo('', date), '2026.12.25');
      expect(normalizeMemo('   ', DateTime(2026, 1, 5)), '2026.01.05');
      expect(normalizeMemo('  첫눈 온 날 ', date), '첫눈 온 날');
      expect(normalizeMemo('가' * 40, date), '가' * memoMaxChars);
      expect(memoMaxChars, 20);
    });

    test('메모를 바꾸면 결과가 달라지고, 날짜를 직접 써도 기본값과 같다', () async {
      final shots = await four(_red);
      final plain = await composeStrip(shots, const StripStyle(), date);
      final same =
          await composeStrip(shots, const StripStyle(memo: '2026.12.25'), date);
      final memo =
          await composeStrip(shots, const StripStyle(memo: '첫눈 온 날'), date);
      expect(same, plain);
      expect(memo, isNot(plain));
    });
  });

  group('배경지 패턴 × 색', () {
    test('기본은 불꽃놀이 · 밤하늘(새해)', () {
      expect(const StripStyle().pattern, BoothPattern.fireworks);
      expect(const StripStyle().palette, BoothPalette.midnight);
    });

    test('패턴이나 색을 바꾸면 배경이 바뀌고 칸 안 사진은 그대로다', () async {
      final shots = await four(_red);
      Future<_Decoded> render(BoothPattern p, BoothPalette c) async => _decode(
          await composeStrip(shots, StripStyle(pattern: p, palette: c), date));
      final base = await render(BoothPattern.dots, BoothPalette.navy);
      final other = await render(BoothPattern.candy, BoothPalette.navy);
      final green = await render(BoothPattern.dots, BoothPalette.green);
      // 스토리 둘레(종이 밖)의 배경 점 여러 개.
      final pts = [
        for (var y = 40.0; y < 1900; y += 97) Offset(30 + (y % 150), y),
      ];
      bool differs(_Decoded a, _Decoded b) =>
          pts.any((p) => a.at(p.dx, p.dy) != b.at(p.dx, p.dy));
      expect(differs(base, other), isTrue, reason: '패턴');
      expect(differs(base, green), isTrue, reason: '색');
      // 도트 × 네이비: 둘레 대부분이 네이비 바탕.
      final navy = pts
          .where((p) => _close(base.at(p.dx, p.dy), BoothPalette.navy.base))
          .length;
      expect(navy, greaterThan(pts.length * 0.6));
      final c = StripFormat.story.cellRect(1).center;
      for (final d in [base, other, green]) {
        expect(_close(d.at(c.dx, c.dy), _red), isTrue);
      }
    });

    for (final p in [
      ...BoothPattern.newYear,
      BoothPattern.snowman,
      BoothPattern.mongle,
      BoothPattern.crayon
    ]) {
      test('${p.label}: 출력 형식 3종 모두 그 크기로, 종이 밖 둘레에 그림이 보인다', () async {
        final shots = await four(_red);
        for (final f in StripFormat.values) {
          final c = BoothPalette.values[f.index + 2];
          final d = await _decode(await composeStrip(
              shots, StripStyle(pattern: p, palette: c, format: f), date));
          expect([
            d.width,
            d.height
          ], [
            f.size.width.toInt(),
            f.size.height.toInt()
          ], reason: '${p.label} ${f.name}');
          // 종이 밖 왼쪽 둘레(스토리는 넓은 여백, 한 줄·두 줄은 60px 띠).
          final margin = f.papers.first.origin.dx;
          final colors = <int>{};
          var notBase = 0, all = 0;
          for (var y = 4.0; y < f.size.height - 4; y += 7) {
            for (var x = 2.0; x < margin - 2; x += 5) {
              final px = d.at(x, y);
              colors.add(px.toARGB32() & 0xF0F0F0);
              if (!_close(px, c.base)) notBase++;
              all++;
            }
          }
          expect(colors.length, greaterThan(6), reason: '${f.name}: 여러 색');
          expect(notBase / all, greaterThan(0.05),
              reason: '${f.name}: 바탕만 있지 않다');
          final cell = f.cellRect(1).center;
          expect(_close(d.at(cell.dx, cell.dy), _red), isTrue,
              reason: '칸 안 사진은 그대로');
        }
      });
    }

    for (final c in BoothPalette.values) {
      test('${c.label}: 종이 위 문구 4.5:1, 메모 4.5:1, gossiplog 3:1', () async {
        final d = await _decode(await composeStrip(
            await four(_red),
            StripStyle(
                palette: c,
                format: StripFormat.strip,
                caption: '우리 둘의 첫 크리스마스 이브 기념사진'),
            date));
        // 문구 띠에서 글자가 없는 곳(왼쪽 여백)의 종이 색.
        final p = StripFormat.strip.papers.single;
        final paper = d.at(p.paper.left + 20, p.paper.bottom - 30);
        expect(_close(paper, paperColor), isTrue, reason: '종이 $paper');
        expect(_contrast(c.ink, paperColor), greaterThanOrEqualTo(4.5));
        expect(_contrast(memoInk, paperColor), greaterThanOrEqualTo(4.5));
        expect(_contrast(brandInk, paperColor), greaterThanOrEqualTo(3));
      });
    }
  });

  group('내 이미지 배경지', () {
    test('패턴 대신 캔버스 전체에 cover로 깔고, 종이·사진은 그대로', () async {
      // 600x600 정사각형: 초록 | 빨강(200..300) | 파랑(300..400) | 초록.
      // 1:3 캔버스에 cover면 가운데 200..400만 보여 왼쪽은 빨강, 오른쪽은 파랑이고 초록은 없다.
      final r = ui.PictureRecorder();
      final c = Canvas(r);
      c.drawRect(const Rect.fromLTWH(0, 0, 600, 600), Paint()..color = _green);
      c.drawRect(const Rect.fromLTWH(200, 0, 100, 600), Paint()..color = _red);
      c.drawRect(const Rect.fromLTWH(300, 0, 100, 600), Paint()..color = _blue);
      final p = r.endRecording();
      final bg = await p.toImage(600, 600);
      p.dispose();
      final shots = await four(_blue);
      final d = await _decode(await composeStrip(
          shots, StripStyle(format: StripFormat.strip, backdrop: bg), date));
      for (final y in [30.0, 1800.0, 3570.0]) {
        expect(_close(d.at(20, y), _red), isTrue,
            reason: '왼쪽 여백 y=$y ${d.at(20, y)}');
        expect(_close(d.at(1180, y), _blue), isTrue,
            reason: '오른쪽 여백 y=$y ${d.at(1180, y)}');
      }
      final paper = StripFormat.strip.papers.single.paper;
      expect(
          _close(d.at(paper.left + 20, paper.bottom - 30), paperColor), isTrue);
      final cell = StripFormat.strip.cellRect(2).center;
      expect(_close(d.at(cell.dx, cell.dy), _blue), isTrue);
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

  test('StripStyle: 꾸미기 값이 하나라도 다르면 다르고, 스티커를 빼도 나머지는 그대로', () {
    const a = StripStyle(
        pattern: BoothPattern.tartan,
        palette: BoothPalette.navy,
        format: StripFormat.twin,
        caption: '둘이서',
        memo: '첫눈',
        filter: PhotoFilter.mono,
        effectSeed: 3);
    expect(
        a,
        const StripStyle(
            pattern: BoothPattern.tartan,
            palette: BoothPalette.navy,
            format: StripFormat.twin,
            caption: '둘이서',
            memo: '첫눈',
            filter: PhotoFilter.mono,
            effectSeed: 3));
    expect(a.withoutStickers(), a);
    expect(
        a,
        isNot(const StripStyle(
            pattern: BoothPattern.tartan,
            palette: BoothPalette.navy,
            format: StripFormat.strip,
            caption: '둘이서',
            memo: '첫눈',
            filter: PhotoFilter.mono,
            effectSeed: 3)));
    expect(
        a,
        isNot(const StripStyle(
            pattern: BoothPattern.tartan,
            palette: BoothPalette.navy,
            format: StripFormat.twin,
            caption: '둘이서',
            memo: '첫 눈',
            filter: PhotoFilter.mono,
            effectSeed: 3)));
  });

  test('날짜 문구는 YYYY.MM.DD', () {
    expect(stripDateLabel(DateTime(2026, 12, 5)), '2026.12.05');
  });

  // 눈으로 확인할 PNG. XMAS_PREVIEW_DIR가 있을 때만 쓴다.
  final outDir = Platform.environment['XMAS_PREVIEW_DIR'];
  test('형식 3종·패턴 견본 PNG 저장',
      skip: outDir == null ? 'XMAS_PREVIEW_DIR 미설정' : null, () async {
    final font =
        await rootBundle.load('assets/google_fonts/NotoSansKR-Bold.ttf');
    await (FontLoader('XmasPreviewFont')..addFont(Future.value(font))).load();
    // 사람 사진 대신 색 그라데이션 위 도형 장면(가로·세로 섞어서).
    Future<ui.Image> grad(int w, int h, Color a, Color b) async {
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      final rect = Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble());
      canvas.drawRect(
          rect,
          Paint()
            ..shader =
                ui.Gradient.linear(rect.topLeft, rect.bottomRight, [a, b]));
      canvas.drawCircle(rect.center - Offset(w / 6, 0), h / 5,
          Paint()..color = const Color(0xCCFFFFFF));
      canvas.drawCircle(rect.center + Offset(w / 6, 0), h / 5,
          Paint()..color = const Color(0xB3FFE7D1));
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
    for (final f in StripFormat.values) {
      final png = await composeStrip(
          shots, StripStyle(format: f, effectSeed: 7), date,
          fontFamily: 'XmasPreviewFont');
      File('$outDir/format-${f.name}.png').writeAsBytesSync(png);
    }
    var i = 0;
    for (final p in BoothPattern.values) {
      final c = BoothPalette.values[i++ % BoothPalette.values.length];
      final png = await composeStrip(
          shots,
          p.season == BoothSeason.newYear
              ? StripStyle(pattern: p, palette: c, memo: '첫 해돋이')
              : StripStyle(
                  pattern: p,
                  palette: c,
                  caption: '우리 둘의 첫 크리스마스',
                  memo: '첫눈 온 날'),
          date,
          fontFamily: 'XmasPreviewFont');
      File('$outDir/story-${p.name}-${c.name}.png').writeAsBytesSync(png);
    }
  });
}
