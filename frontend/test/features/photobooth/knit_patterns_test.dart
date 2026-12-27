import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gossiplog/features/photobooth/knit_patterns.dart';

Future<ByteData> _render(
    int w, int h, void Function(Canvas canvas) paint) async {
  final recorder = ui.PictureRecorder();
  paint(Canvas(recorder));
  final picture = recorder.endRecording();
  final image = await picture.toImage(w, h);
  picture.dispose();
  final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
  image.dispose();
  return data!;
}

Color _at(ByteData d, int w, int x, int y) {
  final i = (y * w + x) * 4;
  return Color.fromARGB(
      d.getUint8(i + 3), d.getUint8(i), d.getUint8(i + 1), d.getUint8(i + 2));
}

double _dist(Color a, Color b) =>
    (a.r - b.r).abs() + (a.g - b.g).abs() + (a.b - b.b).abs();

/// 그림 안에서 [c]와 가까운 픽셀 비율.
double _share(ByteData d, int w, int h, Color c, {double tol = 0.12}) {
  var n = 0;
  for (var y = 0; y < h; y += 2) {
    for (var x = 0; x < w; x += 2) {
      if (_dist(_at(d, w, x, y), c) < tol) n++;
    }
  }
  return n / ((w / 2).ceil() * (h / 2).ceil());
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('패턴 16종: 새해 6종이 앞(불꽃놀이가 기본), 크리스마스 10종은 뒤', () {
    expect(BoothPattern.values.map((p) => p.label), [
      '불꽃놀이',
      '해돋이',
      '복주머니',
      '구름 물결',
      '골드 컨페티',
      '2027',
      '노르딕 니트',
      '도트',
      '캔디 스트라이프',
      '타탄 체크',
      '눈꽃',
      '트리',
      '하트',
      '눈사람',
      '몽글 친구들',
      '크레용 낙서',
    ]);
    expect(BoothPattern.newYear, BoothPattern.values.take(6));
    expect(BoothPattern.christmas, BoothPattern.values.skip(6));
    for (final p in BoothPattern.values) {
      expect(p.season,
          p.index < 6 ? BoothSeason.newYear : BoothSeason.christmas,
          reason: p.label);
    }
  });

  test('색 10종: 새해 5종(밤하늘이 기본)이 앞, 크리스마스 5종은 뒤', () {
    expect(BoothPalette.values.map((p) => p.label), [
      '밤하늘',
      '홍',
      '한지',
      '먹',
      '금빛',
      '레드',
      '아이보리',
      '포레스트 그린',
      '네이비',
      '버건디',
    ]);
    expect(BoothPalette.newYear, BoothPalette.values.take(5));
    expect(BoothPalette.christmas, BoothPalette.values.skip(5));
    for (final c in BoothPalette.values) {
      expect(_dist(c.base, c.motif), greaterThan(0.8),
          reason: '${c.label}: 바탕과 무늬가 구분된다');
    }
  });

  group('패턴 × 색', () {
    const w = 240, h = 240;
    final seen = <String, String>{};
    for (final p in BoothPattern.values) {
      for (final c in BoothPalette.values) {
        test('${p.label} × ${c.label}: 바탕·무늬 색이 모두 보인다', () async {
          final d = await _render(w, h, (canvas) {
            paintPattern(canvas, const Rect.fromLTWH(0, 0, 240, 240), p, c,
                unit: 0.5);
          });
          // 니트는 코 사이 그늘·하이라이트가 있어 색이 조금씩 흔들린다.
          expect(_share(d, w, h, c.base, tol: 0.2), greaterThan(0.12),
              reason: '바탕색');
          // 그림 패턴은 무늬색이 눈송이·반짝이 같은 곁들임이라 아래 그림 패턴 검사로 본다.
          if (!_illustrated.contains(p)) {
            expect(_share(d, w, h, c.motif, tol: 0.2), greaterThan(0.02),
                reason: '무늬색');
          }
          final sig = _signature(d, w, h);
          expect(seen.containsKey(sig), isFalse, reason: '${seen[sig]}와 같은 그림');
          seen[sig] = '${p.label}×${c.label}';
        });
      }
    }
  });

  test('같은 입력이면 같은 그림', () async {
    for (final p in BoothPattern.values) {
      Future<ByteData> once() => _render(200, 160, (canvas) {
            paintPattern(canvas, const Rect.fromLTWH(0, 0, 200, 160), p,
                BoothPalette.green);
          });
      final a = await once();
      final b = await once();
      expect(Uint8List.sublistView(a), Uint8List.sublistView(b),
          reason: p.label);
    }
  });

  test('주어진 영역 밖에는 그리지 않는다', () async {
    for (final p in BoothPattern.values) {
      final d = await _render(160, 160, (canvas) {
        paintPattern(
            canvas, const Rect.fromLTWH(30, 30, 100, 100), p, BoothPalette.red);
      });
      expect(_at(d, 160, 10, 10).a, 0, reason: p.label);
      expect(_at(d, 160, 150, 150).a, 0, reason: p.label);
      expect(_at(d, 160, 80, 80).a, 1, reason: p.label);
    }
  });

  test('노르딕 니트는 무늬 띠에 보조색이 들어간다(레드 바탕에 그린 띠)', () async {
    const w = 600, h = 900;
    final d = await _render(w, h, (canvas) {
      paintPattern(canvas, const Rect.fromLTWH(0, 0, 600, 900),
          BoothPattern.nordic, BoothPalette.red);
    });
    expect(
        _share(d, w, h, BoothPalette.red.accent, tol: 0.2), greaterThan(0.04));
  });

  group('그림 패턴(눈사람·몽글 친구들·크레용 낙서) × 색', () {
    for (final p in _illustrated) {
      for (final c in BoothPalette.values) {
        test('${p.label} × ${c.label}: 빈 화면이 아니고 그림이 바탕과 구분된다', () async {
          const w = 400, h = 400;
          final d = await _render(w, h, (canvas) {
            paintPattern(canvas, const Rect.fromLTWH(0, 0, 400, 400), p, c);
          });
          // 밝기 분산: 바탕 한 색만 칠한 그림이면 0에 가깝다.
          expect(_lumaStdDev(d, w, h), greaterThan(0.06), reason: '밝기 분산');
          // 바탕과 확실히 다른(대비 1.6 이상) 픽셀이 충분하다(어두운 바탕에서도 그림이 보인다).
          expect(_contrastShare(d, w, h, c.base, 1.6), greaterThan(0.08),
              reason: '바탕과 대비되는 그림');
        });
      }
    }
  });

  group('새해 패턴 × 색', () {
    for (final p in BoothPattern.newYear) {
      for (final c in BoothPalette.values) {
        test('${p.label} × ${c.label}: 빈 화면이 아니고 그림이 바탕과 구분된다', () async {
          const w = 400, h = 400;
          final d = await _render(w, h, (canvas) {
            paintPattern(canvas, const Rect.fromLTWH(0, 0, 400, 400), p, c);
          });
          expect(_lumaStdDev(d, w, h), greaterThan(0.06), reason: '밝기 분산');
          expect(_contrastShare(d, w, h, c.base, 1.6), greaterThan(0.06),
              reason: '바탕과 대비되는 그림');
        });
      }
    }
  });

  test('그림 패턴은 넓은 영역의 네 모서리까지 빈틈없이 깔린다', () async {
    const w = 1200, h = 1200;
    for (final p in [..._illustrated, ...BoothPattern.newYear]) {
      const c = BoothPalette.navy;
      final d = await _render(w, h, (canvas) {
        paintPattern(canvas, const Rect.fromLTWH(0, 0, 1200, 1200), p, c,
            unit: 0.22);
      });
      double share(int x0, int y0, int x1, int y1) {
        var hit = 0, all = 0;
        for (var y = y0; y < y1; y += 2) {
          for (var x = x0; x < x1; x += 2) {
            if (_dist(_at(d, w, x, y), c.base) > 0.3) hit++;
            all++;
          }
        }
        return hit / all;
      }

      // 가장자리 띠(80px)마다 그림이 전체와 비슷한 비율로 깔린다(띠가 비거나 성기면 실패).
      final whole = share(0, 0, w, h);
      for (final (name, r) in [
        ('위', (0, 0, w, 80)),
        ('아래', (0, h - 80, w, h)),
        ('왼쪽', (0, 0, 80, h)),
        ('오른쪽', (w - 80, 0, w, h)),
      ]) {
        expect(share(r.$1, r.$2, r.$3, r.$4), greaterThan(whole * 0.75),
            reason: '${p.label} $name 띠');
      }
    }
  });

  // 눈으로 확인할 견본. XMAS_PREVIEW_DIR가 있을 때만 쓴다.
  final outDir = Platform.environment['XMAS_PREVIEW_DIR'];
  test('패턴 견본 PNG 저장', skip: outDir == null ? 'XMAS_PREVIEW_DIR 미설정' : null,
      () async {
    const tile = 300.0;
    final cols = BoothPalette.values.length;
    final rows = BoothPattern.values.length;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    for (var r = 0; r < rows; r++) {
      for (var c = 0; c < cols; c++) {
        paintPattern(
            canvas,
            Rect.fromLTWH(c * (tile + 12), r * (tile + 12), tile, tile),
            BoothPattern.values[r],
            BoothPalette.values[c],
            unit: 0.6);
      }
    }
    final picture = recorder.endRecording();
    final image = await picture.toImage(
        (cols * (tile + 12)).toInt(), (rows * (tile + 12)).toInt());
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    File('$outDir/patterns.png').writeAsBytesSync(png!.buffer.asUint8List());
  });
}

const _illustrated = [
  BoothPattern.snowman,
  BoothPattern.mongle,
  BoothPattern.crayon,
];

double _luma(Color c) => 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b;

double _lumaStdDev(ByteData d, int w, int h) {
  var sum = 0.0, sq = 0.0, n = 0;
  for (var y = 0; y < h; y += 2) {
    for (var x = 0; x < w; x += 2) {
      final l = _luma(_at(d, w, x, y));
      sum += l;
      sq += l * l;
      n++;
    }
  }
  final mean = sum / n;
  return math.sqrt(math.max(0, sq / n - mean * mean));
}

double _wcag(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

/// 바탕색 [base]와 대비가 [ratio] 이상인 픽셀 비율.
double _contrastShare(ByteData d, int w, int h, Color base, double ratio) {
  var n = 0, all = 0;
  for (var y = 0; y < h; y += 3) {
    for (var x = 0; x < w; x += 3) {
      if (_wcag(_at(d, w, x, y), base) >= ratio) n++;
      all++;
    }
  }
  return n / all;
}

String _signature(ByteData d, int w, int h) {
  final b = StringBuffer();
  for (var y = 5; y < h; y += 23) {
    for (var x = 3; x < w; x += 19) {
      final c = _at(d, w, x, y);
      b.write(
          '${(c.r * 15).round()}${(c.g * 15).round()}${(c.b * 15).round()}');
    }
  }
  return b.toString();
}
